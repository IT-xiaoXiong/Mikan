import Foundation
import simd

extension Checks {
    static func testBubbleClearance() {
        let card = V2(332,170)
        let frame = V4(-1428,40,-12,948)
        func place(_ center: V2, _ size: Float, _ top: Bool, _ area: V4) -> BubbleClearance {
            let result = BubbleClearance(catCenter:center,effectiveSize:size,hasHat:true,onTop:top,
                                         pinned:false,cardSize:card,visibleFrame:area,topLimitY:area.w)
            let lo = result.cardOrigin, hi = lo+card, cat = result.catBounds
            precondition(lo.x >= area.x && hi.x <= area.z && lo.y >= area.y && hi.y <= area.w)
            precondition(hi.x <= cat.x || lo.x >= cat.z || hi.y <= cat.y || lo.y >= cat.w)
            if top { precondition(hi.y <= min(area.w,cat.y-8)+0.001) }
            return result
        }
        for x: Float in [-1428,-720,-12] {
            for y: Float in [40,494,948] {
                let result = place(V2(x,y),184,false,frame)
                precondition(result.tail == (y == 948 ? .top : .bottom))
            }
        }
        let narrow = V4(0,0,1000,340)
        expect(place(V2(188,170),132,false,narrow).tail == .left &&
               place(V2(812,170),132,false,narrow).tail == .right,"桌面四角、负坐标与左右侧移均在屏内且不碰头饰或脚掌")
        for mode in TopSizeMode.allCases {
            var o = Options(size:184)
            o.top.scope = .topOnly
            o.top.sizeMode = mode
            for h: Float in [24,32,38] {
                let z = PerchZones(barMinY:982-h,barMaxY:982,barHeight:h,notch:nil,
                                   leftZone:V4(0,982-h,760,982),trayZone:V4(760,982-h,1512,982))
                var motion = Motion()
                motion.setPresence(AgentPresence(state:.working))
                for _ in 0..<130 {
                    motion.step(1/60,mouse:V2(560,100),bounds:V4(0,0,1512,982),options:o,perch:z)
                }
                let unit = (motion.effectiveSize/3.55*canvasSpan).rounded()/canvasSpan
                let center = motion.center
                precondition(motion.onTop && motion.pose.activity.keyboard.reveal > 0.99)
                let result = place(center,motion.effectiveSize,true,V4(12,12,1500,z.barMinY-12))
                precondition(result.tail == .top)
                if mode == .fitNotch {
                    let keyboardBottom = KeyLayout.grid.z-2.5*KeyLayout.grid.y-0.093-0.051-0.064
                    precondition(center.y+(keyboardBottom-0.10)*unit >= z.barMinY)
                    let data = Rig(motion.pose,options:o).pack(o,pixels:112)
                    for i in stride(from:Rig.headerCount+3,to:data.count,by:4) where data[i] != .zero {
                        precondition(center.y+(data[i].w-0.55+0.125)*unit <= z.barMaxY)
                    }
                } else {
                    precondition(z.barMaxY-center.y <= (motion.effectiveSize < 66 ? 1.31 : 1.61)*unit)
                    if mode == .cozy { precondition(center.y > z.barMinY-2) }
                }
            }
            expect(true,"顶部 \(mode) 传话按坐姿对齐，五排键盘及耳尖适配贴合档，尖角避开猫咪")
        }
    }

    static func testReminderUpgrade() throws {
        testBubbleClearance()
        let now = Date(timeIntervalSince1970:1000)
        func at(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }
        var d = MessageDirector(rules:[],now:now)
        var motion = Motion()
        let states: [AgentState] = [.done,.thinking,.working,.error,.waitingApproval]
        for (i,state) in states.enumerated() {
            d.update(.init(state:state,source:state.rawValue,ttl:Float(10-i)),message:nil,now:now)
            precondition(d.pool.resolved.state == state)
        }
        d.update(.init(state:.waitingApproval,source:"new"),message:nil,now:now)
        precondition(d.pool.resolved.source == "new")
        d.update(.init(state:.idle,source:"new"),message:nil,now:now)
        for s in 5...10 {
            d.advance(&motion,now:at(Double(s)),placement:.followCat)
            precondition(motion.agentPresence.state == (s == 10 ? .idle : states[9-s]))
        }
        expect(d.pool.activeSources.isEmpty,"各来源独立 TTL，审批优先、同级取最近，单个空闲不抹除其他来源")
        for i in 0..<24 {
            d.notify(CompanionMessage(source:"A",title:String(i),body:"",createdAt:now),now:now)
        }
        expect(d.history.count == 20 && d.history.first?.message.title == "23" && d.history.last?.message.title == "4",
               "消息历史按入队顺序保留最近二十条")
        d.removeHistory(d.history[1].id)
        precondition(d.history.count == 19 && d.queue.pending.count == 23)
        d.removeHistory()
        precondition(d.history.isEmpty)
        d = MessageDirector(rules:[],now:now)
        let water = ReminderRule.presets[0].message(at:now), pill = ReminderRule.presets[1].message(at:now)
        d.notify(water,now:now)
        d.respond(water,snooze:true,now:now)
        d.notify(pill,now:now)
        d.notify(.init(source:"Agent",title:"test",body:"",sticky:true,createdAt:now),now:now)
        let data = try JSONEncoder().encode(d.queue.snapshot)
        let saved = try JSONDecoder().decode(QueueSnapshot.self,from:data)
        var reopened = MessageDirector(rules:[],now:at(601),history:d.history,snapshot:saved)
        reopened.tick(now:at(602))
        expect(reopened.queue.active == pill && reopened.queue.pending == [water] && reopened.queue.snapshot.deferred.isEmpty &&
               reopened.history.count == 3,"仅恢复本地强提醒，过期推迟项只补发一次且不重复记录")
        reopened.respond(pill,snooze:false,now:at(603))
        expect(reopened.queue.snapshot.sticky.isEmpty && reopened.history[1].status == .acknowledged,
               "确认同步清理恢复队列和处理态")
        var focus = FocusTimer()
        for preset in FocusTimer.Preset.allCases {
            let (work,rest) = preset == .custom ? (2,1) : preset.minutes
            focus.start(focus:work,rest:rest,now:now)
            focus.pause(now:at(10))
            precondition(focus.tick(now:at(6000)) == nil && focus.remaining == work*60-10)
            focus.resume(now:at(100))
            let end = Double(work*60+90)
            precondition(focus.tick(now:at(end)) == .stretch && focus.phase == .breaking)
            precondition(focus.tick(now:at(end+Double(rest*60))) == .water && focus.phase == .idle)
            precondition(focus.tick(now:at(9999)) == nil)
        }
        focus.start(focus:2,rest:1,now:now)
        focus.reset()
        expect(focus == FocusTimer(),"专注暂停、恢复、休息、重置与到点单次提醒")
    }

    static func testAgentCards() throws {
        try testReminderUpgrade()
        let now = Date(timeIntervalSince1970:1000)
        var queue = MessageQueue()
        var notice = CompanionMessage(source:"Codex",title:"完成",body:"检查通过",createdAt:now)
        expect(notice.cardKind == .announcement,"普通 Agent 播报只需关闭")
        queue.enqueue(notice,now:now)
        queue.tick(now:now.addingTimeInterval(14))
        expect(queue.active == notice,"播报显示满十五秒前保留")
        queue.tick(now:now.addingTimeInterval(15))
        expect(queue.active == nil,"播报十五秒后自动消失")
        queue.enqueue(notice,now:now)
        queue.markVisible(now:now.addingTimeInterval(1))
        queue.tick(now:now.addingTimeInterval(15))
        expect(queue.active == notice,"跳下来的时间不减少十五秒阅读时间")
        queue.tick(now:now.addingTimeInterval(16))
        expect(queue.active == nil,"从开口时刻计时")
        expect(ReminderRule.presets.allSatisfy { $0.message(at:now).cardKind == .reminder },
               "只有本地提醒保留完成和推迟，不受强提醒开关影响")
        notice.sticky = true
        notice.snoozeMinutes = 1
        expect(notice.cardKind == .notice,"外部常驻提醒即使带旧推迟参数也只需知道了")
        queue.enqueue(notice,now:now)
        let shown = queue.revision
        queue.tick(now:now.addingTimeInterval(299))
        expect(queue.active == notice && queue.revision == shown,"常驻提醒保持到重提时间")
        queue.tick(now:now.addingTimeInterval(300))
        expect(queue.active == notice && queue.revision == shown+1,"外部常驻提醒默认五分钟重提")
        queue.acknowledge(notice.id,now:now.addingTimeInterval(301))
        queue.tick(now:now.addingTimeInterval(601))
        expect(queue.active == nil,"收起外部常驻提醒后停止重提")
        notice.id = "status-Codex"
        expect(notice.cardKind == .approval,"兼容旧版常驻审批状态")
        notice.approval = false
        expect(notice.cardKind == .notice,"明确标记为非审批的常驻状态使用通知卡")
        let url = URL(string:"mikan://status?source=Codex&state=waitingApproval&retryMinutes=2")!
        guard case let .status(presence,card?) = try AgentRequest.parse(url:url,now:now) else { fatalError() }
        expect(card.cardKind == .approval && card.sticky && card.urgent && card.expiresAt == nil && presence.ttl == 60,
               "审批卡不继承 Agent 状态的默认过期时间")
        queue.enqueue(card,now:now)
        let revision = queue.revision
        queue.tick(now:now.addingTimeInterval(61))
        expect(queue.active == card && queue.revision == revision,"超过一分钟审批卡仍常驻")
        queue.tick(now:now.addingTimeInterval(120))
        expect(queue.active == card && queue.revision == revision+1 && queue.pending.isEmpty,
               "按指定周期重播审批动作，不重复排队")
        var other = card
        other.id = "status-Claude"
        other.source = "Claude"
        queue.enqueue(other,now:now.addingTimeInterval(120))
        queue.dismiss(card.id,now:now.addingTimeInterval(121))
        expect(queue.active == other && queue.pending.isEmpty,"按来源撤回后保留另一位 Agent 的审批")
        queue.acknowledge(other.id,now:now.addingTimeInterval(122))
        queue.tick(now:now.addingTimeInterval(500))
        expect(queue.active == nil,"知道了只收起卡片并停止重试")
    }

    static func testDelivery() throws {
        let bounds = V4(0,0,1512,982), mouse = V2(720,420)
        let bar = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                             leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        for shelf in [bar,PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!] {
            for scope in [ActivityScope.both,.topOnly] {
                for follows in [false,true] {
                    var o = Options()
                    o.top.scope = scope
                    o.habits.independent = false // manual visits can still return
                    var cat = Motion(companionSeed:23)
                    func frame() { cat.step(1/60,mouse:mouse,bounds:bounds,options:o,perch:shelf) }
                    frame()
                    cat.triggerTop(.topSleep)
                    for _ in 0..<160 { frame() }
                    expect(cat.onTop,"提醒前在顶部或任务栏")
                    let origin = cat.center
                    cat.followingMessage = follows
                    cat.announce(.water)
                    var inFlight=0, cup=false, peak: Float=0
                    let jumps = follows && scope == .both
                    for i in 0..<220 {
                        let before=cat.center
                        frame()
                        if cat.landingForMessage {
                            inFlight += 1
                            peak = max(peak,cat.pose.activity.performance.leap)
                            precondition(cat.worldActor == nil && simd_distance(cat.center,before)<24 && !cat.onTop)
                            if i == 18 { cat.announce(.pill) } // priority changes do not restart a jump
                        } else if cat.worldActor?.kind == (jumps ? .pill : .cup) { cup = true }
                    }
                    expect(cup && cat.onTop != jumps,"限制在顶部和固定右上角不强制离开")
                    expect(jumps ? (55...65).contains(inFlight) && peak>0.4 && abs(origin.y-cat.center.y)>70 : inFlight==0,
                           "跟随气泡只跳一次，落地后演出当前消息")
                }
            }
        }
        for top in [false,true] {
            var o = Options()
            o.top.scope = top ? .topOnly : .desktopOnly
            var m = Motion(companionSeed:5)
            func frames(_ count: Int, pointer: V2 = mouse) {
                for _ in 0..<count { m.step(1/60,mouse:pointer,bounds:bounds,options:o,perch:bar) }
            }
            frames(2)
            let caret = mouse + V2(4,1)*o.unit
            m.key(caret:caret)
            m.announce(.water)
            frames(130)
            expect(m.onTop == top && m.worldActor?.kind == .cup && m.pose.happy > 0.5,"到达后举杯")
            expect(top ? m.bubbleAnchor.x == m.center.x && m.bubbleAnchor.y < bar.barMinY && m.center.x > 852 :
                   m.bubbleAnchor.x > m.center.x && m.bubbleAnchor.y > m.center.y && simd_distance(mouse,m.center) > 3*o.unit &&
                   simd_distance(caret,m.center) > 3*o.unit,"刘海旁或光标与插入点之外的气泡锚点")
            m.announce(.pill)
            frames(60)
            expect(m.worldActor?.kind == .pill,"举药丸")
            m.announce(.stretch)
            frames(60)
            expect(m.pose.stretch > 0.9,"伸懒腰")
            m.announce(.report)
            frames(60)
            expect(m.pose.activity.keyboard.reveal > 0.9,"敲键盘")
            for state in AgentState.allCases {
                m.cancelDelivery()
                m.setPresence(AgentPresence(state:state,ttl:3))
                var seen = false
                for _ in 0..<160 {
                    frames(1)
                    switch state {
                    case .idle: seen = !m.delivery.active
                    case .thinking: seen = seen || m.pose.tilt > 0.4
                    case .working: seen = seen || m.pose.activity.keyboard.reveal > 0.9
                    case .waitingApproval: seen = seen || m.pose.activity.puff > 0.5
                    case .error: seen = seen || m.pose.fall > 0.5
                    case .done: seen = seen || (m.worldActor?.kind == .heart && m.pose.hop > 0.3)
                    }
                }
                frames(22)
                expect(seen && !m.delivery.active && m.agentPresence.state == .idle,"双场景状态及到期 \(state)")
            }
            let script = try ActionScript(steps:[.move(side:"right"),.prop(kind:"pill",duration:1),
                                                  .say(text:"到啦",duration:4)])
            m.announce(script:script)
            frames(250)
            expect(m.delivery.speech == "到啦","双场景剧本播报")
            frames(1,pointer:m.center)
            expect(!m.delivery.active,"鼠标靠近中断")
            m.announce(script:script)
            m.recall()
            expect(!m.delivery.active,"叫回中断")
        }
    }

    static func testReminders() throws {
        try testDelivery()
        try testAgentCards()
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT:0)!
        let start = calendar.date(from:DateComponents(year:2026,month:12,day:24,hour:23,minute:59))!
        func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        var rules = ReminderRule.presets
        for i in rules.indices { rules[i].enabled = true }
        rules[1].schedule = .daily(hour:0,minute:0)
        rules[1].additionalTimes = [7*60]
        rules[0].activeHours = 8..<18
        var clock = ReminderScheduler(rules:rules,now:start,calendar:calendar)
        expect(clock.tick(now:at(59)).isEmpty,"午夜前不提前提醒")
        let pill = clock.tick(now:at(60))
        expect(pill.count == 1 && pill[0].sticky && pill[0].retryMinutes == 5,"跨午夜吃药强提醒")
        expect(clock.tick(now:at(3600)).map(\.action) == [.stretch],"间隔提醒遵守工作时段")
        expect(clock.tick(now:at(7*3600+60)).map(\.action) == [.pill,.stretch],"每日多个时刻，休眠期间合并间隔")
        expect(clock.tick(now:at(8*3600+60)).map(\.action) == [.water,.stretch],"工作时段开始")
        expect(clock.tick(now:at(16*3600+31*60)).map(\.action) == [.water,.weekly,.stretch],"周五 16:30 周报")
        expect(clock.tick(now:at(18*3600+60)).map(\.action) == [.report,.stretch],"工作日 18:00 日报")
        let wake = at(14*86400+12*3600)
        expect(clock.tick(now:wake).count == 5 && clock.tick(now:wake).isEmpty,"长期休眠恢复每条规则只补一次")
        var queue = MessageQueue()
        let first = rules[0].message(at:start)
        expect(first.effectiveSnoozeMinutes == 10 && rules[2].message(at:start).effectiveSnoozeMinutes == 10,
               "五十分钟间隔与普通定时提醒默认推迟十分钟")
        var water = rules[0]
        water.schedule = .interval(minutes:1)
        let short = water.message(at:start)
        expect(short.effectiveSnoozeMinutes == 1,"每分钟喝水时只推迟一分钟")
        queue.enqueue(short,now:start)
        queue.snooze(short.id,now:start)
        queue.tick(now:at(59))
        expect(queue.active == nil,"一分钟推迟不会提前唤醒")
        queue.tick(now:at(60))
        expect(queue.active == short,"推迟满一分钟恢复喝水提醒")
        queue.acknowledge(short.id,now:at(60))
        water.sticky = true
        water.schedule = .interval(minutes:3)
        expect(water.message(at:start).effectiveSnoozeMinutes == 3,"间隔规则优先使用周期而非强提醒重试时间")
        var legacy = first
        legacy.snoozeMinutes = nil
        let restored = try JSONDecoder().decode(CompanionMessage.self,from:JSONEncoder().encode(legacy))
        expect(restored.snoozeMinutes == nil && restored.effectiveSnoozeMinutes == 10,"旧消息缺少推迟字段时兼容十分钟")
        expect(pill[0].effectiveSnoozeMinutes == 5,"每天吃药的推迟时间跟随五分钟重试")
        queue.enqueue(first,now:start)
        queue.enqueue(pill[0],now:start)
        var urgent = rules[2].message(at:start)
        urgent.urgent = true
        queue.enqueue(urgent,now:start)
        expect(queue.active == urgent && queue.pending == [pill[0],first],"紧急、强提醒和普通消息有序插队")
        queue.dismiss(urgent.id,now:start)
        let shown = queue.revision
        queue.tick(now:at(299))
        expect(queue.revision == shown,"强提醒常驻")
        queue.tick(now:at(300))
        expect(queue.revision == shown+1 && queue.pending.count == 1,"五分钟重播，不重复排队")
        queue.snooze(pill[0].id,now:at(300))
        expect(queue.active == first,"推迟后恢复原卡")
        queue.tick(now:at(599))
        expect(queue.active == nil,"普通卡自动超时，强提醒推迟未满五分钟")
        queue.tick(now:at(600))
        expect(queue.active == pill[0],"吃药提醒推迟满五分钟后恢复")
        queue.acknowledge(pill[0].id,now:at(610))
        queue.tick(now:at(1800))
        expect(queue.active == nil,"确认后停止重试")
        var presence = AgentPresence(state:.working,ttl:5)
        presence.advance(5)
        expect(presence.state == .idle,"协同状态到期")
        var timed = Delivery()
        timed.runner.play(try ActionScript(steps:[.move(side:"right")]))
        timed.prepare(30)
        expect(!timed.active,"未能抵达时仍按 30 秒中断剧本")
        let steps: [ScriptStep] = [.move(side:"pointer"),.pose(kind:"peek",duration:1),
                                   .prop(kind:"cup",duration:1),.say(text:"喝水",duration:1),.wait(seconds:26)]
        let script = try ActionScript(steps:steps)
        let decoded = try JSONDecoder().decode(ActionScript.self,from:JSONEncoder().encode(script))
        expect(decoded == script,"五种剧本动作与 30 秒上限")
        for bad in [[],Array(repeating:ScriptStep.wait(seconds:1),count:17),steps+[.wait(seconds:1)],
                    [.wait(seconds:-1)],[.move(side:"shell")],[.pose(kind:"fly",duration:1)],[.prop(kind:"exec",duration:2)]] {
            expect((try? ActionScript(steps:bad)) == nil,"拒绝无效剧本")
        }
        let illegal = Data(#"{"steps":[{"op":"exec"}]}"#.utf8)
        expect((try? JSONDecoder().decode(ActionScript.self,from:illegal)) == nil,"拒绝未知指令")
        var runner = ActionScriptRunner()
        runner.play(script)
        runner.advance(3.2)
        expect(runner.current == steps[3],"丢帧时正确推进剧本")
        runner.cancel()
        expect(runner.current == nil,"中断不残留动作")
        for scheme in ["http","https","orca","vscode","cursor","raycast","file","javascript","data","mikan"] {
            let url = URL(string:scheme + ":/" + "/session")!
            expect(CompanionMessage.allowedCallback(url) == !["file","javascript","data","mikan"].contains(scheme),
                   "回调协议 \(scheme)")
        }
    }
}
