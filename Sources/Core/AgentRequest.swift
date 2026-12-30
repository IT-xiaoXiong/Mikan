import Foundation

enum AgentRequest {
    case health
    case notify(CompanionMessage)
    case status(AgentPresence,CompanionMessage?)
    case script(ActionScript)
    case preview(String)
    case dismiss(String)

    // Windows 构建也从这里导出双语文本。JSON 使用各宿主实际安装路径。
    static func mcpPrompt(json: String, english: Bool) -> String {
        if english {
            return """
            Please connect the local Mikan MCP server to this client. Merge the configuration below into the existing MCP settings, adapting the format if needed. Keep other servers and preferences intact. Check that all five Mikan tools load and tell me if I need to restart the client.

            ```json
            \(json)
            ```

            Use mikan_set_status with working for longer tasks. When I need to decide, use waitingApproval or mikan_remind and wait for my reply in the original chat. Report blockers with error and completion with done or a short mikan_say message. Keep private details out of reminders. If Mikan is unavailable, continue the task.
            """
        }
        return """
        请帮我把本机蜜柑 MCP 服务接入当前客户端。将下面的配置合并到已有 MCP 设置中，按客户端需要转换格式，保留其他服务和偏好。完成后检查蜜柑的 5 个工具是否可用，如需重启请告诉我。

        ```json
        \(json)
        ```

        耗时任务开始时用 mikan_set_status 上报 working。需要我决定时上报 waitingApproval 或调用 mikan_remind，并在原会话等待我回复。遇到阻塞时上报 error，完成时上报 done 或用 mikan_say 简报结果。提醒中请勿包含隐私信息，蜜柑不可用时继续原任务。
        """
    }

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
