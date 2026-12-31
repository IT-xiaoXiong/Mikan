// Local, bounded data conversion. Reuse the compiler's standard library
// for JSON, UTF, Base64, DEFLATE and CRC32. No runtime DLLs or shell.
const std = @import("std");
const w = @cImport(@cInclude("Bridge/wire.h"));
const Value = std.json.Value;
const Text = []const u8;
const Alloc = std.mem.Allocator;
const invalid = error.InvalidPayload;
const prefix = "MIKAN1-";
const extended_prefix = "MIKAN2-";
const patterns = [_]Text{ "tabby", "solid", "bicolor", "calico", "colorpoint", "shaded", "lihua" };
const b64 = std.base64.standard;
const url = std.base64.url_safe_no_pad;
const eql = std.mem.eql;

fn parse(a: Alloc, text: Text) !Value {
    if (text.len == 0 or text.len > 65536 or !std.unicode.utf8ValidateSlice(text)) return invalid;
    return std.json.parseFromSliceLeaky(Value, a, text, .{ .duplicate_field_behavior = .@"error" });
}
fn wide(out: anytype, value: Text) !void {
    if (std.mem.indexOfScalar(u8, value, 0) != null or !std.unicode.utf8ValidateSlice(value)) return invalid;
    if (try std.unicode.calcUtf16LeLen(value) >= out.len) return invalid;
    const n = try std.unicode.utf8ToUtf16Le(out, value);
    out[n] = 0;
}
fn utf8(a: Alloc, value: anytype) !Text {
    return std.unicode.utf16LeToUtf8Alloc(a, std.mem.sliceTo(value, 0));
}
fn member(obj: Value, key: Text) ?Value {
    return if (obj == .object) obj.object.get(key) else null;
}
fn optional(obj: Value, key: Text) ?Value {
    const v = member(obj, key) orelse return null;
    return if (v == .null) null else v;
}
fn string(v: Value) !Text {
    if (v != .string) return invalid;
    return v.string;
}
fn field(obj: Value, key: Text, default: Text) !Text {
    if (optional(obj, key)) |v| return string(v);
    return default;
}
fn integer(v: Value, low: i32, high: i32) !i32 {
    if (v != .integer or v.integer < low or v.integer > high) return invalid;
    return @intCast(v.integer);
}
fn number(v: Value) !f32 {
    const n: f32 = switch (v) {
        .integer => @floatFromInt(v.integer),
        .float => @floatCast(v.float),
        else => return invalid,
    };
    if (!std.math.isFinite(n)) return invalid;
    return n;
}
fn flag(obj: Value, key: Text) !i32 {
    const v = optional(obj, key) orelse return 0;
    if (v != .bool) return invalid;
    return @intFromBool(v.bool);
}
fn itemIndex(value: Text, keys: []const Text) !i32 {
    for (keys, 0..) |key, i| if (eql(u8, value, key)) return @intCast(i);
    return invalid;
}

fn readStyle(cat: *w.WireCat, style: Text) !void {
    if (style[12] >= patterns.len or style[13] > 4 or style[14] > 3 or style[15] >= 192) return invalid;
    for (&cat.colors, 0..) |*c, i| c.* = std.mem.readInt(u24, style[3 * i ..][0..3], .big);
    cat.pattern = style[12];
    cat.hat = style[13];
    cat.neck = style[14];
    cat.flags = style[15];
    cat.eye2 = if (style.len == 19) 0x1000000 | @as(u32, std.mem.readInt(u24, style[16..19], .big)) else 0;
}
fn share(a: Alloc, cat: *const w.WireCat, out: []u8) !usize {
    if (out.len < 16 or cat.flags < 0 or cat.flags > 511) return invalid;
    const extended = cat.flags & w.CHIN_DIFFERS != 0;
    var style: [19]u8 = undefined;
    for (cat.colors, 0..) |c, i| std.mem.writeInt(u24, style[3 * i ..][0..3], @truncate(c), .big);
    for ([_]i32{ cat.pattern, cat.hat, cat.neck, cat.flags & 255 }, 0..) |v, i| {
        const limits = [_]i32{ patterns.len - 1, 4, 3, 191 };
        if (v < 0 or v > limits[i]) return invalid;
        style[12 + i] = @intCast(v);
    }
    std.mem.writeInt(u24, style[16..19], @truncate(cat.eye2), .big);
    const len: usize = if (cat.eye2 == 0) 16 else 19;
    var encoded: [28]u8 = undefined;
    const name = try utf8(a, &cat.name);
    const appearance = b64.Encoder.encode(&encoded, style[0..len]);
    const body = if (extended)
        try std.json.stringifyAlloc(a, .{ name, appearance, cat.traits, .{ .v = 2, .whiteChin = cat.flags & 1 == 0 } }, .{})
    else
        try std.json.stringifyAlloc(a, .{ name, appearance, cat.traits }, .{});
    var source = std.io.fixedBufferStream(body);
    var storage: [1536]u8 = undefined;
    var compressed = std.io.fixedBufferStream(storage[0 .. storage.len - 4]);
    try std.compress.flate.huffman.compress(source.reader(), compressed.writer());
    const n = compressed.pos;
    std.mem.writeInt(u32, storage[n..][0..4], std.hash.Crc32.hash(storage[0..n]), .big);
    const size = prefix.len + url.Encoder.calcSize(n + 4);
    if (size >= out.len) return invalid;
    @memcpy(out[0..prefix.len], if (extended) extended_prefix else prefix);
    _ = url.Encoder.encode(out[prefix.len..], storage[0 .. n + 4]);
    out[size] = 0;
    return size;
}
export fn codec_share(cat: *const w.WireCat, out: [*]u8, size: u32) c_int {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    return @intCast(share(arena.allocator(), cat, out[0..size]) catch return 0);
}

fn readCode(a: Alloc, data: Text, cat: *w.WireCat, extended: bool) !void {
    var end: usize = 0;
    while (end < data.len and (std.ascii.isAlphanumeric(data[end]) or data[end] == '-' or data[end] == '_')) end += 1;
    if (end == 0 or end > 2048) return invalid;
    const n = try url.Decoder.calcSizeForSlice(data[0..end]);
    var storage: [1536]u8 = undefined;
    if (n <= 4 or n > storage.len) return invalid;
    try url.Decoder.decode(storage[0..n], data[0..end]);
    const zipped = storage[0 .. n - 4];
    if (std.hash.Crc32.hash(zipped) != std.mem.readInt(u32, storage[n - 4 ..][0..4], .big)) return invalid;
    var input = std.io.fixedBufferStream(zipped);
    var dst: [4096]u8 = undefined;
    var plain = std.io.fixedBufferStream(&dst);
    try std.compress.flate.decompress(input.reader(), plain.writer());
    const v = try parse(a, plain.getWritten());
    if (v != .array or v.array.items.len != @as(usize, if (extended) 4 else 3)) return invalid;
    const fields = v.array.items;
    try wide(&cat.name, try string(fields[0]));
    const encoded = try string(fields[1]);
    const len = try b64.Decoder.calcSizeForSlice(encoded);
    if (len != 16 and len != 19) return invalid;
    var style: [19]u8 = undefined;
    try b64.Decoder.decode(style[0..len], encoded);
    try readStyle(cat, style[0..len]);
    if (extended) {
        const version = member(fields[3], "v") orelse return invalid;
        if (version != .integer or version.integer != 2) return error.UnsupportedVersion;
        if (optional(fields[3], "whiteChin")) |chin| {
            if (chin != .bool) return invalid;
            if (chin.bool != (cat.flags & 1 != 0)) cat.flags |= w.CHIN_DIFFERS;
        }
    }
    if (fields[2] != .array or fields[2].array.items.len != 5) return invalid;
    for (fields[2].array.items, 0..) |entry, i| cat.traits[i] = try number(entry);
}

// Only canonicalize syntax here. Pattern aliases, fallback colours,
// personality presets and name validation come from the shared Swift code.
fn recipeFields(a: Alloc, obj: Value, out: *w.WireFields) !void {
    const keys = [_]Text{ "name", "pattern", "fur", "baseColor", "pat1", "stripe", "pat2", "stripe2", "eye", "eyeColor", "longHair", "socks", "hat", "neck", "preset", "personality", "appetite", "playfulness", "laziness", "affection", "shyness", "tailLength", "eye2", "oddEye", "earStyle", "legStyle", "bodyBuild", "ear", "leg", "build", "whiteChin" };
    comptime std.debug.assert(keys.len <= w.WIRE_FIELD_COUNT);
    const personality = member(obj, "personality") orelse obj;
    var count: usize = 0;
    for (keys, 0..) |key, i| {
        const v = (if (i == 14 or (i >= 16 and i <= 20)) member(personality, key) orelse member(obj, key) else member(obj, key)) orelse continue;
        var color: [7]u8 = undefined;
        const value: Text = switch (v) {
            .string => v.string,
            .integer => blk: {
                if (i == 1) break :blk patterns[@intCast(try integer(v, 0, patterns.len - 1))];
                if (i == 12) break :blk ([_]Text{ "none", "orange", "bow", "crown", "headphones" })[@intCast(try integer(v, 0, 4))];
                if (i == 13) break :blk ([_]Text{ "none", "bell", "bowtie", "scarf" })[@intCast(try integer(v, 0, 3))];
                break :blk try std.fmt.allocPrint(a, "{d}", .{v.integer});
            },
            .bool => if (v.bool) "true" else "false",
            .float => try std.fmt.allocPrint(a, "{d}", .{v.float}),
            .object => blk: {
                if ((i < 2 or i > 9) and i != 22 and i != 23) continue;
                const rgb = "rgb";
                var hex: u32 = 0;
                for (rgb) |ch| {
                    const c = try number(member(v, &.{ch}) orelse return invalid);
                    hex = hex * 256 + @as(u32, @intFromFloat(@round(std.math.clamp(c, 0, 1) * 255)));
                }
                break :blk try std.fmt.bufPrint(&color, "#{X:0>6}", .{hex});
            },
            else => continue,
        };
        try wide(&out.pair[count].key, key);
        try wide(&out.pair[count].value, value);
        count += 1;
    }
    if (count == 0) return invalid;
}
fn catInput(a: Alloc, input: Text, cat: *w.WireCat, fields: *w.WireFields) !c_int {
    if (input.len > 65536) return invalid;
    var cursor: usize = 0;
    while (std.mem.indexOfPos(u8, input, cursor, "MIKAN")) |at| {
        cursor = at + "MIKAN".len;
        const rest = input[cursor..];
        var digits: usize = 0;
        while (digits < rest.len and std.ascii.isDigit(rest[digits])) digits += 1;
        if (digits == 0 or digits >= rest.len or rest[digits] != '-') continue;
        if (digits != 1 or (rest[0] != '1' and rest[0] != '2')) return error.UnsupportedVersion;
        try readCode(a, rest[digits + 1 ..], cat, rest[0] == '2');
        return 1;
    }
    var start: usize = 0;
    var depth: usize = 0;
    var quoted = false;
    var slash = false;
    for (input, 0..) |ch, i| {
        if (quoted) {
            if (slash) slash = false else if (ch == '\\') slash = true else if (ch == '"') quoted = false;
        } else if (ch == '{') {
            if (depth == 0) start = i;
            depth += 1;
        } else if (depth != 0 and ch == '"') quoted = true else if (depth != 0 and ch == '}') {
            depth -= 1;
            if (depth == 0) {
                const obj = parse(a, input[start .. i + 1]) catch continue;
                fields.* = std.mem.zeroes(w.WireFields);
                recipeFields(a, member(obj, "recipe") orelse obj, fields) catch continue;
                return 2;
            }
        }
    }
    return invalid;
}
export fn codec_cat(data: [*]const u8, n: u32, cat: *w.WireCat, fields: *w.WireFields) c_int {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    cat.* = std.mem.zeroes(w.WireCat);
    return catInput(arena.allocator(), data[0..n], cat, fields) catch |err| switch (err) {
        error.UnsupportedVersion => -1,
        else => 0,
    };
}

// 保留原始 kind，姿态与道具统一由 Swift 的 ActionScript 注册表校验。
fn script(data: Text, out: *w.WireScript) !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const v = try parse(arena.allocator(), data);
    const steps = member(v, "steps") orelse return invalid;
    if (steps != .array or steps.array.items.len == 0 or steps.array.items.len > 16) return invalid;
    out.* = std.mem.zeroes(w.WireScript);
    out.count = @intCast(steps.array.items.len);
    for (steps.array.items, 0..) |step, i| {
        const dest = &out.steps[i];
        dest.op = try itemIndex(try field(step, "op", ""), &.{ "move", "pose", "prop", "say", "wait" });
        if (dest.op != 0) dest.duration = try number(member(step, if (dest.op == 4) "seconds" else "duration") orelse return invalid);
        if (dest.op != 4) try wide(&dest.arg, try field(step, switch (dest.op) {
            0 => "side",
            3 => "text",
            else => "kind",
        }, ""));
    }
}
export fn codec_script(data: [*]const u8, n: u32, out: *w.WireScript) c_int {
    script(data[0..n], out) catch return 0;
    return 1;
}
// Edit a saved script without storing a second copy of the source text.
fn writeScript(src: *const w.WireScript, data: []u8) !usize {
    if (src.count < 1 or src.count > 16) return invalid;
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    var buf = std.io.fixedBufferStream(data);
    const writer = buf.writer();
    try writer.writeAll("{\"steps\":[");
    for (src.steps[0..@intCast(src.count)], 0..) |step, i| {
        const arg = try utf8(arena.allocator(), &step.arg);
        if (i != 0) try writer.writeAll(",\n");
        switch (step.op) {
            0 => try std.json.stringify(.{ .op = "move", .side = arg }, .{}, writer),
            1, 2 => try std.json.stringify(.{ .op = @as(Text, if (step.op == 1) "pose" else "prop"), .kind = arg, .duration = step.duration }, .{}, writer),
            3 => try std.json.stringify(.{ .op = "say", .text = arg, .duration = step.duration }, .{}, writer),
            4 => try std.json.stringify(.{ .op = "wait", .seconds = step.duration }, .{}, writer),
            else => return invalid,
        }
    }
    try writer.writeAll("]}");
    return buf.pos;
}
export fn codec_script_json(src: *const w.WireScript, data: [*]u8, n: u32) c_int {
    return @intCast(writeScript(src, data[0..n]) catch return 0);
}

fn note(data: Text, op: c_int, out: *w.WireNote) !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const v = try parse(arena.allocator(), data);
    if (v != .object) return invalid;
    out.* = std.mem.zeroes(w.WireNote);
    if (optional(v, "id")) |val| {
        const id = try string(val);
        if (id.len == 0) return invalid;
        try wide(&out.id, id);
    }
    if (op == w.NOTE_DISMISS) {
        if (out.id[0] == 0) return invalid;
        return;
    }
    const source = try field(v, "source", "Agent");
    if (source.len == 0 or try std.unicode.calcUtf16LeLen(source) > 128) return invalid;
    if (optional(v, "task_id")) |id| {
        const key = try string(id);
        if (op != w.NOTE_STATE or key.len == 0 or key.len > 64) return invalid;
        for (key) |ch| {
            if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '.' and ch != '_') return invalid;
        }
        try wide(&out.taskID, key);
    }
    out.heartbeat = try flag(v, "heartbeat");
    try wide(&out.source, source);
    if (optional(v, "title")) |val| {
        const t = try string(val);
        if (t.len == 0) return invalid;
        try wide(&out.title, t);
    }
    const body = try field(v, "body", "");
    try wide(&out.body, try field(v, "text", body));
    if (optional(v, "callbackUrl") orelse optional(v, "callback")) |link| {
        const s = try string(link);
        if (s.len == 0) return invalid;
        try wide(&out.callback, s);
    }
    out.sticky = try flag(v, "sticky");
    out.urgent = try flag(v, "urgent");
    if (optional(v, "ttl")) |ttl| out.ttl = try integer(ttl, 1, 86400);
    if (optional(v, "retryMinutes")) |retry| out.retry = try integer(retry, 1, 1440);
    if (optional(v, "snoozeMinutes")) |delay| out.snooze = try integer(delay, 1, 1440);
    out.placement = try itemIndex(try field(v, "placement", "auto"), &.{ "auto", "followCat", "alwaysTopRight" });
    out.action = try itemIndex(try field(v, "action", "alert"), &.{ "water", "pill", "report", "weekly", "stretch", "celebrate", "alert", "typing", "custom" });
    out.state = try itemIndex(try field(v, "state", if (op == w.NOTE_STATE) "" else "idle"), &.{ "idle", "thinking", "working", "waitingApproval", "error", "done" });
    if (out.heartbeat != 0 and (op != w.NOTE_STATE or (out.state != 1 and out.state != 2) or
        out.title[0] != 0 or out.body[0] != 0 or body.len > 0 or out.callback[0] != 0)) return invalid;
}
export fn codec_note(data: [*]const u8, n: u32, op: c_int, out: *w.WireNote) c_int {
    note(data[0..n], op, out) catch return 0;
    return 1;
}
export fn codec_response(msg: *const w.WireNote, out: [*]u8, n: u32) c_int {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const id = utf8(a, &msg.id) catch return 0;
    const encoded = std.json.stringifyAlloc(a, .{ .ok = true, .id = id }, .{}) catch return 0;
    if (encoded.len >= n) return 0;
    @memcpy(out[0..encoded.len], encoded);
    out[encoded.len] = 0;
    return @intCast(encoded.len);
}
test "read the macOS MIKAN1 fixture and round trip" {
    const code = "MIKAN1-i1Z60bURiJR0lLRL9TPNCzy1g0IMnQuSzYIcywOdHMttbZV0og30TE11DPQsgdgIxDAHM2JjATLd_Es";
    var cat: w.WireCat = undefined;
    var fields: w.WireFields = undefined;
    try std.testing.expect(codec_cat(code, code.len, &cat, &fields) == 1);
    try std.testing.expect(cat.pattern == 3 and cat.colors[0] == 0xfaefe2 and cat.hat == 4 and cat.neck == 1 and cat.flags == 3);
    var out: [2048]u8 = undefined;
    const n = codec_share(&cat, &out, out.len);
    try std.testing.expect(n > 0);
    var back: w.WireCat = undefined;
    try std.testing.expect(codec_cat(&out, @intCast(n), &back, &fields) == 1);
    try std.testing.expectEqualDeep(cat, back);
    cat.eye2 = 0x1000000;
    cat.flags = 191;
    const extended = codec_share(&cat, &out, out.len);
    try std.testing.expect(extended > 0 and codec_cat(&out, @intCast(extended), &back, &fields) == 1);
    try std.testing.expectEqualDeep(cat, back);
    out[10] = if (out[10] == 'A') 'B' else 'A';
    try std.testing.expect(codec_cat(&out, @intCast(n), &back, &fields) == 0);
    const mac_v2 = "MIKAN2-i1Z6sqP76fYtSjpK-vohWeYFntpBIYbOBclmQY7ljo6OAdpmwY62tko60QZ6pjpoOFanWqk8I7Mk1TkjM0_JqqSoNFVHqUzJyqg2FgCJKUYh";
    try std.testing.expect(codec_cat(mac_v2, mac_v2.len, &cat, &fields) == 1);
    try std.testing.expect(cat.flags == 256 and cat.eye2 == 0x1ffba48);
    for ([_]i32{ 0, 1, 256, 257 }) |flags| {
        cat.flags = flags;
        const size: usize = @intCast(codec_share(&cat, &out, out.len));
        try std.testing.expect(std.mem.startsWith(u8, &out, if (flags < 256) prefix else extended_prefix));
        try std.testing.expect(codec_cat(&out, @intCast(size), &back, &fields) == 1);
        try std.testing.expect(back.flags == flags and back.eye2 == cat.eye2);
    }
    try std.testing.expect(codec_cat("MIKAN3-ab", 9, &back, &fields) == -1);
    try std.testing.expect(codec_cat("MIKAN1-_", 8, &back, &fields) == 0);
    // Future MIKAN2 extension objects may omit whiteChin when it matches socks.
    const future_v2 = "MIKAN2-i1Z6vnHz802TlHSU9PVDsswLPLWDQgydC5LNghzLHR0dA21tlXSiDfRMddBwrE61UpmSlZGOUlppSWlRqpJVSVFpam0sAPIwgcc";
    try std.testing.expect(codec_cat(future_v2, future_v2.len, &back, &fields) == 1);
    try std.testing.expect(back.flags == 1);
    const bad_chin_v2 = "MIKAN2-i1Z6vnHz802TlHSU9PVDsswLPLWDQgydC5LNghzLHR0dA21tlXSiDfRMddBwrE61UpmSlZGOUnlGZkmqc0ZmnpKVUmVqsVJtLACts8Io";
    try std.testing.expect(codec_cat(bad_chin_v2, bad_chin_v2.len, &back, &fields) == 0);
    const v3_ext = "MIKAN2-i1Z6vnHz802TlHSU9PVDsswLPLWDQgydC5LNghzLHR0dA21tlXSiDfRMddBwrE61UpmSlbGOUlppSWlRqpJVSVFpam0sAK92Ofc";
    try std.testing.expect(codec_cat(v3_ext, v3_ext.len, &back, &fields) == -1);
    const draft = "说明 {x} {\"recipe\":{\"fur\":\"#ddd\",\"personality\":{\"appetite\":0.8}}}";
    try std.testing.expect(codec_cat(draft, draft.len, &back, &fields) == 2);
}
test "reject invalid messages before entering Swift" {
    var output: w.WireNote = undefined;
    for ([_]Text{
        "{\"state\":\"working\",\"task_id\":\"a/b\"}",
        "{\"state\":\"working\",\"task_id\":\"\"}",
        "{\"state\":\"done\",\"heartbeat\":true}",
        "{\"state\":\"working\",\"heartbeat\":true,\"title\":\"new\"}",
        "{\"state\":\"working\",\"heartbeat\":true,\"text\":\"\",\"body\":\"ignored\"}",
    }) |s| try std.testing.expectError(invalid, note(s, w.NOTE_STATE, &output));
    const renewal = "{\"state\":\"thinking\",\"task_id\":\"build_2.0-x\",\"heartbeat\":true}";
    try note(renewal, w.NOTE_STATE, &output);
    try std.testing.expect(output.taskID[0] == 'b' and output.taskID[10] == 'x' and output.heartbeat == 1);
    try std.testing.expectError(invalid, note(renewal, w.NOTE_PUSH, &output));
    for ([_]Text{ "{}", "{\"title\":false}", "{\"ttl\":0}", "{\"state\":\"maybe\"}", "{\"state\":\"idle\",\"source\":\"\"}", "{\"state\":\"idle\",\"ttl\":1,\"ttl\":2}" }) |s| {
        try std.testing.expect(codec_note(s.ptr, @intCast(s.len), w.NOTE_STATE, &output) == 0);
    }
    const n = "{\"state\":\"waitingApproval\",\"ttl\":45}";
    try std.testing.expect(codec_note(n, n.len, w.NOTE_STATE, &output) == 1 and output.state == 3);
    var out: w.WireScript = undefined;
    try std.testing.expectError(invalid, script("{\"steps\":[{\"op\":\"run\"}]}", &out));
    try script("{\"steps\":[{\"op\":\"say\",\"text\":\"喵\",\"duration\":1}]}", &out);
    try std.testing.expect(out.count == 1 and out.steps[0].op == 3);
    const all =
        \\{"steps":[{"op":"move","side":"left"},{"op":"say","text":"喵\"!","duration":1},
        \\{"op":"pose","kind":"wash","duration":1.25},{"op":"prop","kind":"water","duration":1.5},{"op":"wait","seconds":0.25}]}
    ;
    try script(all, &out);
    var text: [1024]u8 = undefined;
    const len = try writeScript(&out, &text);
    var parsed: w.WireScript = undefined;
    try script(text[0..len], &parsed);
    try std.testing.expectEqualDeep(out, parsed);
}

test "script catalog keys survive Windows editing" {
    const json =
        \\{"steps":[{"op":"pose","kind":"console","duration":1},{"op":"pose","kind":"startle","duration":2},
        \\{"op":"prop","kind":"butterfly","duration":1},{"op":"prop","kind":"bird","duration":1}]}
    ;
    var wire: w.WireScript = undefined;
    try script(json, &wire);
    var buffer: [1024]u8 = undefined;
    const n = try writeScript(&wire, &buffer);
    for ([_]Text{ "console", "startle", "butterfly", "bird" }) |key| {
        try std.testing.expect(std.mem.indexOf(u8, buffer[0..n], key) != null);
    }
}

comptime {
    _ = @import("local.zig");
}
