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
            Connect the local Mikan MCP server to this client. Merge these settings in its format, preserving other servers and preferences. Check all five Mikan tools and tell me if a restart is needed.

            ```json
            \(json)
            ```

            After setup, check this client's global rules (e.g. AGENTS.md). Skip if unsupported, the path is unclear or a Mikan rule already exists. Otherwise show the path and ask once in this chat whether to add the rule below for all projects. Append only that rule with my explicit consent. Never edit project rules. A refusal or no reply leaves MCP setup intact.

            Mikan reminders
            Stay quiet for chat, quick tasks, progress and retries. For long tasks, only the main agent reports working once via mikan_set_status, then done or one mikan_say. If my decision is essential, use waitingApproval or mikan_remind once and wait in the original chat. Use error only for blockers. Omit private details. Continue if Mikan is unavailable.
            """
        } else {
            return """
            请帮我把本机蜜柑 MCP 服务接入当前客户端。将下面的配置合并到已有 MCP 设置中，按客户端需要转换格式，保留其他服务和偏好。完成后检查蜜柑的 5 个工具是否可用，如需重启请告诉我。

            ```json
            \(json)
            ```

            接入后，检查当前客户端的用户级全局规则（如 AGENTS.md）。不支持全局规则、无法确认路径或已有蜜柑规则就跳过。否则请说明目标路径，在本次对话中只问一次「要把下面的蜜柑提醒规则加到全局，让所有项目都用吗？」只有我明确同意后，才追加下方规则，保留原文，不修改项目规则。拒绝或未回复都不影响 MCP 接入。

            蜜柑提醒
            闲聊、简单问题、短操作、中间进度和重试不提醒。耗时任务只由主会话用 mikan_set_status 上报一次 working，完成时上报 done 或用 mikan_say 简报一次。确实需要我决定时，用 waitingApproval 或 mikan_remind 提醒一次，在原会话等我回复。仅在无法继续时上报 error。提醒不含隐私，蜜柑不可用时继续原任务。
            """
        }
    }

    enum Failure: Int, Error {
        case invalid = 400, unauthorized = 401, missing = 404, tooLarge = 413
    }

    struct Payload: Decodable {
        var id, source, title, text, body, callbackUrl, callback, placement: String?
        var task_id: String?
        var sticky, urgent, heartbeat: Bool?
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
        if let task = p.task_id {
            guard status, AgentTask.valid(task), source.utf16.count <= 128 else { throw Failure.invalid }
        }
        if p.heartbeat == true {
            guard status, p.state == .working || p.state == .thinking,
                  body.isEmpty, p.body?.isEmpty != false, p.title == nil,
                  p.callback == nil, p.callbackUrl == nil else { throw Failure.invalid }
        }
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
            let presence = AgentPresence(state:state,source:source,ttl:Float(ttl),
                                         taskID:p.task_id,heartbeat:p.heartbeat ?? false)
            guard state != .idle, !body.isEmpty || state == .waitingApproval || p.title != nil else {
                return .status(presence,nil)
            }
            message.id = presence.task.cardID
            message.source = presence.task.label
            if p.title == nil && state != .waitingApproval { message.title = message.source }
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
        guard p.title != nil || !body.isEmpty, !AgentTask.owns(message.id), !message.id.hasPrefix("local-")
        else { throw Failure.invalid }
        return .notify(message)
    }
}
