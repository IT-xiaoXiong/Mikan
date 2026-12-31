import Foundation
import simd

extension Checks {
    static func testBubbleClearance() {
        let card = V2(332,170)
        let frame = V4(-1428,40,-12,948)
        func place(_ center: V2, _ size: Float, _ top: Bool, _ area: V4, panel: Bool = false) -> BubbleClearance {
            let result = BubbleClearance(catCenter:center,effectiveSize:size,hasHat:true,hasBottomPanel:panel,onTop:top,
                                         pinned:false,cardSize:card,visibleFrame:area,topLimitY:area.w)
            let lo = result.cardOrigin, hi = lo+card, cat = result.catBounds
            precondition(lo.x >= area.x && hi.x <= area.z && lo.y >= area.y && hi.y <= area.w)
            precondition(hi.x <= cat.x || lo.x >= cat.z || hi.y <= cat.y || lo.y >= cat.w)
            if top { precondition(hi.y <= min(area.w,cat.y-result.bottomGap)+0.001) }
            return result
        }
        var activity = ActivityPose()
        activity.keyboard.reveal = 0.05
        activity.workPanel.reveal = 0.05
        expect(!activity.hasBottomPanel,"面板显露不超过 5% 时按猫爪停靠")
        activity.keyboard.reveal = 0.051
        expect(activity.hasBottomPanel,"小键盘展开即预留底部净空")
        activity.keyboard.reveal = 0
        activity.workPanel.reveal = 0.051
        expect(activity.hasBottomPanel,"光屏展开即预留底部净空")
        for size: Float in [56,86,184] {
            for hat in [false,true] {
                let center = V2(-720,480)
                let above = BubbleClearance(catCenter:center,effectiveSize:size,hasHat:hat,hasBottomPanel:false,
                                            onTop:false,pinned:false,cardSize:card,visibleFrame:frame,topLimitY:frame.w)
                expect(above.tail == .bottom && above.cardOrigin.y == center.y+(hat ? 0.92 : 0.80)*size+8,
                       "桌面 \(size) 头饰 \(hat) 上方保留净空")
            }
            for top in [false,true] {
                let center = V2(-720,910)
                let plain = place(center,size,top,frame)
                let expanded = place(center,size,top,frame,panel:true)
                expect(abs(plain.cardOrigin.y+card.y-(center.y-0.48*size-6)) < 0.001 &&
                       abs(expanded.cardOrigin.y+card.y-(center.y-0.72*size-8)) < 0.001,
                       "气泡 \(size) 顶部 \(top) 按爪底和面板下沿切换")
            }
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
        let modes: [(TopSizeMode,Float)] = [(.fitNotch,0),(.cozy,0),(.keepSize,0),
                                                 (.custom,32),(.custom,64),(.custom,120),(.custom,184)]
        for (mode,points) in modes {
            var o = Options(size:184)
            o.top.scope = .topOnly
            o.top.sizeMode = mode
            if mode == .custom { o.top.customSize = points; o.size = 86 }
            func checkShelf(_ z: PerchZones, panel: Bool) {
                var motion = Motion()
                if panel { motion.setPresence(AgentPresence(state:.working)) }
                else { motion.announce(.report) }
                for i in 0..<130 {
                    motion.step(1/60,mouse:V2(560,100),bounds:V4(0,0,1512,982),options:o,perch:z)
                    if mode == .custom && i%3 == 1 && (!z.taskbar || z.topTaskbar) {
                        let unit = (points/3.55*canvasSpan).rounded()/canvasSpan
                        let data = Rig(motion.pose,options:o).pack(o,pixels:128)
                        for j in stride(from:Rig.headerCount+3,to:data.count,by:4) where data[j] != .zero {
                            precondition(motion.center.y+(data[j].w-0.55+0.125)*unit <= z.barMaxY)
                        }
                    }
                }
                let unit = (motion.effectiveSize/3.55*canvasSpan).rounded()/canvasSpan
                let center = motion.center
                let activity = motion.pose.activity
                precondition(motion.onTop)
                if mode == .custom { precondition(motion.effectiveSize == points) }
                precondition(panel ? activity.workPanel.reveal > 0.99 && activity.keyboard.reveal == 0 :
                                     activity.keyboard.reveal > 0.99 && activity.workPanel.reveal == 0)
                if !z.taskbar {
                    let result = place(center,motion.effectiveSize,true,V4(12,12,1500,z.barMinY-12),panel:activity.hasBottomPanel)
                    precondition(result.tail == .top)
                    if panel { precondition(center.y+WorkPanel.bottom*unit >= result.catBounds.y) }
                    if mode == .custom {
                        let plain = place(center,points,true,V4(12,12,1500,z.barMinY-12))
                        precondition(abs(plain.cardOrigin.y+card.y-min(z.barMinY-12,center.y-0.48*points-6)) < 0.001)
                        precondition(abs(result.cardOrigin.y+card.y-min(z.barMinY-12,center.y-0.72*points-8)) < 0.001)
                    }
                }
                if mode == .fitNotch || (z.taskbar && !z.topTaskbar) {
                    let keyboardBottom = KeyLayout.grid.z-2.5*KeyLayout.grid.y-0.093-0.051-0.064
                    let bottom = panel ? WorkPanel.bottom : keyboardBottom-0.10
                    precondition(center.y+bottom*unit >= z.barMinY)
                }
                if mode == .fitNotch {
                    let data = Rig(motion.pose,options:o).pack(o,pixels:112)
                    for i in stride(from:Rig.headerCount+3,to:data.count,by:4) where data[i] != .zero {
                        precondition(center.y+(data[i].w-0.55+0.125)*unit <= z.barMaxY)
                    }
                } else if !panel && !z.taskbar {
                    let limit: Float = motion.effectiveSize < 66 ? 1.31 : mode == .custom ? 1.88 : 1.61
                    precondition(z.barMaxY-center.y <= limit*unit)
                    if mode == .cozy { precondition(center.y > z.barMinY-2) }
                }
            }
            for h: Float in [24,32,38] {
                let z = PerchZones(barMinY:982-h,barMaxY:982,barHeight:h,notch:nil,
                                   leftZone:V4(0,982-h,760,982),trayZone:V4(760,982-h,1512,982))
                checkShelf(z,panel:false)
                checkShelf(z,panel:true)
            }
            checkShelf(PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!,panel:true)
            if mode == .custom {
                for panel in [true,false] {
                    checkShelf(PerchZones.taskbar(width:1512,height:982,edge:2,thickness:48)!,panel:panel)
                }
            }
            expect(true,"顶部 \(mode) \(points) pt 五排键盘、工作面板与耳尖适配贴合档，尖角避开猫咪，面板不落入任务栏")
        }
    }

    private static func testStoredReminders() throws {
        var regular = ReminderRule.presets[0], legacy = ReminderRule.presets[1]
        regular.enabled = true
        legacy.enabled = true
        legacy.action = .custom
        legacy.script = try ActionScript(steps:[.say(text:"PAUSE",duration:1.25),.say(text:"喵",duration:1)])
        let now = Date(timeIntervalSince1970:1000)
        let card = legacy.message(at:now)
        let history = MessageHistoryEntry(message:card,status:.snoozed)
        let snapshot = QueueSnapshot(deferred:[.init(date:now,message:card)],sticky:[card])
        func archive<T: Encodable>(_ value: T, pause: String = "　 ") throws -> Data {
            let json = String(decoding:try JSONEncoder().encode(value),as:UTF8.self)
            return Data(json.replacingOccurrences(of:"PAUSE",with:pause).utf8)
        }
        let data = try archive([regular,legacy])
        let restored = ReminderStorage.rules(from:data)
        let silent = try ActionScript(steps:[.wait(seconds:1.25),.say(text:"喵",duration:1)])
        var expected = legacy
        expected.script = silent
        expect(restored == [regular,expected] && (try? JSONDecoder().decode([ReminderRule].self,from:data)) == nil,
               "只在恢复本机提醒时迁移 2.6 空白台词，时长、后续步骤和其他启用规则保持不变")
        let saved = try JSONDecoder().decode([ReminderRule].self,from:JSONEncoder().encode(restored))
        expect(saved == restored,"迁移后的日程能直接通过严格校验")
        for invalid in ["",String(repeating:" ",count:241)] {
            let broken = try archive([regular,legacy],pause:invalid)
            expect(ReminderStorage.rules(from:broken) == [regular],"无效台词只隔离单条记录")
        }
        expect(ReminderStorage.rules(from:nil) == ReminderRule.presets && ReminderStorage.rules(from:Data("[]".utf8)).isEmpty,
               "没有存档与主动清空日程分别处理")
        let records = ReminderStorage.history(from:try archive([history]))
        let queue = ReminderStorage.snapshot(from:try archive(snapshot))
        expect(records.first?.status == .snoozed && records.first?.message.script == silent &&
               queue.deferred.first?.message.script == silent && queue.sticky.first?.script == silent,
               "历史、推迟队列和待确认提醒沿用同一迁移规则")
    }

    static func testReminderUpgrade() throws {
        try testStoredReminders()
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

    private static func testCodePanel() {
        var taps = WorkPanel.Taps(seed:42), sparse = taps, other = WorkPanel.Taps(seed:73)
        var last = -1, count = 0, rows = Set<Int>(), columns = Set<Int>()
        var previous = taps.frame(at:0)
        var landing = V2.zero
        var lastContact = 0, shortest = Int.max, longest = 0
        var different = false
        for i in 1...1800 {
            let t = Float(i)/60
            let panel = taps.frame(at:t)
            if i.isMultiple(of:37) {
                let sample = sparse.frame(at:t)
                precondition(sample.phase == panel.phase && sample.focus == panel.focus)
                if other.frame(at:t).focus != panel.focus { different = true }
            }
            for paw in 0...1 {
                precondition(simd_distance(previous.paw(paw),panel.paw(paw)) < 0.13)
            }
            previous = panel
            let beat = Int(panel.phase), stroke = panel.phase - Float(beat)
            guard (0.46...0.55).contains(stroke) else { continue }
            let hit = panel.focus
            if beat != last {
                precondition(beat == (last+1)%16)
                if count > 0 {
                    shortest = min(shortest,i-lastContact)
                    longest = max(longest,i-lastContact)
                }
                lastContact = i
                landing = hit
                last = beat
                count += 1
            }
            let paw = beat%2
            let y = hit.y+1.09-0.048*hit.x*hit.x
            precondition(hit == landing && hit.x*(paw == 0 ? 1 : -1) > 0)
            precondition(abs(hit.x) < 1.21 && abs(y) < 0.25)
            precondition(simd_distance(panel.paw(paw),hit) < 0.18 && panel.paw(1-paw).y > -0.55)
            rows.insert(Int((y/0.245).rounded()))
            columns.insert(Int((hit.x*2).rounded()))
        }
        expect(different && rows.count == 3 && columns.count == 5,
               "编程光屏点按覆盖上中下和左右中部，落点随种子变化且与帧率无关")
        expect((52...61).contains(count) && shortest <= 31 && longest >= 35,
               "双爪交替连点并短暂停顿，触屏期间不滑动，30 秒共点按 \(count) 次")
    }

    private static func testWorkmates() throws {
        var o = Options(coatIndex:Coat.ginkgo.rawValue)
        let legacy = try JSONEncoder().encode(o)
        let restored = try JSONDecoder().decode(Options.self,from:legacy)
        expect(restored.workmateMode == .clean && restored.coat == .ginkgo,"旧偏好默认纯净，保留已选猫咪")
        for mode in WorkmateMode.allCases {
            o.workmateMode = mode
            let saved = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(o))
            expect(saved.workmateMode == mode,"搭档偏好保存 \(mode)")
        }
        let now = Date(timeIntervalSince1970:1000)
        let clients = ["codex_cli_rs","Claude Code","Antigravity-IDE","DeepSeek"]
        for (index,name) in clients.enumerated() {
            expect(Workmate(source:name)?.rawValue == index,"客户端提示匹配 \(name)")
        }
        var pool = AgentPresencePool()
        pool.update(.init(state:.working,source:"Unknown"),now:now)
        let guest = pool.resolved.workmate
        expect(guest != nil,"未知来源只抽取一位搭档")
        pool.update(.init(state:.waitingApproval,source:"Codex"),now:now)
        expect(pool.resolved.workmate == .codex,"审批可以抢占工作")
        pool.update(.init(state:.idle,source:"Codex"),now:now)
        for state in [AgentState.working,.waitingApproval,.error,.working,.done] {
            pool.update(.init(state:state,source:"Unknown"),now:now)
            expect(pool.resolved.workmate == guest,"同一来源被打断、续期和切换状态不换人")
        }
        pool.prune(now:now.addingTimeInterval(61))
        expect(pool.resolved.workmate == nil,"过期后不再保留搭档")

        func sample(_ state: AgentState, _ t: Float, _ mode: WorkmateMode = .partner) -> Pose {
            var d = Delivery(), p = Pose()
            var cue: Cue?
            d.state = state
            d.workmateMode = mode
            d.workmate = .codex
            d.perform(t,center:.zero,unit:1,pose:&p,cue:&cue)
            p = Pose()
            d.perform(0,center:.zero,unit:1,pose:&p,cue:&cue)
            return p
        }
        for state in AgentState.allCases {
            expect(sample(state,1,.clean).activity.workmates == nil,"纯净模式不出现人物 \(state)")
            let party = sample(state,1,.lively).activity.workmates
            expect((party != nil) == (state == .working),"热闹模式只在工作时同屏 \(state)")
        }
        expect(sample(.working,1).activity.workmates?.packed == V4(-2,1,1,smooth(0.75,1.14,1)),
               "从光屏探头")
        expect(sample(.working,3).activity.workmates == nil && sample(.working,31).activity.workmates == nil &&
               sample(.working,33).activity.workmates != nil,"长任务偶尔探头")
        let tug = sample(.waitingApproval,0.87)
        expect(tug.touchedEar == V2(-1,1) && tug.activity.puff == 0 && tug.sit == 1,"先坐下，再轻轻扯耳朵")
        let lost = sample(.error,1.2)
        expect(lost.activity.workmates?.packed == V4(-2,4,1,1) && lost.fall == 0 && lost.look < 0,"歪头看向搭档")
        let five = sample(.done,1.8)
        expect(five.activity.workmates?.packed == V4(-2,3,1,1) && five.hop > 0.98 &&
               sample(.done,3.3).activity.workmates == nil,"只在第二跳击掌")
    }

    private static func testRecallPresence() {
        let now = Date(timeIntervalSince1970:1000)
        var director = MessageDirector(rules:[],now:now)
        var cat = Motion(), other = Motion()
        let busy = AgentPresence(state:.working,source:"QA",ttl:60)
        director.update(busy,message:nil,now:now)
        let first = director.step(now:now,placement:.followCat)
        director.apply(first,to:&cat)
        director.apply(first,to:&other)
        cat.recall()
        other.cancelDelivery()
        let next = director.step(now:now.addingTimeInterval(1.0/60),placement:.followCat)
        director.apply(next,to:&cat)
        director.apply(next,to:&other)
        expect(!cat.delivery.active && cat.agentPresence.state == .idle && other.delivery.state == .working &&
               director.pool.resolved.state == .working,"叫回仅阻止本实例恢复旧光屏，普通取消和其他实例不受影响")
        director.resume()
        director.advance(&cat,now:now.addingTimeInterval(1),placement:.followCat)
        expect(!cat.delivery.active,"暂停恢复也不会撤销用户叫回")
        director.update(busy,message:nil,now:now.addingTimeInterval(2))
        director.advance(&cat,now:now.addingTimeInterval(2),placement:.followCat)
        expect(cat.delivery.state == .working && cat.agentPresence.ttl == 60,"同一来源重新上报后可再次工作")
        cat.recall()
        let approval = CompanionMessage(id:"status-B",source:"B",title:"确认",body:"",sticky:true,createdAt:now)
        director.update(.init(state:.waitingApproval,source:"B"),message:approval,now:now.addingTimeInterval(3))
        director.advance(&cat,now:now.addingTimeInterval(3),placement:.followCat)
        expect(cat.delivery.state == .waitingApproval && director.queue.active == approval,"叫回不会屏蔽新的审批")
    }

    static func testDelivery() throws {
        testRecallPresence()
        testCodePanel()
        try testWorkmates()
        let bounds = V4(0,0,1512,982), mouse = V2(720,420)
        let bar = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                             leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        try testScriptTail(bounds:bounds,bar:bar)
        // 低帧率会拆成多个模拟步，剧本应锁定真实指针落点。
        for shelf in [bar,PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!] {
            for fps: Float in [30,60,120] {
                var options = Options()
                options.top.scope = .topOnly
                var cat = Motion(companionSeed:23)
                let target = V2(393.12,420)
                cat.step(1/fps,mouse:V2(877,420),bounds:bounds,options:options,perch:shelf)
                cat.announce(script:try ActionScript(steps:[.move(side:"pointer"),.wait(seconds:8)]))
                for _ in 0..<Int(fps*2) {
                    cat.step(1/fps,mouse:target,bounds:bounds,options:options,perch:shelf)
                }
                expect(cat.delivery.destination == target && abs(cat.center.x-target.x) < 1,
                       "剧本移动使用真实指针落点，任务栏 \(shelf.taskbar) @\(fps)")
            }
        }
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
            for reminder in [ReminderAction.report,.weekly,.typing] {
                m.announce(reminder)
                frames(60)
                expect(m.pose.activity.keyboard.reveal > 0.9 && m.pose.activity.workPanel.reveal == 0,
                       "\(reminder) 仍使用小键盘")
            }
            for state in AgentState.allCases {
                m.cancelDelivery()
                m.setPresence(AgentPresence(state:state,ttl:3))
                var seen = false
                for _ in 0..<160 {
                    frames(1)
                    switch state {
                    case .idle: seen = !m.delivery.active
                    case .thinking: seen = seen || m.pose.tilt > 0.4
                    case .working:
                        precondition(m.pose.activity.keyboard.reveal == 0)
                        seen = seen || m.pose.activity.workPanel.reveal > 0.9
                    case .waitingApproval: seen = seen || m.pose.activity.puff > 0.5
                    case .error: seen = seen || m.pose.fall > 0.5
                    case .done: seen = seen || (m.worldActor?.kind == .heart && m.pose.hop > 0.3)
                    }
                }
                frames(22)
                expect(seen && !m.delivery.active && m.agentPresence.state == .idle &&
                       m.pose.activity.workPanel.reveal == 0,"双场景状态及到期 \(state)")
            }
            let start = Date(timeIntervalSince1970:100)
            var visit = MessageDirector(rules:[],now:start)
            o.workmateMode = .partner
            let busy = AgentPresence(state:.working,source:"Claude",ttl:45)
            visit.update(busy,message:nil,now:start)
            visit.advance(&m,now:start,placement:.followCat)
            frames(90)
            let elapsed = m.delivery.age
            expect(m.pose.activity.workmates?.packed.x == -3 && m.onTop == top,"桌面和顶部使用同一位搭档")
            visit.update(busy,message:nil,now:start.addingTimeInterval(1.5))
            visit.advance(&m,now:start.addingTimeInterval(1.5),placement:.followCat)
            expect(m.delivery.age == elapsed && elapsed > 0.5,"重复 working 不重播探头")
            o.workmateMode = .lively
            frames(1)
            expect(m.pose.activity.workmates?.packed.x == -1,"工作中切换四人同屏")
            o.workmateMode = .clean
            frames(1)
            expect(m.pose.activity.workmates == nil && m.pose.activity.workPanel.reveal > 0.99,"关闭搭档保留工作光屏")
            o.workmateMode = .partner
            let request = URL(string:"mikan://status?source=Claude&state=waitingApproval")!
            guard case let .status(waiting,card?) = try AgentRequest.parse(url:request,now:start) else { fatalError() }
            visit.update(waiting,message:card,now:start.addingTimeInterval(2))
            visit.advance(&m,now:start.addingTimeInterval(2),placement:.followCat)
            var touched = false
            for _ in 0..<135 {
                frames(1)
                if m.pose.touchedEar.y > 0.5 {
                    touched = m.pose.activity.workmates?.packed.x == -3 && m.pose.touchedEar.x == 1
                }
            }
            expect(touched && m.delivery.action == .alert && visit.queue.active?.id == card.id,
                   "真实审批卡保留操作与状态搭档")
            m.cancelDelivery()
            o.workmateMode = .clean
            m.setPresence(AgentPresence(state:.working,ttl:30))
            frames(120)
            let first = m.pose.activity.workPanel
            let packed = Rig(m.pose,options:o).pack(o,pixels:112)
            expect(first.reveal > 0.99 && packed[67].x == first.reveal,"工作面板独立传给着色器")
            if !top {
                let layout = BubbleClearance(catCenter:m.center,effectiveSize:m.effectiveSize,hasHat:true,
                                             hasBottomPanel:m.pose.activity.hasBottomPanel,onTop:false,
                                             pinned:false,cardSize:V2(332,170),visibleFrame:bounds,topLimitY:bounds.w)
                let bottom = m.center.y + WorkPanel.bottom * o.unit
                expect(bottom >= max(bounds.y,layout.catBounds.y) && layout.cardOrigin.y >= layout.catBounds.w+8,
                       "桌面工作面板在屏内且不遮挡跟随气泡")
            }
            var gaze: Float = 0, left: Float = 0, right: Float = 0
            for _ in 0..<300 {
                frames(1)
                let panel = m.pose.activity.workPanel
                precondition(m.pose.activity.keyboard.reveal == 0 && panel.reveal > 0.99)
                gaze = max(gaze,simd_distance(first.focus,panel.focus))
                left = max(left,simd_distance(first.paw(0),panel.paw(0)))
                right = max(right,simd_distance(first.paw(1),panel.paw(1)))
            }
            expect(min(gaze,left,right) > 0.05,"工作面板的焦点和双爪持续活动")
            m.announce(script:try ActionScript(steps:[.pose(kind:"keyboard",duration:2)]))
            frames(90)
            expect(m.pose.activity.keyboard.reveal > 0.99 && m.pose.activity.workPanel.reveal == 0,
                   "显式键盘剧本优先于工作面板")
            frames(150)
            expect(m.pose.activity.workPanel.reveal > 0.99 && m.pose.activity.keyboard.reveal == 0,
                   "剧本结束恢复尚未过期的工作面板")
            let now = Date(timeIntervalSince1970:1000)
            var director = MessageDirector(rules:[],now:now)
            director.update(.init(state:.done,source:"Codex"),message:nil,now:now)
            var jumps = 0, airborne = false
            for i in 0..<600 {
                if i == 140 || i == 550 { director.resume() }
                director.advance(&m,now:now.addingTimeInterval(Double(i)/60),placement:.followCat)
                frames(1)
                if i == 59 {
                    expect(m.pose.activity.workPanel.reveal == 0 && m.worldActor?.kind == .heart,"工作完成收起面板")
                }
                let up = m.worldActor?.kind == .heart && m.pose.hop > 0.1
                if up && !airborne { jumps += 1 }
                airborne = up
            }
            expect((3...5).contains(jumps) && !m.delivery.active && m.worldActor?.kind != .heart &&
                   m.agentPresence.state == .done && m.agentPresence.ttl > 49,
                   "完成只庆祝一轮，恢复自主活动时仍保留来源状态")
            let later = now.addingTimeInterval(10)
            director.update(.init(state:.waitingApproval,source:"Other",ttl:1),message:nil,now:later)
            director.advance(&m,now:later,placement:.followCat)
            expect(m.delivery.state == .waitingApproval,"其他来源的审批仍然优先")
            director.advance(&m,now:later.addingTimeInterval(2),placement:.followCat)
            frames(2)
            expect(m.agentPresence.state == .done && !m.delivery.active,"审批结束不重播旧庆祝")
            m.announce(.celebrate)
            frames(120)
            expect(m.worldActor?.kind == .heart,"普通庆祝仍然可用")
            frames(200)
            expect(!m.delivery.active,"普通庆祝按原时长结束且不重播旧状态")
            m.setPresence(AgentPresence(state:.done,source:"Codex"))
            frames(60)
            precondition(m.worldActor?.kind == .heart)
            m.announce(.water)
            frames(335)
            expect(!m.delivery.active && m.worldActor?.kind != .heart,"中途插入喝水提醒后不从第一跳重播")
            m.cancelDelivery()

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

    private static func testScriptTail(bounds: V4, bar: PerchZones) throws {
        let target = V2(393.12,420)
        let taskbar = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        for shelf: PerchZones? in [nil,bar,taskbar] {
            var options = Options()
            options.top.scope = shelf == nil ? .desktopOnly : .topOnly
            for fps: Float in [30,60,120] {
                let dt = 1/fps
                // 包含曾经在收势时反向跳变的三个时长，以及不足一圈、默认和跨周期的情况。
                for (duration,turns): (Float,Float) in [(0.1,0),(0.8,0),(1.5,1),(2.4,1),(2.5,1),(3.8,2),(5.3,3),(6.7,4)] {
                    var cat = Motion(companionSeed:23)
                    cat.step(dt,mouse:target,bounds:bounds,options:options,perch:shelf)
                    // 先坐稳，单独测追尾及其收势，排除入场时面向落点的转身。
                    cat.announce(script:try ActionScript(steps:[.pose(kind:"sit",duration:1),
                        .pose(kind:"tail",duration:duration),.wait(seconds:1)]))
                    var last: Float?, angle: Float = 0, peak: Float = 0
                    var settled = false
                    for _ in 0..<Int((duration+5)*fps) {
                        cat.step(dt,mouse:target,bounds:bounds,options:options,perch:shelf)
                        guard cat.delivery.age >= 1 else { continue }
                        if let last {
                            let delta = wrap(cat.pose.yaw-last)
                            angle += delta
                            peak = max(peak,abs(delta)*fps)
                        }
                        last = cat.pose.yaw
                        if case .wait = cat.delivery.runner.current, cat.delivery.runner.elapsed > 0.3 {
                            settled = true
                            break
                        }
                    }
                    expect(settled && cat.onTop == (shelf != nil) && peak < 11 && abs(angle+turns*tau) < 0.2,
                           "追尾收势完整、无跳转 \(duration)s @\(fps) 栏 \(shelf?.taskbar.description ?? "桌面") 转角 \(angle) 峰值 \(peak)")
                }
            }
        }
    }

    private static func testScriptCatalog() throws {
        let old = try CustomActionPreset.importDraft("MIKANACT1-q1YqLkktKFayiq5WKs5MSVWyUirKTM8oUdJRyi8AcnLzy1KVanWqlbIz81KA_OTSAqBUSmlRYklmfp6SlRFUXUERkEJSV5BYgqLOEKYuvxhiXklqRQmQ_2TvgqfT5j7Z0fC0f_H7PT3POiY-3bDx6cQ9T2fOAQku3vC4oQnFIGOoQcWJlUq1sTpKeYm5IEcDDXm2YcvzuYuf7G9WqgUAt0_93Q")
        expect(old.name == "喝水督促" && old.script == CustomActionPreset.templates(english:false)[1].script,
               "d82cf6a 生成的 MIKANACT1 仍可还原旧剧本")
        let poses = ["peek","sit","hop","pat","roll","stretch","puff","wash","keyboard","sleep",
                     "console","dazed","loaf","nuzzle","caress","knead","belly","beg","pray","shake",
                     "scratch","tail","blep","sneeze","hiss","sploot","yawn","startle"]
        let props: [WorldActorKind] = [.cup,.pill,.heart,.bowl,.water,.fish,.yarn,.box,.butterfly,.bird]
        expect(ScriptStep.poses == poses && ScriptStep.props == props.map { String(describing:$0) } &&
               ScriptPropSpec.catalog.map(\.kind) == props,"28 种姿态与 10 件道具的键、顺序及图集映射")
        for english in [false,true] {
            let prompt = CustomActionPreset.aiActionPromptTemplate(english:english)
            expect(prompt.contains(poses.joined(separator:", ")) && prompt.contains(ScriptStep.props.joined(separator:", ")),
                   "双语 AI 编排提示词覆盖注册表")
        }
        for step in poses.map({ ScriptStep.pose(kind:$0,duration:6) }) + ScriptStep.props.map({ .prop(kind:$0,duration:6) }) {
            let script = try ActionScript(steps:[step])
            let preset = try CustomActionPreset(name:"试演",script:script)
            let copy = try CustomActionPreset.importDraft(preset.shareCode())
            var delivery = Delivery(), cue: Cue?
            delivery.workmateMode = .partner
            delivery.runner.play(copy.script)
            let fit = delivery.topFit
            precondition(copy.script == script && fit.floor > 0 && fit.height > fit.floor && fit.headroom > 0)
            for i in 0..<120 {
                var pose = Pose()
                delivery.prepare(0.05)
                delivery.perform(0.05,center:V2(200,300),unit:30,pose:&pose,cue:&cue)
                if i == 0 || i == 2 || i == 16 || i == 56 || i == 112 {
                    let packed = Rig(pose,options:Options()).pack(Options(),pixels:128)
                    precondition(packed.count == 372 && packed.allSatisfy {
                        $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite
                    })
                }
                switch step {
                case let .pose(key,_):
                    precondition(delivery.actor == nil)
                    if i == 16 {
                        if key == "console" { precondition(pose.activity.workPanel.reveal > 0.9) }
                        if key == "dazed" { precondition(pose.dazed > 0.9) }
                        if key == "startle" { precondition(pose.activity.performance.repose.tuck > 0.9) }
                    }
                case let .prop(key,_):
                    guard let actor = delivery.actor else { fatalError("道具未出现") }
                    precondition(actor.kind == ScriptPropSpec.byKey[key]?.kind && actor.position.x.isFinite &&
                                 actor.position.y.isFinite && actor.scale > 0 && (0...1).contains(actor.reveal))
                    if i == 2 { precondition(actor.reveal > 0 && actor.reveal < 1) }
                    if i == 16 { precondition(actor.reveal == 1) }
                default: fatalError("测试仅枚举姿态和道具")
                }
            }
            expect(true,"短剧分享往返与逐帧演出 \(step)")
        }
        for step in [ScriptStep.pose(kind:"listen",duration:1),.pose(kind:"bird",duration:1),.prop(kind:"console",duration:1)] {
            expect((try? ActionScript(steps:[step])) == nil,"内部姿势和跨类别键不能进入短剧")
        }
    }

    private static func testScriptFlow() throws {
        let defaults = ScriptPoseSpec.byKey
        let exact = Array(repeating:ScriptPoseSpec.keyboard.step,count:9) + [ScriptPoseSpec.hop.step]
        let thirty = try ActionScript(steps:exact)
        let shared = try CustomActionPreset(name:"30 秒",script:thirty).shareCode()
        let imported = try CustomActionPreset.importDraft(shared)
        expect(ActionScript.totalDuration(exact) == 30 && imported.script == thirty,
               "九段 3.2 秒跟打加 1.2 秒跳跃恰好 30 秒，可保存和分享")
        let fine = try ActionScript(steps:[.wait(seconds:29.99),.wait(seconds:0.01)])
        expect(ActionScript.totalDuration(fine.steps) == 30 &&
               (try? ActionScript(steps:exact + [.wait(seconds:0.000001)])) == nil &&
               (try? ActionScript(steps:[.wait(seconds:Float(30).nextUp)])) == nil &&
               (try? ActionScript(steps:[.wait(seconds:29.99),.wait(seconds:0.0101)])) == nil,
               "精细时长不舍入到十分之一秒，真实超限仍拒绝")
        expect(defaults["stretch"]?.defaultDuration == 2.2 && defaults["belly"]?.defaultDuration == 3.2 &&
               defaults["blep"]?.defaultDuration == 2.7 && ScriptPoseSpec.catalog.allSatisfy {
                   $0.step.duration > 0 && $0.step.duration*10 == ($0.step.duration*10).rounded()
               },"所有姿态按十分之一秒给出推荐时长")
        for rate: Float in [30,60,120] {
            let dt = 1/rate
            let steps: [ScriptStep] = [.pose(kind:"peek",duration:1),.say(text:"今天辛苦啦",duration:2),
                .prop(kind:"butterfly",duration:1.6),.prop(kind:"yarn",duration:1.6),
                .prop(kind:"heart",duration:1.5),.wait(seconds:1.8),.pose(kind:"stretch",duration:2.2),
                .pose(kind:"keyboard",duration:1.5),.pose(kind:"console",duration:1.5)]
            var delivery = Delivery()
            delivery.runner.play(try ActionScript(steps:steps))
            var previous = Pose(), transitions = 0, exits = 0
            var speak: Float = 0, tilt: Float = 0, blink: Float = 0, breath: Float = 0
            var track = false, swat = false, happy = false
            while let step = delivery.runner.current {
                let t = delivery.runner.elapsed, weight = delivery.runner.weight
                var p = Pose(), cue: Cue?
                delivery.prepare(dt)
                delivery.perform(dt,center:.zero,unit:1,pose:&p,cue:&cue)
                if delivery.age > 0.3 && t < dt {
                    let jump = max(abs(p.sit-previous.sit),abs(p.tilt-previous.tilt),abs(p.happy-previous.happy),
                                   abs(p.look-previous.look),abs(p.squash-previous.squash),abs(wrap(p.yaw-previous.yaw)))
                    precondition(jump < 0.16)
                    transitions += 1
                }
                if step.duration-t <= dt {
                    precondition(weight < 0.07 && p.activity.keyboard.reveal < 0.07 && p.activity.workPanel.reveal < 0.07)
                    exits += 1
                }
                switch step {
                case .say:
                    speak = max(speak,p.mouthOpen)
                    tilt = max(tilt,abs(p.tilt))
                case .wait:
                    blink = max(blink,p.slowBlink)
                    breath = max(breath,abs(p.squash-1))
                case let .prop(key,_):
                    precondition(delivery.actor?.reveal == weight)
                    if key == "butterfly" { track = track || (p.look > 0.4 && p.interest > 0.65 && p.tilt > 0.2) }
                    if key == "yarn" { swat = swat || (p.left > 0.5 && p.happy > 0.4 && cue == .pat) }
                    if key == "heart" { happy = happy || (p.happy > 0.9 && p.slowBlink > 0.4 && p.hop > 0.06) }
                default: break
                }
                previous = p
            }
            expect(transitions == steps.count-1 && exits == steps.count && delivery.runner.weight == 0,
                   "短剧收势、面板淡出与跨步连续 @\(rate)")
            expect(speak > 0.5 && tilt > 0.2 && blink > 0.9 && breath > 0.01 && track && swat && happy,
                   "说话、呼吸、眨眼、追蝶、拍球和爱心回应 @\(rate)")
            let scored: [ScriptStep] = ["hop","pat","stretch","knead","hiss","shake","sneeze"].map { defaults[$0]!.step }
            delivery = Delivery()
            delivery.runner.play(try ActionScript(steps:scored))
            var cues: [Cue] = []
            while delivery.scripted {
                var p = Pose(), cue: Cue?
                delivery.prepare(dt)
                delivery.perform(dt,center:.zero,unit:1,pose:&p,cue:&cue)
                if let cue { cues.append(cue) }
            }
            expect(cues == [.hop,.pat,.pat,.wake,.purr,.hiss,.rustle,.sneeze],
                   "起跳、落爪、伸展和共享曲线只在触点发声 @\(rate) \(cues)")
        }
    }

    private static func testCustomActions() throws {
        try testScriptFlow()
        try testScriptCatalog()
        for english in [false,true] {
            let templates = CustomActionPreset.templates(english:english)
            let prompt = CustomActionPreset.aiActionPromptTemplate(english:english)
            let example = try CustomActionPreset.importDraft(String(prompt.split(separator:"\n").last!))
            expect(templates.count == 3 && example.script.steps.count == 5,"双语提示词与五种积木可导入")
            for item in templates+[example] {
                let code = try item.shareCode()
                let back = try CustomActionPreset.importDraft(code)
                let stored = try JSONDecoder().decode(CustomActionPreset.self,from:JSONEncoder().encode(item))
                expect(stored == item && back.id != item.id && back.name == item.name && back.script == item.script &&
                       code.hasPrefix("MIKANACT1-") && !code.contains("=") &&
                       (try? RecipeShareCode.importDraft(from:code)) == nil,"短剧库与独立分享码往返 \(item.name)")
                let bad = String(code.dropLast(5))+"abcde"
                expect((try? CustomActionPreset.importDraft(bad)) == nil,"拒绝损坏的短剧分享码")
            }
        }
        let reply = #"{"name":"招呼","steps":[{"op":"say","text":"喵 } { \"你好\"","duration":2}]}"#
        let wrapped = try CustomActionPreset.importDraft("这是草稿：\n```json\n\(reply)\n```\n欢迎试演。")
        let fromCode = try CustomActionPreset.importDraft("离线短码：\n```\n\(try wrapped.shareCode())\n```\n结束。")
        let prose = try CustomActionPreset.importDraft("Here it is: \(reply) Enjoy!")
        expect(wrapped.name == "招呼" && fromCode.script == wrapped.script && prose.script == wrapped.script &&
               wrapped.script.steps == [.say(text:"喵 } { \"你好\"",duration:2)],"导入带围栏、说明和字符串花括号的 JSON 及短剧码")
        let full = try ActionScript(steps:Array(repeating:.wait(seconds:1),count:15)+[.say(text:"你好",duration:15)])
        let limit = try CustomActionPreset(name:String(repeating:"喵",count:16),script:full)
        let back = try CustomActionPreset.importDraft(limit.shareCode())
        expect(back.script == full && (try? CustomActionPreset(name:" ",script:full)) == nil &&
               (try? CustomActionPreset(name:limit.name+"啊",script:full)) == nil,"短剧名称 1–16 字，16 步与 30 秒边界")
        let invalid = [
            #"{"name":" ","steps":[{"op":"wait","seconds":1}]}"#,
            #"{"name":"猫","steps":[]}"#,
            #"{"steps":[{"op":"say","text":" ","duration":2}]}"#,
            #"{"steps":[{"op":"say","text":"https://example.com","duration":2}]}"#,
            #"{"steps":[{"op":"pose","kind":"keyboard","duration":1,"keyCode":42}]}"#,
            #"{"steps":[{"op":"move","side":"outside"}]}"#,
            #"{"steps":[{"op":"wait","seconds":31}]}"#,
            #"{"steps":[{"op":"wait","seconds":1}],"callbackUrl":"https://example.com"}"#,
            #"{"steps":[{"op":"wait","seconds":1}],"cardKind":"approval"}"#,
            #"{"script":{"state":"waitingApproval","steps":[{"op":"wait","seconds":1}]}}"#,
            #"{"steps":[{"op":"keypress","key":"A"}]}"#,
            "MIKANACT2-abc","MIKANACT1-abc","MIKANACT1-","XMIKANACT1-abc",try RecipeShareCode.encode(CustomCatRecipe())
        ]
        expect(invalid.allSatisfy { (try? CustomActionPreset.importDraft($0)) == nil },
               "短剧拒绝回调、链接、审批、键盘事件、越界指令及猫咪分享码")
        let unsafe = invalid + ["[\(reply)]","{\"callbackUrl\":\"x\",\"script\":\(reply)}",
                                "https://example.com/\(try wrapped.shareCode())",
                                "\(reply)\n\(reply)",#"{"name":"https://example.com","steps":[{"op":"wait","seconds":1}]}"#]
        expect(unsafe.allSatisfy { (try? CustomActionPreset.importDraft("AI\n```json\n\($0)\n```\nEND")) == nil },
               "带说明的危险字段、嵌套绕过、链接、超时、越权指令和多份内容仍拒绝")
        let unnamed = try CustomActionPreset.importDraft(#"{"steps":[{"op":"wait","seconds":1}]}"#,defaultName:"My skit")
        expect(unnamed.name == "My skit","无名短剧支持按界面语言传入默认名称")
        let suite = "local.mikan.store.lossy." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let goodA = CustomActionPreset.templates(english:false)[0]
        let goodB = CustomActionPreset.templates(english:false)[1]
        let mixedJSON = """
        [
          \(String(decoding:try JSONEncoder().encode(goodA),as:UTF8.self)),
          {"id":"future","name":"新版短剧","script":{"steps":[{"op":"pose","kind":"futurePose","duration":2}]}},
          \(String(decoding:try JSONEncoder().encode(goodB),as:UTF8.self))
        ]
        """
        defaults.set(Data(mixedJSON.utf8),forKey:CustomActionStore.key)
        let recovered = CustomActionStore(defaults:defaults)
        expect(recovered.presets == [goodA,goodB],"短剧存储单条失效或版本不兼容时保留其余合法短剧")
        var rule = ReminderRule.presets[0]
        rule.action = .custom
        rule.script = full
        expect(rule.message(at:Date()).script == full,"自定义提醒持有短剧副本")
    }

    static func testReminders() throws {
        try testCustomActions()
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
        var dispatcher = MessageDirector(rules:[],now:start)
        var left = Motion(), right = Motion()
        dispatcher.update(AgentPresence(state:.working,source:"QA",ttl:8),message:nil,now:start)
        dispatcher.run(script)
        let pulse = dispatcher.step(now:start,placement:.followCat)
        dispatcher.apply(pulse,to:&left)
        expect(left.delivery.scripted && !right.delivery.active && right.agentPresence.state == .idle,
               "推进消息时钟与指定实例投递相互独立")
        dispatcher.apply(pulse,to:&right)
        left.cancelDelivery()
        let nextPulse = dispatcher.step(now:at(1),placement:.followCat)
        dispatcher.apply(nextPulse,to:&left)
        expect(nextPulse.script == nil && right.delivery.scripted && !left.delivery.scripted &&
               left.agentPresence.state == .working && left.agentPresence.ttl == 7,
               "两实例共用只读状态，独立取消且下一帧不重播剧本")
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
