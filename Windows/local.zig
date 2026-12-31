// The optional Windows bridge speaks the same one-request protocol as
// AgentProtocol.swift. No network or filesystem operations in this module.
const std = @import("std");
const w = @cImport(@cInclude("codec.h"));
const mem = std.mem;
const Text = []const u8;
const eq = mem.eql;
const invalid = error.Invalid;
const Route = struct { name: Text, op: c_int };
const routes = [_]Route{
    .{ .name = "/v1/notify", .op = w.NOTE_PUSH },
    .{ .name = "/v1/status", .op = w.NOTE_STATE },
    .{ .name = "/v1/dismiss", .op = w.NOTE_DISMISS },
    .{ .name = "/v1/script", .op = w.NOTE_SCRIPT },
    .{ .name = "/v1/cat/preview", .op = w.CAT_DRAFT },
};
const maxHeader = 16384;

fn http(bytes: Text, token: *const [64]u8, body: *u32) c_int {
    const end = mem.indexOf(u8, bytes, "\r\n\r\n") orelse return if (bytes.len > maxHeader + 3) -413 else 0;
    if (end > maxHeader) return -413;
    var lines = mem.splitSequence(u8, bytes[0..end], "\r\n");
    const request = lines.first();
    var headers: [128]Text = undefined;
    var count: usize = 0;
    var size: usize = 0;
    var authenticated = false;
    while (lines.next()) |line| {
        const colon = mem.indexOfScalar(u8, line, ':') orelse return -400;
        if (colon == 0 or count >= headers.len) return -400;
        const key = line[0..colon];
        for (key) |c| if (!std.ascii.isAlphanumeric(c) and c != '-' and c != '_') return -400;
        for (headers[0..count]) |old| if (std.ascii.eqlIgnoreCase(old, key)) return -400;
        headers[count] = key;
        count += 1;
        const value = mem.trim(u8, line[colon + 1 ..], " \t");
        if (std.ascii.eqlIgnoreCase(key, "authorization")) {
            if (value.len != 71 or !mem.startsWith(u8, value, "Bearer ")) return -401;
            authenticated = std.crypto.timing_safe.eql([64]u8, token.*, value[7..][0..64].*);
        } else if (std.ascii.eqlIgnoreCase(key, "content-length")) {
            if (value.len == 0) return -400;
            for (value) |c| if (!std.ascii.isDigit(c)) return -400;
            size = std.fmt.parseUnsigned(usize, value, 10) catch return -413;
            if (size > 65536) return -413;
        } else if (std.ascii.eqlIgnoreCase(key, "transfer-encoding")) return -400;
    }
    if (!authenticated) return -401;
    body.* = @intCast(end + 4);
    const n = bytes.len - body.*;
    if (n != size) return if (n < size) 0 else -400;
    if (eq(u8, request, "GET /v1/health HTTP/1.1")) return w.HEALTH_ROUTE;
    if (!mem.endsWith(u8, request, " HTTP/1.1")) return -400;
    if (!mem.startsWith(u8, request, "POST ") or request.len <= 14) return -404;
    const path = request[5 .. request.len - 9];
    for (routes) |r| if (eq(u8, path, r.name)) return r.op;
    return -404;
}
export fn local_request(bytes: [*]const u8, n: u32, token: *const [64]u8, body: *u32) c_int {
    return http(bytes[0..n], token, body);
}

fn decode(field: []u8) !Text {
    var i: usize = 0;
    var j: usize = 0;
    while (i < field.len) : (i += 1) {
        if (field[i] == '%') {
            if (i + 2 >= field.len or !std.ascii.isHex(field[i + 1]) or !std.ascii.isHex(field[i + 2])) return invalid;
            field[j] = try std.fmt.parseUnsigned(u8, field[i + 1 .. i + 3], 16);
            i += 2;
        } else field[j] = field[i];
        if (field[j] == 0) return invalid;
        j += 1;
    }
    if (!std.unicode.utf8ValidateSlice(field[0..j])) return invalid;
    return field[0..j];
}

fn link(input: []u8, output: []u8, n: *u32) !c_int {
    const q = mem.indexOfScalar(u8, input, '?') orelse return invalid;
    if (mem.indexOfAny(u8, input, "#\r\n\"\\") != null) return invalid;
    const op: c_int = if (eq(u8, input[0..q], "mikan://notify")) w.NOTE_PUSH else if (eq(u8, input[0..q], "mikan://status")) w.NOTE_STATE else if (eq(u8, input[0..q], "mikan://import-cat")) w.CAT_DRAFT else return invalid;
    var buf = std.io.fixedBufferStream(output);
    const writer = buf.writer();
    try writer.writeByte('{');
    var fields = mem.splitScalar(u8, input[q + 1 ..], '&');
    var first = true;
    var code = false;
    while (fields.next()) |pair| {
        const e = mem.indexOfScalar(u8, pair, '=') orelse return invalid;
        const key = try decode(@constCast(pair[0..e]));
        const val = try decode(@constCast(pair[e + 1 ..]));
        if (key.len == 0) return invalid;
        if (!first) try writer.writeByte(',');
        first = false;
        try std.json.stringify(key, .{}, writer);
        try writer.writeByte(':');
        if (eq(u8, key, "urgent") or eq(u8, key, "sticky") or eq(u8, key, "heartbeat")) {
            if (eq(u8, val, "1") or eq(u8, val, "true")) try writer.writeAll("true") else if (eq(u8, val, "0") or eq(u8, val, "false")) try writer.writeAll("false") else return invalid;
        } else if (eq(u8, key, "ttl") or eq(u8, key, "retryMinutes") or eq(u8, key, "snoozeMinutes")) {
            const v = try std.fmt.parseUnsigned(u32, val, 10);
            try writer.print("{d}", .{v});
        } else {
            if (eq(u8, key, "code") and (mem.startsWith(u8, val, "MIKAN1-") or mem.startsWith(u8, val, "MIKAN2-"))) code = true;
            try std.json.stringify(val, .{}, writer);
        }
    }
    if (op == w.CAT_DRAFT and !code) return invalid;
    try writer.writeByte('}');
    n.* = @intCast(buf.pos);
    return op;
}
export fn local_link(bytes: [*]const u8, n: u32, output: [*]u8, capacity: *u32) c_int {
    if (n == 0 or n > 65536) return 0;
    const copy = std.heap.c_allocator.dupe(u8, bytes[0..n]) catch return 0;
    defer std.heap.c_allocator.free(copy);
    return link(copy, output[0..capacity.*], capacity) catch 0;
}
export fn local_config(path: [*:0]const u16, text: [*]u16, capacity: u32) c_int {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const script = std.unicode.utf16LeToUtf8Alloc(a, mem.span(path)) catch return 0;
    const str = std.json.stringifyAlloc(a, script, .{}) catch return 0;
    const parts = [3]Text{ "{\"mcpServers\":{\"mikan\":{\"command\":\"python3\",\"args\":[", str, "]}}}" };
    const data = mem.concat(a, u8, &parts) catch return 0;
    const needed = std.unicode.calcUtf16LeLen(data) catch return 0;
    if (needed >= capacity) return 0;
    const used = std.unicode.utf8ToUtf16Le(text[0..capacity], data) catch return 0;
    text[used] = 0;
    return 1;
}

test "only fixed-length, authenticated, single requests" {
    const secret = "a" ** 64;
    const begin = "POST /v1/notify HTTP/1.1\r\nAuthorization: Bearer " ++ secret ++ "\r\nContent-Length: 2\r\n";
    var offset: u32 = 0;
    for (0..begin.len) |i| try std.testing.expect(http(begin[0..i], secret, &offset) == 0);
    try std.testing.expect(http(begin ++ "\r\n{", secret, &offset) == 0);
    try std.testing.expect(http(begin ++ "\r\n{}", secret, &offset) == w.NOTE_PUSH and offset == begin.len + 2);
    try std.testing.expect(http(begin ++ "\r\n{}x", secret, &offset) == -400);
    try std.testing.expect(http(begin ++ "CONTENT-LENGTH: 2\r\n\r\n{}", secret, &offset) == -400);
    try std.testing.expect(http(begin ++ "Transfer-Encoding: chunked\r\n\r\n{}", secret, &offset) == -400);
    try std.testing.expect(http(begin ++ "\r\n{}", "b" ** 64, &offset) == -401);
    try std.testing.expect(http("GET /v1/health HTTP/1.1\r\n\r\n", secret, &offset) == -401);
    try std.testing.expect(http("GET /v1/health HTTP/1.1\r\nauthorization: Bearer " ++ secret ++ "\r\n\r\n", secret, &offset) == w.HEALTH_ROUTE);
}
test "links restrict operations and convert URL fields" {
    var output: [400]u8 = undefined;
    var n: u32 = output.len;
    const input = "mikan://status?source=QA&state=working&ttl=8&text=%E5%96%B5%2B&urgent=true";
    try std.testing.expect(local_link(input, input.len, &output, &n) == w.NOTE_STATE);
    try std.testing.expectEqualStrings("{\"source\":\"QA\",\"state\":\"working\",\"ttl\":8,\"text\":\"喵+\",\"urgent\":true}", output[0..n]);
    for ([_]Text{ "mikan://script?steps=x", "mikan://notify?text=%ff", "mikan://status?title=a#q", "mikan://import-cat?code=q" }) |s| {
        n = output.len;
        try std.testing.expect(local_link(s.ptr, @intCast(s.len), &output, &n) == 0);
    }
}

test "MCP JSON keeps the exact Windows script path" {
    const path = std.unicode.utf8ToUtf16LeStringLiteral("Mikan 工坊\\mikan_mcp.py");
    var out: [1024]u16 = undefined;
    try std.testing.expect(local_config(path, &out, out.len) == 1);
    const data = try std.unicode.utf16LeToUtf8Alloc(std.testing.allocator, mem.sliceTo(&out, 0));
    defer std.testing.allocator.free(data);
    try std.testing.expectEqualStrings("{\"mcpServers\":{\"mikan\":{\"command\":\"python3\",\"args\":[\"Mikan 工坊\\\\mikan_mcp.py\"]}}}", data);
    try std.testing.expect(local_config(path, &out, 8) == 0);
}
