import Foundation

extension Checks {
    static func testAgentBridge() throws {
        let now = Date(timeIntervalSince1970:1000)
        func link(_ path: String) throws -> AgentRequest {
            try AgentRequest.parse(url:URL(string:"mikan://" + path)!,now:now)
        }
        guard case let .notify(card) = try link("notify?title=QA&text=Hello%20Mikan&sticky=1&placement=auto&callback=orca%3A%2F%2Fsession") else { fatalError() }
        expect(card.sticky && card.body == "Hello Mikan" && card.placement == nil && card.effectiveSnoozeMinutes == 10 &&
               card.callbackURL?.scheme == "orca","URL 通知解码和跳转协议")
        guard case let .status(state,message) = try link("status?state=waitingApproval&source=QA&ttl=30") else { fatalError() }
        expect(state.ttl == 30 && message?.cardKind == .approval && message?.expiresAt == now.addingTimeInterval(30),
               "审批卡遵守显式指定的过期时间")
        guard case let .preview(code) = try link("import-cat?code=MIKAN1-abc") else { fatalError() }
        expect(code == "MIKAN1-abc","工坊分享码路由")
        for invalid in ["notify?title=a&title=b","notify?title=a&callback=javascript%3Aalert",
                        "notify?title=a&callback=file%3A%2F%2Ftest","status?state=working&ttl=-1",
                        "status?state=shell","import-cat?code=oops","script?steps=foo"] {
            expect((try? link(invalid)) == nil,"拒绝非法链接 \(invalid)")
        }

        func http(_ route: String, _ body: String = "", auth: String = "Bearer test", length: Int? = nil) throws -> AgentRequest? {
            let header = "\(route) HTTP/1.1\r\nAuthorization: \(auth)\r\nContent-Length: \(length ?? body.utf8.count)\r\n\r\n"
            return try AgentRequest.parse(http:Data((header+body).utf8),token:"test",now:now)
        }
        for auth in ["","Basic test","Bearer TEST","Bearer test-more"] {
            do { _ = try http("GET /v1/health",auth:auth); expect(false,"鉴权不能绕过") }
            catch AgentRequest.Failure.unauthorized { expect(true,"未授权返回 401") }
        }
        guard case .health = try http("GET /v1/health"),
              case .notify = try http("POST /v1/notify",#"{"text":"中文"}"#),
              case .status = try http("POST /v1/status",#"{"state":"done"}"#),
              case .script = try http("POST /v1/script",#"{"steps":[{"op":"pose","kind":"stretch","duration":2}]}"#),
              case .preview = try http("POST /v1/cat/preview",#"{"name":"栗子"}"#),
              case .dismiss = try http("POST /v1/dismiss",#"{"id":"1"}"#)
        else { fatalError("HTTP 路由不完整") }
        expect(true,"HTTP 六条路由按正文 UTF-8 字节数解析")
        guard case let .status(_,approval?) = try http("POST /v1/status",#"{"state":"waitingApproval","source":"Codex"}"#),
              case let .status(_,progress?) = try http("POST /v1/status",#"{"state":"working","text":"处理中"}"#)
        else { fatalError() }
        expect(approval.id == "status-Codex" && approval.expiresAt == nil &&
               progress.cardKind == .announcement && progress.expiresAt == now.addingTimeInterval(60),
               "HTTP 仅待审批卡默认常驻")
        guard case let .notify(reminder) = try http("POST /v1/notify",#"{"text":"喝水","snoozeMinutes":1}"#)
        else { fatalError() }
        expect(reminder.effectiveSnoozeMinutes == 1,"HTTP 指定推迟分钟数")
        for minutes in [0,1441] {
            expect((try? http("POST /v1/notify","{\"text\":\"x\",\"snoozeMinutes\":\(minutes)}")) == nil,
                   "拒绝超范围的推迟时间 \(minutes)")
        }
        let codeData = "MIKAN1-abc"
        guard case let .preview(raw) = try http("POST /v1/cat/preview",codeData) else { fatalError() }
        expect(raw == codeData,"HTTP 直接传入分享码")
        let template = #"{"text":"*"}"#
        let payload = template.replacingOccurrences(of:"*",with:String(repeating:"a",count:65536-template.utf8.count+1))
        guard case .notify = try http("POST /v1/notify",payload) else { fatalError() }
        expect(payload.utf8.count == 65536,"允许恰好 64 KB 的 JSON 正文")
        let duplicate = "Bearer test\r\nAuthorization: Bearer test"
        expect((try? http("GET /v1/health",auth:duplicate)) == nil,"拒绝重复 Authorization")
        let partial = try http("POST /v1/notify","{",length:2)
        expect(partial == nil,"等待余下的 HTTP 分片")
        do { _ = try http("POST /v1/notify",length:65537); expect(false,"超限正文不能接收") }
        catch AgentRequest.Failure.tooLarge { expect(true,"超过 64 KB 在读正文前拒绝") }
        expect((try? http("POST /v1/notify",#"{"text":"x","callbackUrl":"javascript:bad"}"#)) == nil,
               "HTTP 非法回调拒绝")
    }
}
