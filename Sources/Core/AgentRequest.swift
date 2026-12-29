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

    struct Payload: Decodable {
        var id, source, title, text, body, callbackUrl, callback, placement: String?
        var sticky, urgent: Bool?
        var retryMinutes, snoozeMinutes, ttl: Int?
        var action: ReminderAction?
        var state: AgentState?
    }

    // Both hosts validate the same source, expiry, priority, placement and callback.
    static func message(_ p: Payload, status: Bool, now: Date) throws -> AgentRequest {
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
        if status {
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
}
