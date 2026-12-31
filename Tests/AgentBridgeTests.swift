import Foundation

extension Checks {
    private static func testMCPSetupPrompt() {
        let json = #"{"mcpServers":{"mikan":{"command":"python3","args":["/Applications/Mikan 测试.app/Contents/Resources/mikan_mcp.py"]}}}"#
        for english in [false, true] {
            let language = english ? "EN" : "ZH"
            let prompt = AgentRequest.mcpPrompt(json:json,english:english)
            let parts = prompt.components(separatedBy:"```json\n\(json)\n```")
            expect(parts.count == 2 && prompt.components(separatedBy:json).count == 2,
                   "\(language) 接入提示词原样包含一份独立的本机配置")
            let consent = english
                ? ["AGENTS.md","already exists","ask once","explicit consent","Never edit project rules","no reply"]
                : ["AGENTS.md","已有蜜柑规则","只问一次","明确同意","不修改项目规则","未回复"]
            expect(consent.allSatisfy(parts[1].contains),"\(language) 接入后仅询问缺失的全局规则并等待明确同意")
            // Windows 动态插入本机配置并使用 CRLF。当前文案加上最长 JSON 仍能一键复制。
            let template = AgentRequest.mcpPrompt(json:"%ls",english:english)
            let windows = template.replacingOccurrences(of:"\n",with:"\r\n")
            expect(template.components(separatedBy:"%ls").count == 2 &&
                   template.replacingOccurrences(of:"%ls",with:json) == prompt &&
                   windows.utf16.count - 3 + 1023 < 2048,
                   "\(language) Windows 提示词仅替换一处配置且未达预览阈值")
        }
    }

    private static func testTaskPresence(_ now: Date) throws {
        var director = MessageDirector(rules:[],now:now)
        func status(_ client: String, _ job: String?, _ state: AgentState, _ at: Double,
                    ttl: Int = 60, heartbeat: Bool = false, link: String? = nil) throws {
            var p = AgentRequest.Payload()
            p.source = client
            p.task_id = job
            p.state = state
            p.ttl = ttl
            p.heartbeat = heartbeat
            p.callbackUrl = link
            let date = now.addingTimeInterval(at)
            guard case let .status(value,card) = try AgentRequest.message(p,status:true,now:date) else {
                fatalError("missing task")
            }
            director.update(value,message:card,now:date)
        }
        func step(_ offset: Double) -> DirectorPulse {
            director.step(now:now.addingTimeInterval(offset),placement:.followCat)
        }
        try status("Codex","alpha",.working,0,ttl:4)
        let first = step(0).presence
        try status("Codex","alpha",.working,1,ttl:16,heartbeat:true)
        let renewed = step(1).presence
        expect(renewed.updateID == first.updateID && renewed.ttl == 16,"续期只延长同一任务，沿用工作进度")
        try status("Codex","beta",.working,2)
        try status("Claude",nil,.working,3)
        try status("Codex","alpha",.working,4,ttl:1,heartbeat:true)
        let parallel = step(4).presence
        expect(parallel.workingMask == 3 && parallel.source == "Claude" && director.pool.activeSources.count == 3,
               "两个来源、三个任务只显示两位搭档，短心跳不会缩短原期限或抢占")
        try status("Codex","beta",.waitingApproval,5,link:"vscode://project/file")
        try status("Claude","deploy",.waitingApproval,6,link:"cursor://project/change")
        try status("Codex","beta",.working,7,heartbeat:true)
        let approval = step(7)
        expect(approval.message?.id == approval.presence.task.cardID && approval.presence.taskID == "beta" &&
               approval.presence.workmate == .codex && approval.message?.callbackURL?.scheme == "vscode" &&
               director.queue.pending.count == 1,"并行审批按卡片选择搭档，迟到的心跳不撤回审批")
        try status("Codex",nil,.idle,8)
        expect(step(8).message == approval.message,"旧客户端的无任务状态不覆盖具名任务")
        try status("Codex","beta",.idle,9)
        let next = step(9)
        expect(next.presence.workmate == .claude && next.message?.callbackURL?.scheme == "cursor" &&
               next.message?.source == "Claude · deploy","只结束指定任务，另一张审批保留独立回跳地址")
        try status("Claude","deploy",.idle,10)
        try status("Claude",nil,.idle,11)
        expect(step(11).presence.taskID == "alpha","解除审批后继续之前的工作")
        try status("Codex","alpha",.working,18,heartbeat:true)
        expect(step(18).presence.state == .idle && director.pool.activeSources.isEmpty,"心跳不能复活过期任务")
        expect(AgentTask(source:"A/B",id:"C").cardID != AgentTask(source:"B",id:"C.A").cardID &&
               AgentTask(source:"A/B",id:nil).cardID == "status-A/B","保留旧卡标识，带任务的卡片不会串号")
    }

    private static func testTaskTransitions(_ now: Date) throws {
        var cat = Motion(companionSeed:6,live:true)
        var o = Options()
        o.workmateMode = .partner
        let mouse = V2(730,452)
        cat.place(at:mouse,o)
        var director = MessageDirector(rules:[],now:now)
        func report(_ source: String, _ job: String, _ state: AgentState, _ seconds: Double, renew: Bool = false) throws {
            var request = AgentRequest.Payload()
            request.source = source
            request.task_id = job
            request.state = state
            request.heartbeat = renew
            let date = now.addingTimeInterval(seconds)
            guard case let .status(value,message) = try AgentRequest.message(request,status:true,now:date) else {
                fatalError("missing state")
            }
            director.update(value,message:message,now:date)
            director.advance(&cat,now:date,placement:.followCat)
        }
        func perform() {
            for _ in 0..<115 { cat.step(1/60,mouse:mouse,bounds:V4(0,0,1512,982),options:o) }
        }
        try report("Codex","one",.working,0)
        perform()
        let age = cat.delivery.age
        try report("Claude","two",.working,2)
        expect(age > 0.8 && cat.delivery.age == age && cat.delivery.workmate == .claude,
               "第二项工作接上正在敲的光屏，不重播入场")
        try report("Claude","two",.idle,3)
        expect(cat.delivery.age == age && cat.delivery.workmate == .codex,"并行任务退场也保留敲击节奏")
        cat.recall()
        try report("Codex","one",.working,4,renew:true)
        expect(!cat.delivery.active,"心跳不撤销手动叫回")
        try report("Codex","review",.waitingApproval,5)
        perform()
        let first = cat.delivery.age
        try report("Codex","test",.waitingApproval,7)
        expect(first > 0.8 && cat.delivery.age == first && cat.agentPresence.taskID == "review",
               "排队的新审批不打断当前动作")
        try report("Codex","review",.idle,8)
        expect(cat.agentPresence.taskID == "test" && cat.delivery.age == 0 &&
               cat.delivery.state == .waitingApproval,"同来源第二项审批获得自己的提醒动作")
        try report("Codex","test",.idle,9)
        expect(!cat.delivery.active,"临时审批结束后不重开已叫回的旧工作")
        try report("Codex","one",.working,10)
        expect(cat.delivery.state == .working,"真正的新上报仍可接手")
    }

    static func testAgentBridge() throws {
        testMCPSetupPrompt()
        let now = Date(timeIntervalSince1970:1000)
        try testTaskPresence(now)
        try testTaskTransitions(now)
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
        expect((try? http("POST /v1/script",#"{"steps":[{"op":"say","text":" ","duration":1}]}"#)) == nil,
               "旧提醒恢复逻辑不接受来自 HTTP 的空白台词")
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
        guard case let .status(renew,nil) = try link("status?state=thinking&task_id=mac.1&heartbeat=true") else { fatalError() }
        expect(renew.heartbeat && renew.taskID == "mac.1","兼容 URL 的任务标识和续期")
        for invalid in [#"{"state":"working","task_id":""}"#, #"{"state":"working","task_id":"a/b"}"#,
                        #"{"state":"working","task_id":"猫"}"#, #"{"state":"done","heartbeat":true}"#,
                        #"{"state":"working","heartbeat":true,"text":"x"}"#,
                        #"{"state":"working","heartbeat":true,"text":"","body":"x"}"#,
                        #"{"state":"working","heartbeat":true,"callbackUrl":"vscode://open"}"#] {
            expect((try? http("POST /v1/status",invalid)) == nil,"拒绝非法任务标识和带副作用的续期")
        }
        expect((try? http("POST /v1/notify",#"{"text":"x","id":"status@a/Codex"}"#)) == nil,
               "自定义消息不能冒用任务卡片标识")
        expect((try? http("POST /v1/notify",#"{"text":"legacy","id":"status@home"}"#)) != nil,
               "不占用旧客户端的普通通知 ID")
        expect(AgentTask.owns(AgentTask(source:"\u{301}a/b",id:"task").cardID),
               "组合字符开头的来源也能认出自己的审批卡")
        expect(AgentTask.valid(String(repeating:"a",count:64)) && !AgentTask.valid(String(repeating:"a",count:65)),
               "任务标识最多 64 个 ASCII 字符")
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
