import Foundation

enum AgentRequest {
    case health
    case notify(CompanionMessage)
    case status(AgentPresence,CompanionMessage?)
    case script(ActionScript)
    case preview(String)
    case dismiss(String)

    enum Failure: Int, Error {
        case invalid = 400, unauthorized = 401, missing = 404, tooLarge = 413
    }

    private struct Payload: Decodable {
        var id, source, title, text, body, callbackUrl, callback, placement: String?
        var sticky, urgent: Bool?
        var retryMinutes, snoozeMinutes, ttl: Int?
        var action: ReminderAction?
        var state: AgentState?
    }

    static func parse(url: URL, now: Date) throws -> AgentRequest {
        guard let parts = URLComponents(url:url,resolvingAgainstBaseURL:false), parts.scheme?.lowercased() == "mikan",
              let host = parts.host, parts.user == nil, parts.password == nil, parts.port == nil,
              parts.path.isEmpty, parts.fragment == nil else { throw Failure.invalid }
        var fields: [String:Any] = [:]
        for item in parts.queryItems ?? [] {
            guard let value = item.value, fields[item.name] == nil else { throw Failure.invalid }
            switch item.name {
            case "sticky","urgent":
                guard ["0","1","true","false"].contains(value) else { throw Failure.invalid }
                fields[item.name] = value == "1" || value == "true"
            case "ttl","retryMinutes","snoozeMinutes":
                guard let number = Int(value) else { throw Failure.invalid }
                fields[item.name] = number
            default: fields[item.name] = value
            }
        }
        switch host {
        case "notify","status":
            return try decode(path:"/v1/"+host,data:JSONSerialization.data(withJSONObject:fields),now:now)
        case "import-cat":
            guard let code = fields["code"] as? String, code.hasPrefix("MIKAN1-") else { throw Failure.invalid }
            return .preview(code)
        default: throw Failure.missing
        }
    }

    private static func decode(path: String, data: Data, now: Date) throws -> AgentRequest {
        let decoder = JSONDecoder()
        switch path {
        case "/v1/script": return .script(try decoder.decode(ActionScript.self,from:data))
        case "/v1/cat/preview":
            if data.starts(with:"MIKAN1-".utf8) { return .preview(String(decoding:data,as:UTF8.self)) }
            let object = try JSONSerialization.jsonObject(with:data,options:.fragmentsAllowed)
            if let code = object as? String { return .preview(code) }
            guard let fields = object as? [String:Any] else { throw Failure.invalid }
            if let code = fields["code"] as? String { return .preview(code) }
            let recipe = fields["recipe"] as? [String:Any] ?? fields
            return .preview(String(decoding:try JSONSerialization.data(withJSONObject:recipe),as:UTF8.self))
        case "/v1/dismiss":
            guard let id = try decoder.decode(Payload.self,from:data).id, !id.isEmpty else { throw Failure.invalid }
            return .dismiss(id)
        case "/v1/notify","/v1/status": break
        default: throw Failure.missing
        }
        let p = try decoder.decode(Payload.self,from:data)
        let source = p.source ?? "Agent"
        let ttl = p.ttl ?? 60, retry = p.retryMinutes ?? 5
        let body = p.text ?? p.body ?? ""
        guard !source.isEmpty, source.count <= 64, (1...86400).contains(ttl), (1...1440).contains(retry),
              (1...1440).contains(p.snoozeMinutes ?? 10),
              p.title?.isEmpty != true, p.id?.isEmpty != true else { throw Failure.invalid }
        var callback: URL?
        if let raw = p.callbackUrl ?? p.callback {
            guard let url = URL(string:raw), CompanionMessage.allowedCallback(url) else { throw Failure.invalid }
            callback = url
        }
        var placement: BubblePlacement?
        if let value = p.placement, value != "auto" {
            guard let choice = BubblePlacement(rawValue:value) else { throw Failure.invalid }
            placement = choice
        }
        let expiry = now.addingTimeInterval(Double(ttl))
        var message = CompanionMessage(id:p.id ?? UUID().uuidString,source:source,title:p.title ?? source,
                                       body:body,action:p.action ?? .alert,sticky:p.sticky ?? false,
                                       retryMinutes:retry,snoozeMinutes:p.snoozeMinutes,urgent:p.urgent ?? false,placement:placement,
                                       callbackURL:callback,createdAt:now,expiresAt:p.ttl == nil ? nil : expiry)
        if path == "/v1/status" {
            guard let state = p.state else { throw Failure.invalid }
            let presence = AgentPresence(state:state,source:source,ttl:Float(ttl))
            guard state != .idle, !body.isEmpty || state == .waitingApproval || p.title != nil else {
                return .status(presence,nil)
            }
            message.id = "status-" + source
            message.approval = state == .waitingApproval
            if state == .waitingApproval {
                // 审批卡仅受显式 ttl 限制，不继承状态动画的默认 60 秒期限。
                message.title = p.title ?? "等待审批"
                if body.isEmpty { message.body = "请回到会话查看并决定是否允许。" }
                message.sticky = true
                message.urgent = true
            } else {
                message.expiresAt = expiry
            }
            return .status(presence,message)
        }
        guard p.title != nil || !body.isEmpty, !message.id.hasPrefix("status-"), !message.id.hasPrefix("local-")
        else { throw Failure.invalid }
        return .notify(message)
    }

    // 每条连接只接受一次定长请求，头部与正文分别限长。nil 表示尚未收齐。
    static func parse(http data: Data, token: String, now: Date) throws -> AgentRequest? {
        guard let split = data.range(of:Data("\r\n\r\n".utf8)) else {
            if data.count > 16384 { throw Failure.tooLarge }
            return nil
        }
        guard split.lowerBound <= 16384, let head = String(data:data[..<split.lowerBound],encoding:.utf8)
        else { throw Failure.invalid }
        let lines = head.components(separatedBy:"\r\n")
        let request = lines[0].components(separatedBy:" ")
        guard request.count == 3, request[2] == "HTTP/1.1" else { throw Failure.invalid }
        var headers: [String:String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of:":") else { throw Failure.invalid }
            let key = line[..<colon].lowercased()
            guard !key.isEmpty, headers[key] == nil else { throw Failure.invalid }
            headers[key] = line[line.index(after:colon)...].trimmingCharacters(in:.whitespaces)
        }
        guard !token.isEmpty, headers["authorization"] == "Bearer " + token else { throw Failure.unauthorized }
        guard headers["transfer-encoding"] == nil,
              let size = Int(headers["content-length"] ?? "0"), size >= 0 else { throw Failure.invalid }
        guard size <= 65536 else { throw Failure.tooLarge }
        let body = data[split.upperBound...]
        guard body.count >= size else { return nil }
        guard body.count == size else { throw Failure.invalid }
        if request[0] == "GET" && request[1] == "/v1/health" { return .health }
        guard request[0] == "POST" else { throw Failure.missing }
        return try decode(path:request[1],data:body,now:now)
    }
}
