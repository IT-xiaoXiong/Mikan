import Foundation

// 只保存声明式步骤，不携带回调、消息样式或宿主指令。导入时另分配本机 ID。
struct CustomActionPreset: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let script: ActionScript

    enum Failure: Error {
        case name, invalid, version, damaged, wrongKind
    }

    init(id: String = UUID().uuidString, name: String, script: ActionScript) throws {
        let trimmed = String(name.drop(while:\.isWhitespace).reversed().drop(while:\.isWhitespace).reversed())
        guard (1...16).contains(trimmed.count), !trimmed.contains(where:\.isNewline) else { throw Failure.name }
        #if os(macOS)
        guard !Self.containsLink(trimmed) else { throw Failure.invalid }
        for step in script.steps {
            if case let .say(text,_) = step, Self.containsLink(text) { throw Failure.invalid }
        }
        #endif
        self.id = id
        self.name = trimmed
        self.script = script
    }

    private enum CodingKeys: CodingKey { case id, name, script }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy:CodingKeys.self)
        try self.init(id:values.decode(String.self,forKey:.id),name:values.decode(String.self,forKey:.name),
                      script:values.decode(ActionScript.self,forKey:.script))
    }

    #if os(macOS)
    static func templates(english: Bool) -> [CustomActionPreset] {
        func preset(_ name: String, _ steps: [ScriptStep]) -> CustomActionPreset {
            try! CustomActionPreset(name:name,script:ActionScript(steps:steps))
        }
        return [
            preset(english ? "Clock out!" : "下班撒花",[
                .pose(kind:"stretch",duration:1.6),.pose(kind:"hop",duration:1.4),
                .prop(kind:"heart",duration:1.5),.say(text:english ? "You did it! Time to rest." : "辛苦啦，收工！",duration:3)]),
            preset(english ? "Water break" : "喝水督促",[
                .move(side:"right"),.prop(kind:"cup",duration:2),.pose(kind:"pat",duration:1),
                .say(text:english ? "A sip for you, a purr from me." : "你喝一口，我就呼噜一声。",duration:3)]),
            preset(english ? "Peekaboo" : "刘海卖萌三连",[
                .move(side:"notch"),.pose(kind:"peek",duration:1.5),.pose(kind:"roll",duration:2),
                .prop(kind:"heart",duration:2),.say(text:english ? "Found me!" : "被你发现啦！",duration:2)])
        ]
    }

    private struct Share: Codable {
        let name: String
        let steps: [ScriptStep]
    }

    func shareCode() throws -> String {
        let payload = try JSONEncoder().encode(Share(name:name,steps:script.steps))
        guard payload.count <= 32768 else { throw Failure.invalid }
        return try "MIKANACT1-" + OfflinePayload.encode(payload)
    }

    private static func containsLink(_ text: String) -> Bool {
        text.range(of:#"(?i)([a-z][a-z0-9+.-]*://|www\.|mailto:|javascript:|data:)"#,options:.regularExpression) != nil
    }

    static func importDraft(_ input: String, defaultName: String = "小短剧") throws -> CustomActionPreset {
        guard input.utf8.count <= 65536 else { throw Failure.invalid }
        let text = input.trimmingCharacters(in:.whitespacesAndNewlines)
        let data: Data
        // 只剥离最外层说明和代码围栏。不能跳过不合法的外层字段，改取内部剧本。
        if let start = text.firstIndex(of:"{"), let end = text.lastIndex(of:"}"), start < end {
            let prefix = text[..<start], suffix = text[text.index(after:end)...]
            guard !prefix.contains("["), !suffix.contains("]"), !prefix.contains("}"), !suffix.contains("{"),
                  !containsLink(String(prefix)), !containsLink(String(suffix)),
                  prefix.range(of:#"MIKAN(?:ACT)?[0-9]+-"#,options:.regularExpression) == nil,
                  suffix.range(of:#"MIKAN(?:ACT)?[0-9]+-"#,options:.regularExpression) == nil else { throw Failure.invalid }
            data = Data(text[start...end].utf8)
        } else {
            guard !containsLink(text), !text.contains(where:{ "{}[]".contains($0) }),
                  let range = text.range(of:#"(?<![A-Za-z0-9_-])MIKAN(?:ACT)?[0-9]+-[A-Za-z0-9_-]*"#,
                                         options:.regularExpression) else { throw Failure.invalid }
            let code = text[range]
            guard code.hasPrefix("MIKANACT") else { throw Failure.wrongKind }
            guard code.hasPrefix("MIKANACT1-") else { throw Failure.version }
            guard !text[range.upperBound...].contains("MIKANACT"),
                  let decoded = OfflinePayload.decode(String(code.dropFirst("MIKANACT1-".count)),limit:49152) else {
                throw Failure.damaged
            }
            data = decoded
        }
        guard data.count <= 32768,
              let object = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              Set(object.keys).isSubset(of:["name","steps","script"]),
              let name = (object["name"] ?? defaultName) as? String else { throw Failure.invalid }
        let payload: [String:Any]
        if let nested = object["script"] {
            guard object["steps"] == nil, let script = nested as? [String:Any],
                  script.count == 1 else { throw Failure.invalid }
            payload = script
        } else { payload = object }
        guard let steps = payload["steps"] as? [[String:Any]],
              let raw = try? JSONSerialization.data(withJSONObject:["steps":steps]),
              let script = try? JSONDecoder().decode(ActionScript.self,from:raw) else { throw Failure.invalid }
        // Codable 默认忽略额外字段。逐步核对编码器实际允许的键，拒绝回调、审批与键盘事件。
        let canonical = try JSONEncoder().encode(script.steps)
        guard let allowed = try JSONSerialization.jsonObject(with:canonical) as? [[String:Any]],
              zip(steps,allowed).allSatisfy({ Set($0.keys) == Set($1.keys) }) else { throw Failure.invalid }
        return try CustomActionPreset(name:name,script:script)
    }

    static func aiActionPromptTemplate(english: Bool) -> String {
        let guide = english
            ? "Write a playful Mikan cat skit. Return only one JSON object. Use a name of 1–16 characters and 1–16 steps lasting at most 30 seconds. Use only the forms below. Each move takes 1 second. Other durations are positive seconds. Say 1–240 characters. No links, callbacks, approvals or input events."
            : "为蜜柑猫编一段有趣的短剧。只输出一个 JSON 对象，名字 1–16 字，1–16 步，总时长不超过 30 秒。只能使用以下五种格式。move 固定 1 秒，其余时长为正数，单位秒。台词 1–240 字。禁止链接、回调、审批和输入事件。"
        return """
        \(guide)
        move.side ∈ \(ScriptStep.sides.joined(separator:", "))
        pose.kind ∈ \(ScriptStep.poses.joined(separator:", "))
        prop.kind ∈ \(ScriptStep.props.joined(separator:", "))
        {"name":"\(english ? "Hello" : "打个招呼")","steps":[{"op":"move","side":"right"},{"op":"pose","kind":"hop","duration":1.5},{"op":"prop","kind":"heart","duration":2},{"op":"say","text":"\(english ? "Hi!" : "喵！")","duration":2},{"op":"wait","seconds":1}]}
        """
    }
    #endif
}
