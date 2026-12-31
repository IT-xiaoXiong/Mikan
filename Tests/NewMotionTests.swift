import Foundation
import simd

extension Checks {
    static func testNextMotion() {
        testTurningPads()
        testTailFinishes()
        testWandHandoff()
        testTailHandoffs()
        testTailChanges()
        testTailFraming()
        testTailInterruptions()
        testSleepInterruptions()
        testWorkingReactions()
        testSharedBeats()
        testGameInvitations()
        testBoxRally()
        testPointerGames()
        testRoamingResponse()
        testSettling()
    }

    private static func testSettling() {
        let o = Options()
        let dt: Float = 1/60
        func frame(_ flow: inout LivingMotion, _ i: Int, _ action: Pastime, _ protected: Bool = false) -> Pose {
            let t = Float(i)*dt
            var p = Pose()
            p.time = t
            p.activity.play(action,age:t,dt:dt,weight:1,side:1)
            if action == .nap { p.sleep = 1 }
            if action == .lounge { p.activity.performance.perch = 1 }
            flow.advance(dt,pose:&p,local:.zero,step:.zero,options:o,idle:false,available:true,
                         active:action,protected:protected,time:t)
            return p
        }
        var flow = LivingMotion(seed:451)
        var early: Rig?, late: Rig?, rail = V3.zero, maxStep: Float = 0
        for i in 0...700 {
            let p = frame(&flow,i,.loaf)
            if i == 285 { early = Rig(p,options:o) }
            if i == 697 { late = Rig(p,options:o) }
        }
        expect(late!.head.y < early!.head.y-0.11 && late!.limbs[0].toe.z > early!.limbs[0].toe.z+0.17,
               "second exhale brings chin down and slides the paws out")
        var prev: Rig?
        for i in 0...389 {
            let pose = frame(&flow,i,.lounge)
            let r = Rig(pose,options:o)
            let rest = pose.expression.rest
            if rest.hanging.x > 0.61 && rest.hanging.y < 0.1 { rail.x = 1 }
            if rest.hanging.y > 0.91 && r.limbs[1].toe.y < 0 { rail.y = 1 }
            rail.z = max(rail.z,rest.slip)
            if let prev { maxStep = max(maxStep,simd_distance(prev.limbs[0].toe,r.limbs[0].toe)) }
            prev = r
        }
        expect(rail.x == 1 && rail.y == 1 && rail.z > 0.92 && maxStep < 0.20,
               "one paw at a time, then a small slip, then recover \(rail) \(maxStep)")
        var phases = V4.zero, toes: Float = 0, tip: Float = 0, drift: Float = 0
        prev = nil
        for i in 0...2700 {
            let p = frame(&flow,i,.nap)
            let a = p.expression.rest
            phases = simd_max(phases,V4(a.facePaw,a.side,a.supine,a.dangling))
            toes = max(toes,abs(a.toes.x))
            tip = max(tip,abs(p.expression.tip))
            let r = Rig(p,options:o)
            if let prev {
                for j in 0..<4 { drift = max(drift,simd_distance(prev.projectedToe(j),r.projectedToe(j))) }
            }
            if a.supine > 0.96 && r.limbs.contains(where:{$0.toe.y < 0.80}) { expect(false,"all four paws up") }
            prev = r
        }
        expect(phases == V4(repeating:1) && toes > 0.8 && tip > 0.18 && drift < 0.21,
               "paw over face, side, supine, loose paw and independent dreams \(phases) \(drift)")
        let paused = frame(&flow,2701,.nap,true).expression
        expect(paused.rest.side == 0 && paused.rest.toes == .zero,"privacy and deliveries own every limb")
        var broad = o, recipe = CustomCatRecipe()
        recipe.bodyBuild = .chubby
        recipe.legStyle = .short
        broad.activeCustomCat = recipe
        let area = V4(0,0,1512,982)
        func box(_ settings: Options) -> V3 {
            var m = Motion(companionSeed:128,live:true)
            let cursor = V2(382,415)
            m.place(at:cursor,settings)
            m.play(.box)
            var answer = V3.zero
            for _ in 0..<1300 {
                m.step(dt,mouse:cursor,bounds:area,options:settings)
                if let actor = m.worldActor, actor.kind == .box {
                    let rest = m.pose.expression.rest
                    answer.x = max(answer.x,rest.squeeze)
                    answer.y = max(answer.y,abs(rest.shimmy))
                    answer.z = actor.scale/settings.unit
                }
            }
            return answer
        }
        let slim = box(o), wide = box(broad)
        expect(slim.x > 0.5 && wide.x > slim.x+0.23 && wide.y > slim.y+0.05 && wide.z < slim.z,
               "broad short-legged cats push a second time \(slim) \(wide)")
        for beat in IdleGesture.allCases {
            var p = Pose(), face = Expression()
            beat.perform(3.81,pose:&p,expression:&face)
            let r = Rig(p,options:o), base = Rig(Pose(),options:o)
            expect(r.head == base.head && r.limbs.map(\.toe) == base.limbs.map(\.toe),
                   "hidden beat releases its joints \(beat)")
        }
    }

    private static func testPointerGames() {
        let box = V4(0,0,1512,982), origin = V2(680,482)
        var o = Options()
        o.sleepDelay = 90
        o.coatTail = .long
        let u = o.unit
        for hz in [30,60,120] {
            let dt = 1/Float(hz)
            func home() -> Motion {
                var m = Motion(companionSeed:33,live:true,projectTail:Rig.projectTail)
                m.place(at:origin,o)
                for _ in 0..<(hz*4) { m.step(dt,mouse:origin,bounds:box,options:o) }
                return m
            }
            for expected in [MirrorGame.Move.sway,.nod,.orbit] {
                var m = home()
                let seat = m.center
                var saw = false, other = false
                for i in 0..<(hz*3) {
                    let t = Float(i)*dt
                    let path: V2
                    switch expected {
                    case .sway: path = V2(sin(t*6)*0.94,1.98)
                    case .nod: path = V2(2.14,cos(t*6)*0.85)
                    case .orbit: path = V2(cos(t*3.65),sin(t*3.65))*2.18
                    }
                    m.step(dt,mouse:seat+path*u,bounds:box,options:o)
                    if m.mirrorMove == expected && abs(m.pose.expression.paw)>0.57 { saw = true }
                    if m.pastime != nil { other = true }
                }
                expect(saw && !other,"intentional \(expected) without stealing an older action @\(hz)")
            }

            var m = home()
            let seat = m.center
            var peak = V3.zero, previous: V2?, drift: Float = 0
            for _ in 0..<3 {
                let tip = Rig.projectTail(m.pose,o).point
                for j in 0..<Int(1.43*Float(hz)) {
                    let cursor = seat+(tip+V2(min(0.61,Float(j)*dt*3.24-0.68),0))*u
                    m.step(dt,mouse:cursor,bounds:box,options:o)
                    let actual = Rig.projectTail(m.pose,o).point
                    if let previous, m.pastime == nil { drift = max(drift,simd_distance(previous,actual)/dt) }
                    previous = actual
                    peak = simd_max(peak,m.pose.expression.guardTail)
                }
            }
            expect(peak.x > 0.96 && peak.y > 0.96 && m.pastime == .tail && drift < 24,
                   "three brushes of the actual moving tip \(peak), \(drift) @\(hz)")
            var paused = home()
            let end = paused.center+Rig.projectTail(paused.pose,o).point*u
            paused.step(dt,mouse:end-V2(0.45*u,0),bounds:box,options:o)
            paused.step(0.45,mouse:end+V2(0.34*u,0),bounds:box,options:o)
            expect(paused.tailTouches == 0 && paused.pose.expression.guardTail == .zero,
                   "a single sample after a long pause never brushes the tail")
            for role in [PointerRole.text,.drag,.precision,.forbidden] {
                var game = home()
                game.context.pointer = role
                for i in 0..<(hz*2) {
                    let point = seat+V2(2.14,cos(Float(i)*dt*6)*0.85)*u
                    game.step(dt,mouse:point,bounds:box,options:o)
                }
                expect(game.mirrorMove == nil && game.tailTouches == 0,"no gesture in \(role) @\(hz)")
            }
        }
    }

    private static func testRoamingResponse() {
        let area = V4(0,0,1512,982), cursor = V2(680,482)
        var o = Options()
        o.habits.mode = .roam
        o.nature = .playful
        o.coatTail = .long
        o.sleepDelay = 90
        var m = Motion(companionSeed:3,live:true,projectTail:Rig.projectTail)
        m.place(at:cursor,o)
        // This seed is about to find a fish when the hand starts swaying.
        for _ in 0..<1200 { m.step(1/60,mouse:cursor,bounds:area,options:o) }
        let seat = m.center
        var response = 0, resumed = false
        for i in 0..<290 {
            let point = seat+V2(sin(Float(min(i,174))*0.10)*0.94,1.98)*o.unit
            m.step(1/60,mouse:point,bounds:area,options:o)
            if m.mirrorMove == .sway { response += 1 }
            if m.pastime == .fish { resumed = true; break }
        }
        expect(response >= 108 && resumed,"a roaming discovery waits for the hand response, then runs")
    }

    private static func testBoxRally() {
        let dt: Float = 1/60, origin = V2(512,380), area = V4(0,0,1500,900), u: Float = 24
        func space(_ hand: V2, step: V2 = .zero) -> PlaySpace {
            let b = Brush(hand,from:hand-step,center:origin,unit:u,dt:dt,enabled:true)
            return PlaySpace(dt:dt,mouse:hand,center:origin,yaw:0.26,low:V2(80,80),
                             high:V2(1410,816),unit:u,brush:b,nature:.curious)
        }
        let idle = space(V2(846,402))
        func tick(_ day: inout CatDay, _ now: Float, _ s: PlaySpace) {
            _ = day.advance(s,now:now,hour:20,bounds:area,canStart:true,canPlay:true,automatic:true,yielding:false)
        }
        var start = CatDay(seed:8)
        tick(&start,60,idle)
        start.cancel(now:61)
        tick(&start,330,idle)
        var untouched = start
        untouched.interrupt(now:331,work:true)
        expect(start.scene?.kind == .boxBall && untouched.intent == nil,"a box alone never parks a ball")
        // Sweep on each reach, first on the way in and then on the way out.
        for contact in [72,229] {
            var day = start, last: Rig?, peak: Float = 0
            var p = Pose()
            p.sit = 1
            p.yaw = 0.26
            for i in 1...contact+25 {
                let point = day.scene?.secondary?.position ?? .zero
                p.time = Float(i)*dt
                tick(&day,330+p.time,i == contact ? space(point,step:V2(-3,0)) : idle)
                guard let scene = day.scene, i >= contact-1 else { continue }
                p.activity = scene.art
                p.expression = scene.face
                p.boxDepth = scene.primary?.progress ?? 0
                let r = Rig(p)
                if let last {
                    peak = max(peak,simd_distance(r.worldPt(r.head),last.worldPt(last.head)))
                    for (a,b) in zip(r.limbs,last.limbs) {
                        peak = max(peak,simd_distance(r.worldPt(a.toe),last.worldPt(b.toe)))
                    }
                }
                last = r
            }
            guard let ball = day.scene?.secondary, day.scene?.responded == true else {
                expect(false,"a moving hand can save the yarn on either reach")
                continue
            }
            expect(peak > 0 && peak < 0.22,"head and reaching paw emerge continuously from the box")
            let now = 330+p.time
            for work in [false,true] {
                var held = day
                held.interrupt(now:now,work:work)
                held.afterWork(now:now+0.3,busy:work,bounds:area,unit:u,dt:0.3)
                expect(held.parked?.position == ball.position && held.parked?.phase == ball.phase &&
                       held.parked?.scale == ball.scale && held.intent?.kind == .yarn,
                       "interruption keeps the rescued ball even while the box is still fading")
                held.afterWork(now:now+2,busy:false,bounds:area,unit:u)
                tick(&held,now+3,idle)
                expect(held.scene?.kind == .yarn && held.visible?.position == ball.position &&
                       held.visible?.scale == ball.scale && held.parked == nil && held.scene?.secondary == nil,
                       "a single rally resumes with the small ball and no second box")
                held.interrupt(now:now+4,work:work)
                expect(held.intent == nil,"a recovered box rally never queues a second recovery")
            }
        }
    }

    private static func testGameInvitations() {
        let u: Float = 24
        let anchor = V2(520,421)
        func space(_ center: V2, hand: V2, step: V2 = .zero, pressed: Bool = false) -> PlaySpace {
            let b = Brush(hand,from:hand-step,center:center,unit:u,dt:1/60,enabled:!pressed)
            return PlaySpace(dt:1/60,mouse:hand,center:center,yaw:1.2,
                             low:V2(70,60),high:V2(1390,875),unit:u,brush:b,nature:.curious)
        }
        let s = space(anchor,hand:anchor+V2(7,0)*u)
        var story = DailyScene(.statue,space:s,hour:14,demonstrate:true)
        var held = 0
        for _ in 0..<1300 {
            _ = story.advance(s,hour:14)
            if abs(story.face.paw)>0.9 { held += 1 }
            if story.finished { break }
        }
        expect(story.finished && !story.responded && held > 35 && story.statue?.prompts == 2,
               "two silent examples never record a stationary hand as a response")
        for press in [false,true] {
            var room = DailyScene(.boxBall,space:s,hour:14)
            var swept = false, changed = false, gotBack = false, resting = false
            var pos = anchor, yaw: Float = 1.2
            for _ in 0..<2300 {
                let tap = !swept && room.age > 3.9
                let point = tap ? (room.secondary?.position ?? s.mouse) : s.mouse
                let sample = space(pos,hand:point,step:tap ? V2(-0.14*u,0) : .zero,pressed:press)
                let view = PlaySpace(dt:sample.dt,mouse:point,center:pos,yaw:yaw,low:sample.low,high:sample.high,
                                     unit:u,brush:sample.brush,nature:sample.nature)
                let guide = room.advance(view,hour:14)
                yaw += wrap(guide.heading-yaw)*damp(12,1/60)
                let d = guide.goal-pos
                pos += d*min(1,guide.pace*u/60/max(0.0001,simd_length(d)))
                swept = swept || tap
                if room.responded {
                    changed = changed || (room.secondary?.kind == .yarn && room.primary == nil)
                    gotBack = gotBack || room.fetch?.stage == .bat
                }
                resting = resting || room.resting
                if room.finished { break }
            }
            expect(room.finished && resting && room.responded != press && changed != press && gotBack != press,
                   "rescue hands off the same ball or curls into the box, button held \(press) \(room.finished) \(room.responded) \(changed) \(gotBack)")
        }
        var games = PointerGames(), o = Options(), p = Pose()
        o.nature = .reserved
        p.sit = 1
        let tip = V2(1.74,-0.93)
        var pin: Float = 0, count = 0
        for i in 0..<360 {
            let t = Float(i)/60
            var d = min(0.67,Float(i%83)*0.054-0.68)
            if i > 249 { d = 0.67 }
            let here = tip+V2(d,0)
            let step: Float = d < 0.67 ? 0.054 : 0
            let b = Brush(here,from:here-V2(step,0),center:.zero,unit:1,dt:1/60,enabled:true)
            if games.observe(b,now:t,enabled:true,pose:p,options:o,tip:{ _,_ in tip }) { count += 1 }
            p.expression = Expression()
            games.apply(t,pose:&p,options:o)
            pin = max(pin,p.expression.guardTail.z)
        }
        expect(count == 0 && pin > 0.98,"reserved cat pins the tail instead of chasing")
    }

    private static func testSharedBeats() {
        let area = V4(0,0,1440,900)
        let hosts: [(Coat,TailStyle,Int,Int)] = [
            (.apricot,.long,560,86),(.ginkgo,.standard,1140,86),(.roll,.original,380,86),
            (.ginkgo,.long,345,56),(.opal,.long,1090,184),(.rose,.long,345,56),(.cloud,.standard,1090,184)
        ]
        for (host,tail,x,size) in hosts {
            var o = Options()
            o.select(host)
            o.coatTail = tail
            o.size = Float(size)
            var visitor = o
            visitor.activeCustomCat = CustomCatRecipe(name:"团子",pattern:.calico)
            var cat = Motion(companionSeed:42,live:true,projectTail:Rig.projectTail)
            let hand = V2(Float(x),400)
            cat.place(at:hand,o)
            expect(cat.visit(visitor,resident:o),"visitor starts with \(host)")
            var peak: Float = 0, miss: Float = 0, sniff: Float = 0, first: Int?, second: Int?
            var shift = V2(100,0), notice: Float = 0, slept = 0, lastTip: V2?, speed: Float = 0
            var width: Float = 0
            for frame in 0..<60*59 {
                cat.step(1/60,mouse:hand,bounds:area,options:o)
                guard let other = cat.guestFrame else { continue }
                let a = cat.pose, b = other.pose, tap = b.expression.tapAt
                if a.activity.performance.yawnGap > 0.62 && first == nil { first = frame }
                if b.activity.performance.yawnGap > 0.62 && second == nil { second = frame }
                if cat.visitPart == .groom {
                    let dir = (other.center-cat.center)/o.unit
                    let rig = Rig(a,options:o)
                    width = max(width,tailExtent(rig))
                    let tip = rig.projectedTailTip()
                    if let lastTip { speed = max(speed,simd_distance(tip,lastTip)*60) }
                    lastTip = tip
                    if abs(a.expression.offered) > 0.8 {
                        peak = max(peak,tap.z)
                        sniff = max(sniff,b.activity.sniff)
                    }
                    if tap.z > 0.94 {
                        let paw = Rig(b,options:other.options).projectedToe(tap.x > 0 ? 0 : 1)
                        miss = max(miss,simd_distance(paw+dir,tip))
                    }
                }
                if cat.visitPart == .nap {
                    let gap = simd_distance(other.center,cat.center)/o.unit
                    shift = V2(min(shift.x,gap),max(shift.y,gap))
                    notice = max(notice,min(abs(a.expression.head),abs(b.expression.head)))
                    if slept == 0 && a.sleep>0.94 && b.sleep>0.94 { slept = frame }
                }
            }
            expect(speed < 29 && (o.resolvedAppearance.shortTail ? sniff > 0.91 && peak == 0 :
                        peak > 0.95 && miss < 0.29), "visitor taps the right tail \(host) \(miss) \(peak) \(sniff) \(speed)")
            expect(width < canvasSpan*0.5-0.06,"visitor can see the whole tail \(host) \(width)")
            expect(first != nil && second != nil && (42...106).contains(second!-first!),
                   "delayed contagious yawn \(host)")
            expect(shift.x > 2.28 && shift.y-shift.x > 0.44 && notice>0.24 && slept > 0 && slept < 45*60,
                   "watch the corner, share the spot, nap \(host) \(shift) \(notice) \(Float(slept)/60)")
        }
    }

    private static func testWorkingReactions() {
        let rate: Float = 1/60, mouse = V2(730,462), area = V4(0,0,1512,982)
        var o = Options()
        o.workmateMode = .partner
        func job(_ state: AgentState, _ id: String = "a") -> AgentPresence {
            AgentPresence(state:state,source:"Codex",ttl:220,taskID:id)
        }
        var cat = Motion(companionSeed:8,live:true,projectTail:Rig.projectTail)
        cat.place(at:mouse,o)
        func run(_ frames: Int) {
            for _ in 0..<frames { cat.step(rate,mouse:mouse,bounds:area,options:o) }
        }
        cat.together(.pass)
        run(110)
        let parked = cat.worldActor?.position
        let now = Date(timeIntervalSince1970:500)
        var pool = AgentPresencePool()
        pool.update(job(.working),now:now)
        cat.setPresence(pool.current(now:now))
        var touched = false
        for _ in 0..<205 {
            run(1)
            let p = cat.pose
            if p.expression.visor > 0.99 {
                let r = Rig(p,options:o), rim = r.head + r.headBasis*V3(-0.73,-0.055,0.591)
                let point = r.projectedToe(0)
                let aim = p.activity.workPanel.focus
                if p.activity.workPanel.phase > 0.46 && p.activity.workPanel.phase < 0.55 {
                    touched = simd_distance(r.limbs[1].toe,rim) < 0.10 && simd_distance(point,aim) < 0.21
                }
            }
        }
        expect(touched && cat.extraActor?.position == parked,"one pad sets the visor while the other taps the first key")
        pool.update(job(.working,"b"),now:now)
        let age = cat.delivery.age
        cat.setPresence(pool.current(now:now))
        expect(cat.agentPresence.parallelWork && cat.agentPresence.workingMask.nonzeroBitCount == 1 &&
               cat.delivery.age == age,"two jobs, one client, no duplicate avatar or desk restart")
        var glance = V2.zero, lash: Float = 0
        for _ in 0..<630 {
            run(1)
            let face = cat.pose.expression
            glance = V2(max(glance.x,face.head),min(glance.y,face.head))
            lash = max(lash,abs(face.tip))
        }
        expect(glance.x > 0.21 && glance.y < -0.21 && lash > 0.36,"check on both jobs")
        pool.update(job(.idle,"b"),now:now)
        cat.setPresence(pool.current(now:now))
        run(90)
        expect(!cat.agentPresence.parallelWork && abs(cat.pose.expression.head) < 0.01,"quiet after the other job leaves")
        var approval = cat
        approval.setPresence(job(.waitingApproval))
        approval.announceApproval()
        var ear = 0, turn = 0
        for i in 0..<260 {
            approval.step(rate,mouse:mouse,bounds:area,options:o)
            if approval.pose.touchedEar.y > 0.5 { ear = i }
            if approval.pose.expression.eye.y > 0.40 && approval.pose.expression.nod < -0.11 && turn == 0 { turn = i }
        }
        expect(ear > 0 && turn > ear+28 && approval.agentPresence.state == .waitingApproval,
               "look at the user after the tug without acting on approval")
        let before = WorkActing.typingTime(180)
        expect(WorkActing.typingTime(183)-before < 0.71 && WorkActing.typingTime(183)-before > 0.60 &&
               abs(WorkActing.typingTime(294)-WorkActing.typingTime(292)-1.22) < 0.001,
               "drowsy typing slows down without skipping a beat on later cycles")
        var failure = cat
        failure.setPresence(job(.error))
        var taps = 0, wasDown = false, recovered = false, isolated = false, late = false
        for i in 0..<370 {
            failure.step(rate,mouse:mouse,bounds:area,options:o)
            let panel = failure.pose.activity.workPanel
            let stroke = panel.phase-floor(panel.phase)
            let down = panel.reveal > 0.96 && (0.46...0.55).contains(stroke)
            if down && !wasDown && failure.pose.expression.press == 0 { taps += 1 }
            wasDown = down
            if !recovered, let start = failure.worldActor, start.kind == .bug, failure.pose.expression.press > 0.95 {
                for id in ["a","b"] {
                    var resume = failure
                    resume.setPresence(job(.working,id))
                    var gap: Float = 100, travel: Float = 0
                    for _ in 0..<105 {
                        resume.step(rate,mouse:mouse,bounds:area,options:o)
                        if let bug = resume.worldActor, bug.kind == .bug {
                            let d = simd_distance(bug.position,start.position)/o.unit
                            gap = min(d,gap)
                            travel = max(travel,d)
                        }
                    }
                    if id == "a" {
                        recovered = gap < 0.04 && travel > 1.65 && resume.worldActor == nil &&
                            resume.extraActor?.position == parked && resume.pose.activity.workPanel.reveal > 0.95
                    } else { isolated = travel == 0 }
                }
            }
            if i == 347 {
                failure.setPresence(job(.working))
                late = failure.worldActor == nil
            }
            if i > 347 && failure.worldActor != nil { late = false }
        }
        expect(taps == 2 && recovered && isolated && late,"two repair taps and only the same live bug escapes \(taps) \(recovered) \(isolated) \(late)")
        cat.setPresence(job(.done))
        var visor = 0, shake = 0, stretch = 0, jumps = 0, previous = false, game = 0
        let count = cat.delivery.completionHops
        for i in 1...775 {
            run(1)
            if cat.pose.expression.visor > 0.9 && cat.pose.activity.workPanel.reveal > 0.5 { visor = i }
            let up = cat.pose.hop > 0.15 && cat.worldActor?.kind == .heart
            if up && !previous { jumps += 1 }
            previous = up
            if jumps == count && cat.delivery.active && abs(cat.pose.expression.head) > 0.14 { shake = i }
            if cat.delivery.active && cat.pose.stretch > 0.92 { stretch = i }
            if cat.dailyScene?.kind == .yarn && cat.worldActor?.position == parked && game == 0 { game = i }
        }
        expect(visor > 0 && jumps == count && shake > visor && stretch > shake && game > stretch &&
               !cat.delivery.active && cat.extraActor == nil,
               "visor, exact hops, head shake, full stretch, same ball \(visor) \(jumps) \(shake) \(stretch) \(game)")
    }

    private static func testSleepInterruptions() {
        let cursor = V2(630,465), screen = V4(0,0,1512,982)
        for cat in [Coat.apricot,.ginkgo,.roll] {
            var o = Options()
            o.select(cat)
            o.top.scope = .desktopOnly
            o.habits.mode = .follow
            o.sleepDelay = 4
            var sleeping = Motion(companionSeed:8,live:true,projectTail:Rig.projectTail)
            sleeping.place(at:cursor,o)
            sleeping.play(.nap)
            for _ in 0..<1800 {
                sleeping.step(1/60,mouse:cursor,bounds:screen,options:o)
                if sleeping.pose.expression.rest.supine > 0.98 { break }
            }
            expect(sleeping.pose.expression.rest.supine > 0.98 && sleeping.pose.sleep == 1,
                   "a real nap can roll over without waking \(cat)")
            for action in 0...5 {
                var m = sleeping
                switch action {
                case 1: m.recall()
                case 2: m.setPresence(.init(state:.working,source:"Codex"))
                case 3: m.play(.wash)
                case 4: m.button(0,down:true,at:cursor)
                case 5: m.protectInput(true)
                default: break
                }
                var old = Rig(m.pose,options:o)
                let hand = action == 0 ? cursor+V2(80,9) : cursor
                var paw: Float = 0, head: Float = 0, tip: Float = 0
                for _ in 0..<31 {
                    m.step(1/60,mouse:hand,bounds:screen,options:o)
                    let r = Rig(m.pose,options:o)
                    for i in 0..<4 { paw = max(paw,simd_distance(old.projectedToe(i),r.projectedToe(i))) }
                    head = max(head,simd_distance(old.worldPt(old.head),r.worldPt(r.head)))
                    tip = max(tip,simd_distance(old.projectedTailTip(),r.projectedTailTip()))
                    old = r
                    if m.pose.activity.workPanel.reveal > 0 { expect(false,"roll back before working") }
                }
                if action == 5 {
                    let blocking = !m.wantsKeys && m.pose.stretch == 0 && tip < 0.42
                    for _ in 0..<65 { m.step(1/60,mouse:hand,bounds:screen,options:o) }
                    expect(blocking && !m.wantsKeys && m.pose.coverEyes == 1 && m.pose.sleep < 0.01,
                           "a protected field gathers sleeping paws quietly, without flicking the tail")
                }
                expect(paw < 0.24 && head < 0.15 && m.pose.expression.rest.supine == 0 &&
                       m.pose.expression.rest.side == 0 && m.pose.sleep < 0.08,
                       "wake from the actual resting pose \(cat) \(action) \(paw) \(head)")
            }
        }
        var rest = RestCycle(seed:8), shelf = Pose()
        shelf.sleep = 1
        shelf.renderSize = 54
        var peak = V2.zero
        for _ in 0..<1600 {
            var e = Expression()
            rest.apply(1/60,pose:shelf,expression:&e,loading:0,mayTurn:true,style:PerformanceProfile(.playful))
            peak.x = max(peak.x,e.rest.facePaw)
            peak.y = max(peak.y,e.rest.supine,e.rest.side,e.rest.dangling)
        }
        expect(peak.x > 0.97 && peak.y == 0,"small dreams fit the top corridor without rolling off it")
    }

    private static func testTailInterruptions() {
        let bounds = V4(0,0,1512,982)
        let cursor = V2(615,452)
        for coat in [Coat.ginkgo,.roll,.toast,.cloud] {
            var o = Options()
            o.select(coat)
            o.nature = .playful
            o.sleepDelay = 90
            o.coatTail = coat == .roll ? .short : coat == .cloud ? .standard : .long
            var cat = Motion(companionSeed:66,live:true,projectTail:Rig.projectTail)
            cat.place(at:cursor,o)
            for _ in 0..<240 { cat.step(1/60,mouse:cursor,bounds:bounds,options:o) }
            let seat = cat.center
            var hand = cursor, previous: V2?
            var excursion: Float = 0, rate: Float = 0
            for _ in 0..<2 {
                let tip = Rig.projectTail(cat.pose,o).point
                for i in 0..<86 {
                    hand = seat+(tip+V2(min(0.61,Float(i)*0.054-0.68),0))*o.unit
                    cat.step(1/60,mouse:hand,bounds:bounds,options:o)
                    let rig = Rig(cat.pose,options:o)
                    let at = rig.projectedTailTip()
                    excursion = max(excursion,tailExtent(rig))
                    if let previous { rate = max(rate,simd_distance(previous,at)*60) }
                    previous = at
                }
            }
            expect(excursion < canvasSpan*0.5-0.06 && rate < 24,
                   "crossing tail remains visible \(coat) \(excursion) \(rate)")
            expect(cat.pose.expression.guardTail.y > 0.97,"tail has changed sides \(coat)")
            for changeCoat in [false,true] {
                var changed = cat, next = o
                if changeCoat { next.select(.apricot) }
                else { next.coatTail = o.resolvedAppearance.shortTail ? .long : .short }
                changed.step(1/60,mouse:hand,bounds:bounds,options:next)
                expect(changed.tailTouches == 0 && changed.pose.expression.guardTail == .zero &&
                       changed.pose.expression.release == nil,"the new tail never inherits an old contact or release")
            }
            var follow = cat
            let target = Rig.projectTail(follow.pose,o).point
            for i in 0..<86 {
                let h = seat+(target+V2(min(0.61,Float(i)*0.054-0.68),0))*o.unit
                follow.step(1/60,mouse:h,bounds:bounds,options:o)
                excursion = max(excursion,tailExtent(Rig(follow.pose,options:o)))
            }
            expect(excursion < canvasSpan*0.5-0.06 &&
                   (follow.pastime == .tail) != o.resolvedAppearance.shortTail,
                   "third touch releases the same tail in frame \(coat) \(excursion)")
            for event in 0..<7 {
                var m = cat
                var here = hand
                switch event {
                case 0: here = cursor+V2(7,-3)*o.unit
                case 1: m.context.pointer = .text
                case 2: m.play(.wash)
                case 3: m.recall()
                case 4: m.key(caret:cursor)
                case 5: m.protectInput(true)
                default: break // Let the invitation expire on its own.
                }
                var tip = Rig.projectTail(m.pose,o).point
                var speed: Float = 0
                for _ in 0..<(event == 6 ? 222 : 56) {
                    m.step(1/60,mouse:here,bounds:bounds,options:o)
                    let sample = Rig.projectTail(m.pose,o)
                    speed = max(speed,simd_distance(tip,sample.point)*60)
                    tip = sample.point
                }
                expect(m.tailTouches == 0 && m.pose.expression.release == nil &&
                       m.pose.expression.guardTail == .zero && speed < 29 && m.pastime != .tail,
                       "body takes over, tail follows \(coat) \(event) speed \(speed)")
            }
        }
    }

    private static func tailExtent(_ rig: Rig) -> Float {
        rig.tail.reduce(Float(0)) { extent, node in
            let p = project3D(rig.worldPt(V3(node.x,node.y,node.z)))
            return max(extent,max(abs(p.x),abs(p.y))+node.w)
        }
    }

    private static func testTailFraming() {
        let desk = V4(0,0,1512,982), pointer = V2(730,462)
        for (coat,action) in [(Coat.apricot,Pastime.box),(.ginkgo,.box),(.toast,.belly),(.cloud,.nap)] {
            var o = Options()
            o.select(coat)
            o.nature = .curious
            o.coatTail = .long
            o.top.scope = .desktopOnly
            o.sleepDelay = action == .nap ? 3 : 35
            var m = Motion(companionSeed:64,live:true,projectTail:Rig.projectTail)
            m.place(at:pointer,o)
            m.context.window = V4(120,110,1290,485)
            m.play(action)
            var extent: Float = 0, jump: Float = 0, deep = false, leaving = false
            var side: Float?, tip: V2?, rolled = false
            for i in 0..<(action == .nap ? 2220 : 1050) {
                m.step(1/60,mouse:pointer,bounds:desk,options:o)
                let p = m.pose
                rolled = rolled || max(p.expression.rest.supine,p.activity.performance.rollHip)>0.91
                if action == .nap && !i.isMultiple(of:4) { continue }
                let r = Rig(p,options:o)
                extent = max(extent,tailExtent(r))
                if p.boxDepth > 0.1 {
                    if let side, side != p.tailSide { expect(false,"tail changed side inside the box"); break }
                    side = p.tailSide
                    deep = deep || p.boxDepth > 0.97
                    leaving = leaving || deep && p.boxDepth < 0.62
                    let point = r.projectedTailTip()
                    if let tip { jump = max(jump,simd_distance(point,tip)) }
                    tip = point
                }
            }
            expect(extent < canvasSpan*0.5-0.06 && (action == .box ? leaving && jump < 0.67 : rolled),
                   "long tail stays in frame on entry and exit \(action) \(coat) \(extent) \(jump)")
        }
        for coat in [Coat.apricot,.ginkgo,.toast] {
            var lesson = LessonPlayer()
            var o = Options()
            o.select(coat)
            let p = lesson.sample(.ambush,time:0.80,options:o)
            expect(p.expression.rest.squeeze == 0 && abs(p.clearance.y-0.32) < 0.001 &&
                   abs((lesson.item?.scale ?? 0)-1) < 0.001,"stock lesson keeps its recorded rim \(coat)")
        }
    }

    private static func testTailChanges() {
        let area = V4(0,0,1512,982), cursor = V2(1122,430)
        for swap in [false,true] {
            var o = Options()
            o.select(.cloud)
            o.coatTail = .long
            var m = Motion(companionSeed:3,live:true,projectTail:Rig.projectTail)
            m.place(at:cursor,o)
            m.play(.tail)
            var changed = false, last: V2?, peak: Float = 0
            var ending: TailFinish?
            for _ in 0..<720 {
                if swap && !changed && m.pose.activity.performance.spin > 0.95 {
                    o.coatTail = .short
                    changed = true
                    last = nil
                }
                m.step(1/60,mouse:cursor,bounds:area,options:o)
                let p = m.pose.activity.performance
                if let e = p.ending { ending = e }
                if ending != nil && m.pastime == nil { break }
                let tip = Rig.projectTail(m.pose,o).point
                if let last { peak = max(peak,simd_distance(last,tip)) }
                last = tip
                if changed && p.cup != 0 { expect(false,"no chin or paw contact with a bobtail"); break }
            }
            if swap {
                expect(changed && ending == .check && m.pastime == nil,"switch to a bobtail during the chase")
            } else {
                expect(ending == .hug && m.pastime == nil && peak < 0.38,
                       "plume uncurls before the turn home, including the full exit")
            }
        }
    }

    private static func testTailHandoffs() {
        let area = V4(0,0,1512,982), cursor = V2(1122,430)
        var o = Options()
        o.select(.apricot)
        o.coatTail = .long
        o.top.scope = .desktopOnly
        var chase = Motion(companionSeed:2,live:true,projectTail:Rig.projectTail)
        chase.place(at:cursor,o)
        chase.play(.tail)
        for frame in 0...324 {
            chase.step(1/60,mouse:cursor,bounds:area,options:o)
            guard frame == 180 || frame == 324 else { continue }
            let play = chase.pose.activity.performance
            expect(frame == 180 ? play.spin > 0.95 : play.cup > 0.95,"interrupt a turn and a chin hold \(frame)")
            for work in [false,true] {
                var m = chase
                if work { m.setPresence(.init(state:.working,source:"Codex")) }
                else { m.recall() }
                var last = Rig(m.pose,options:o)
                var tip: Float = 0, paw: Float = 0, extent: Float = 0
                var overlap = false, resumed = false
                for i in 0..<180 {
                    // A second message must not restart the outgoing pose.
                    if work && i == 7 { m.setPresence(.init(state:.waitingApproval,source:"Codex")) }
                    if work && i == 11 { m.setPresence(.init(state:.working,source:"Codex")) }
                    m.step(1/60,mouse:cursor,bounds:area,options:o)
                    let r = Rig(m.pose,options:o)
                    tip = max(tip,simd_distance(last.projectedTailTip(),r.projectedTailTip()))
                    extent = max(extent,tailExtent(r))
                    for j in 0..<4 { paw = max(paw,simd_distance(last.projectedToe(j),r.projectedToe(j))) }
                    let panel = m.pose.activity.workPanel.reveal
                    if panel > 0 && m.pastime == .tail { overlap = true }
                    if panel > 0.95 { resumed = true }
                    last = r
                }
                expect(m.pastime != .tail && resumed == work && !overlap && tip < 0.45 &&
                       extent < canvasSpan*0.5-0.06 && paw < 0.46,
                       "set down the tail before \(work ? "work" : "recall") \(frame) \(tip) \(extent) \(paw)")
            }
        }
    }

    private static func testWandHandoff() {
        let area = V4(0,0,1512,982), mouse = V2(1122,430)
        var o = Options()
        o.select(.toast)
        o.coatTail = .long
        o.top.scope = .desktopOnly
        var m = Motion(companionSeed:2,live:true,projectTail:Rig.projectTail)
        m.place(at:mouse,o)
        m.play(.tail)
        for _ in 0...108 { m.step(1/60,mouse:mouse,bounds:area,options:o) }
        m.lure(.feather)
        var previous = Rig(m.pose,options:o)
        var bat: Float = 0, peak: Float = 0
        for _ in 0..<135 {
            m.step(1/60,mouse:mouse,bounds:area,options:o)
            let r = Rig(m.pose,options:o)
            for i in 0..<2 { peak = max(peak,simd_distance(r.projectedToe(i),previous.projectedToe(i))) }
            previous = r
            bat = max(bat,m.pose.activity.performance.bat)
            if m.pose.activity.performance.leap > 0 { break }
        }
        expect(bat > 0.66 && m.pose.activity.performance.leap > 0 && peak < 0.25,
               "withdraw the swatting paw on the way into the first pounce \(bat) \(peak)")
    }

    private static func testTurningPads() {
        for coat in [Coat.apricot,.ginkgo,.smoke] {
            var o = Options()
            o.select(coat)
            o.coatTail = .long
            for s: Float in [-1,1] {
                var p = Pose(), last = [Int:V3]()
                var contacts = 0, moved: Float = 0, outside: Float = 0, inside: Float = 0
                let cat = o.resolvedAppearance
                for i in 0...456 {
                    let t = Float(i)/120
                    p.yaw = wrap(-s*1.12+cat.tailTurn(t,side:s))
                    p.turn = -s*0.52
                    p.activity.play(.tail,age:t,dt:1/120,weight:1,side:s)
                    cat.chasingTail(&p.activity,t:t,weight:1)
                    guard let stride = TurningStride(p,cat:cat), stride.weight > 0.999 else { continue }
                    let rig = Rig(p,options:o)
                    var planted = 0
                    for (j,l) in rig.limbs.enumerated() {
                        let tip = rig.worldPt(l.toe)
                        if stride.step(front:l.front,leg:l.side).planted {
                            if let old = last[j] { moved = max(moved,simd_distance(old,tip)) }
                            last[j] = tip
                            contacts += 1
                            planted += 1
                        } else {
                            last[j] = nil
                            if l.side == s { outside = max(outside,tip.y) }
                            else { inside = max(inside,tip.y) }
                        }
                    }
                    if planted < 1 { expect(false,"turn has support") }
                }
                expect(contacts > 360 && moved < 0.001 && outside > inside+0.06,
                       "fixed planted toes through yaw wrap, longer outside stride \(coat) \(s) \(moved)")
            }
        }
    }

    private static func testTailFinishes() {
        var picker = TailRepertoire(seed:65535)
        var seen = Set<Int>()
        var o = Options()
        for _ in 0..<14 {
            for mood in Temperament.allCases {
                let last = picker.selected
                picker.begin(o.resolvedAppearance,nature:mood)
                if !seen.isEmpty && picker.selected == last { expect(false,"no repeat encore") }
                seen.insert(picker.selected.rawValue)
            }
        }
        expect(seen.count == 5 && !seen.contains(TailFinish.check.rawValue),"five desktop endings in rotation")
        for style in [TailStyle.long,.standard,.short] {
            o.coatTail = style
            let mouse = V2(690,460)
            var m = Motion(companionSeed:64,live:true)
            m.place(at:mouse,o)
            m.play(.tail)
            var ending: TailFinish?, reached = false, returned = false
            for _ in 0..<780 {
                m.step(1/60,mouse:mouse,bounds:V4(0,0,1512,982),options:o)
                let p = m.pose.activity.performance
                if let value = p.ending { ending = value }
                if ending != nil && p.pursuit != nil { expect(false,"no second spin after the chase") }
                if ending != nil && max(p.cup,abs(p.shiver),p.content,p.brace,m.pose.activity.wash) > 0.3 { reached = true }
                if reached && m.pastime == nil { returned = true; break }
            }
            expect(returned && (ending == .check) == (style == .short),"tail \(style) finishes and releases")
        }
        for coat in [Coat.apricot,.ginkgo,.smoke] {
            o.select(coat)
            for style in [TailStyle.standard,.long] {
                o.coatTail = style
                var far: Float = 0, speed: Float = 0, close: Float = 10
                for end in [TailFinish.nibble,.tickle,.hug] {
                    var last: V2?
                    for i in 0...Int(end.duration*60) {
                        let t = Float(i)/60
                        var p = Pose()
                        p.time = 5+t
                        p.sit = smooth(0.11,0.9,t)
                        p.tailSide = 1
                        p.activity.side = 1
                        end.perform(&p.activity,age:t,weight:1)
                        let rig = Rig(p,options:o)
                        let tip = rig.projectedTailTip()
                        if let last { speed = max(speed,simd_distance(last,tip)) }
                        last = tip
                        if p.activity.performance.cup > 0.995 {
                            let node = rig.tail[12]
                            let chin = rig.head+rig.headBasis*V3(0,-0.27,0.66+node.w)
                            far = max(far,simd_distance(V3(node.x,node.y,node.z),chin))
                            for n in rig.tail {
                                let q = rig.headBasis.transpose*(V3(n.x,n.y,n.z)-rig.head)
                                close = min(close,simd_length(q/rig.appearance.anatomy.skull))
                            }
                        }
                    }
                }
                expect(far < 0.21 && speed < 0.44 && close > 1,
                       "tail rests at jaw, free of head, no jumps \(coat) \(style) \(far), \(speed), \(close)")
            }
        }
    }
}
