import Foundation
import simd

extension Checks {
    static func testLiveCompanion() {
        testSmallMovements()
        testTailPursuit()
        testInvitations()
        testDailyStories()
        testLifeNotes()
        testPlayHandoffs()
        testTaskReturn()
        testGuests()
    }

    private static func testSmallMovements() {
        var o = Options()
        o.nature = .curious
        let dt: Float = 1/60
        func reaction(_ settings: Options, asleep: Bool, precise: Bool, blocked: Bool) -> [Expression] {
            var live = LivingMotion(seed:43)
            return (0..<90).map { i in
                var p = Pose()
                p.sleep = asleep ? 1 : 0
                p.activity.keyboard.reveal = precise ? 1 : 0
                live.advance(dt,pose:&p,local:V2(2,0),step:i == 0 ? V2(0.16,0) : .zero,
                             options:settings,idle:true,available:true,active:nil,protected:blocked,time:Float(i)*dt)
                return p.expression
            }
        }
        let awake = reaction(o,asleep:false,precise:false,blocked:false)
        let ear = awake.firstIndex { $0.ear.x > 0.01 }!
        let eye = awake.firstIndex { $0.eye.x > 0.01 }!
        let head = awake.firstIndex { $0.head > 0.01 }!
        let body = awake.firstIndex { $0.chest > 0.005 }!
        expect(ear < eye && eye < head && head < body && awake.allSatisfy { $0.ear.y == 0 },
               "a near sound leads one ear, eyes, head and chest in order")
        let sleep = reaction(o,asleep:true,precise:false,blocked:false)
        expect(sleep.contains { $0.peek > 0.49 } && sleep.allSatisfy { $0.head == 0 && $0.chest == 0 },
               "one eyelid can peek without pulling the sleeping body up")
        for (precise,blocked) in [(true,false),(false,true)] {
            let locked = reaction(o,asleep:false,precise:precise,blocked:blocked)
            expect(locked.allSatisfy { $0.eye == .zero && $0.head == 0 && $0.paw == 0 && $0.chest == 0 },
                   "no procedural override of keyboard or protected channels")
        }
        var folded = o
        folded.select(.lilac)
        folded.nature = .curious
        let smaller = reaction(folded,asleep:false,precise:false,blocked:false)
        expect(smaller[5].ear.x > 0 && smaller[5].ear.x < awake[5].ear.x*0.5,"folded ears use a smaller range")
        var flow = LivingMotion(seed:4)
        var settled: Float = 0
        for i in 0..<320 {
            var p = Pose()
            p.activity.loaf = 1
            flow.advance(dt,pose:&p,local:.zero,step:.zero,options:o,idle:false,
                         available:true,active:.loaf,protected:false,time:Float(i)*dt)
            precondition(p.expression.melt >= settled)
            settled = p.expression.melt
        }
        expect(settled > 0.95,"the loaf settles gradually")
        o.coatTail = .short
        let short = o.resolvedAppearance
        o.coatTail = .long
        expect(abs(short.tailTurn(2.86,side:1)) < 1.4 &&
               abs(o.resolvedAppearance.tailTurn(2.86,side:1)) > 10,"tail chase uses the actual selected tail")
        var custom = CustomCatRecipe()
        custom.tailStyle = .short
        o.activeCustomCat = custom
        expect(o.resolvedAppearance.shortTail,"a studio visitor does not inherit an official tail")
    }

    private static func testTailPursuit() {
        let area = V4(0,0,1512,982)
        let bar = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                             leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        let task = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        func xyz(_ p: V4) -> V3 { V3(p.x,p.y,p.z) }
        // Check the solved joints, including the very first and last frames.
        // Looking at yaw alone misses the old twice-per-revolution tail flip.
        func run(_ o: Options, _ hz: Int, shelf: PerchZones? = nil, right: Bool = false,
                 script: Bool = false, recall: Bool = false) {
            let mouse = V2(right ? 1170 : 392,462), dt = 1/Float(hz)
            let cat = o.resolvedAppearance
            var m = Motion(companionSeed:64,live:true)
            m.place(at:mouse,o)
            if script {
                m.announce(script:try! ActionScript(steps:[.pose(kind:"sit",duration:1),
                    .pose(kind:"tail",duration:3.8),.wait(seconds:1)]))
            } else if shelf != nil { m.triggerTop(.tail) }
            else { m.play(.tail) }
            var previous: Rig?, seen = false, ended = false, interrupted = false
            var peak: Float = 0, inside: Float = 0, clearance: Float = 10
            var shortest: Float = 10, longest: Float = 0, angle: Float = 0, gaze: Float = 0
            var looks = SIMD2<Float>.zero
            for _ in 0..<(hz*10) {
                m.step(dt,mouse:mouse,bounds:area,options:o,perch:shelf)
                let p = m.pose, act = p.activity.performance
                let rig = Rig(p,options:o)
                defer { previous = rig }
                if act.pursuit == nil && !seen { continue }
                if let old = previous {
                    let speed = simd_distance(rig.projectedTailTip(),old.projectedTailTip())/dt
                    peak = max(peak,speed)
                    if seen && act.pursuit != nil { angle += wrap(p.yaw-old.pose.yaw) }
                }
                guard let t = act.pursuit else { ended = true; break }
                // Exclude the arrival turn from the first shelf approach.
                if !seen && shelf != nil { angle = wrap(p.yaw+Pastime.tail.startingHeading*p.activity.side) }
                seen = true
                if recall && !interrupted && t > 1.55 { m.recall(); interrupted = true }
                looks = simd_max(looks,V2(p.look,-p.look))
                if act.spin <= 0 { continue }
                var length: Float = 0
                for i in 1..<rig.tail.count {
                    let node = rig.tail[i], joint = xyz(node)
                    length += simd_distance(joint,xyz(rig.tail[i-1]))
                    let local = rig.headBasis.transpose*(joint-rig.head)
                    let radii = cat.anatomy.skull+V3(repeating:node.w)
                    clearance = min(clearance,simd_length(local/radii))
                }
                shortest = min(shortest,length)
                longest = max(longest,length)
                if act.spin > 0.9 {
                    let tip = xyz(rig.tail.last!)
                    if (tip.x-rig.hip.x)*p.activity.side < -0.65 { inside += dt }
                    gaze += dt*simd_dot(simd_normalize(tip-rig.head),rig.headBasis*V3(0,0,1))
                }
            }
            let label = "\(cat.tailStyle) \(hz)Hz \(shelf?.taskbar.description ?? "desk") script=\(script) recall=\(recall)"
            expect(ended && interrupted == recall && peak < (script ? 48 : 27),
                   "tail enters and leaves without snapping \(label) speed=\(peak)")
            expect(clearance > 1,"tail outside the head \(label) \(clearance)")
            if !recall {
                expect(abs(abs(angle)/tau-cat.chaseTurns) < 0.035,"whole turns \(label) \(angle/tau)")
            }
            if cat.shortTail {
                expect(longest < 1 && looks.x > 0.28 && looks.y > 0.28,"bobtail checks both shoulders \(label)")
            } else {
                expect(longest-shortest < 0.31 && inside > (recall ? 0.66 : 1.65) && gaze > inside*0.61,
                       "same flank, steady length and gaze \(label) \(shortest)...\(longest), \(inside) \(gaze)")
            }
        }
        // A short final cycle overlaps the sit-down unless the tail
        // waits for the hips. Check the plume itself as well as the yaw.
        let cycles: [(Coat,Float,Float)] = [
            (.opal,0.32,390), (.opal,1.45,390), (.opal,5.3,390),
            (.apricot,1.45,1150), (.apricot,5.3,1150)
        ]
        for shelf: PerchZones? in [nil,task] {
            var plume = Options()
            plume.top.scope = shelf == nil ? .desktopOnly : .topOnly
            for (coat,duration,x) in cycles {
                plume.select(coat)
                plume.coatTail = .long
                let pointer = V2(x,432)
                var cat = Motion(companionSeed:23,live:true)
                cat.place(at:pointer,plume)
                cat.announce(script:try! ActionScript(steps:[.pose(kind:"sit",duration:1),
                    .pose(kind:"tail",duration:duration),.wait(seconds:1)]))
                var previous: V2?, nearest: Float = 10, step: Float = 0, seat: Float = 1
                var chased = false, finished = false
                for _ in 0..<720 {
                    cat.step(1/60,mouse:pointer,bounds:area,options:plume,perch:shelf)
                    guard cat.delivery.age >= 0.92 else { continue }
                    let rig = Rig(cat.pose,options:plume), tip = rig.projectedTailTip()
                    if let previous { step = max(step,simd_distance(tip,previous)) }
                    previous = tip
                    seat = min(seat,cat.pose.sit)
                    for joint in rig.tail {
                        let local = rig.headBasis.transpose*(xyz(joint)-rig.head)
                        let radii = rig.appearance.anatomy.skull+V3(repeating:joint.w)
                        nearest = min(nearest,simd_length(local/radii))
                    }
                    if cat.pose.activity.performance.pursuit != nil { chased = true }
                    if case .wait = cat.delivery.runner.current, cat.delivery.runner.elapsed > 0.25 {
                        finished = true
                        break
                    }
                }
                expect(chased && finished && cat.onTop == (shelf != nil) && nearest > 1 && step < 0.56 &&
                       (duration < 1.45 ? seat > 0.95 : seat < 0.1),
                       "scripted long tail settles clear of the face \(coat) \(duration)s bar=\(cat.onTop) \(nearest) \(step)")
            }
        }
        for coat in Coat.allCases {
            var o = Options()
            o.select(coat)
            var pane = PreviewCycle(options:o,demo:.tail)
            var previous: Rig?, turns: Float = 0, peak: Float = 0
            for i in 0...277 {
                let pose = pane.sample(Float(i)/60,live:true)
                let rig = Rig(pose,options:o)
                if let old = previous {
                    turns += wrap(pose.yaw-old.pose.yaw)/tau
                    peak = max(peak,simd_distance(rig.projectedTailTip(),old.projectedTailTip()))
                }
                previous = rig
            }
            expect(abs(abs(turns)-o.resolvedAppearance.chaseTurns) < 0.02 && peak < 0.4,
                   "settings loop honors natural tail and body type \(coat) \(turns) \(peak)")
        }
        for hz in [30,60,120] {
            var o = Options()
            run(o,hz)
            o.coatTail = .long
            run(o,hz,right:true)
            run(o,hz,shelf:bar)
            run(o,hz,shelf:task,right:true)
            run(o,hz,script:true)
            if hz == 60 { run(o,hz,recall:true) }
            var recipe = CustomCatRecipe()
            recipe.bodyBuild = .chubby
            recipe.legStyle = .short
            recipe.longHair = true
            recipe.tailStyle = .long
            o.activeCustomCat = recipe
            run(o,hz)
            recipe.tailStyle = .short
            o.activeCustomCat = recipe
            run(o,hz)
            run(o,hz,shelf:task,right:true)
            run(o,hz,script:true)
        }
    }

    private static func testInvitations() {
        let area = V4(0,0,1512,982), start = V2(730,462)
        let bar = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                             leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        let task = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        var o = Options()
        o.nature = .curious
        for hz in [30,60,120] {
            let dt = 1/Float(hz)
            for zone in [bar,task] {
                var pet = Motion(companionSeed:64,live:true), mouse = start
                var hit = 0, age: Float = 0, paw: Float = 0
                pet.triggerTop(.boxHide)
                for _ in 0..<hz*14 {
                    if let item = pet.worldActor, item.kind == .box, pet.pose.boxDepth > 0.8 {
                        age += dt
                        let unit = pet.effectiveSize/3.55
                        let lane = max(32,2*unit)*0.86
                        mouse = V2(item.position.x-2.2*cos(5*age)*unit,
                                   zone.taskbar ? zone.barMaxY+12+lane : zone.barMinY-22-lane)
                        precondition(!zone.protects(mouse))
                    }
                    pet.step(dt,mouse:mouse,bounds:area,options:o,perch:zone)
                    hit = max(hit,pet.ambushCount)
                    paw = max(paw,abs(pet.pose.expression.paw))
                }
                expect(hit > 0 && hit < 6 && paw > 0.71 && pet.topStage.scene != .boxHide,
                       "box paw responds beside the system strip, then leaves @\(hz), taskbar \(zone.taskbar)")
            }
            for toy in Invitation.allCases {
                var cat = Motion(companionSeed:12,live:true)
                cat.place(at:start,o)
                cat.together(toy)
                var hits = 0, mouse = start
                for i in 0..<hz*12 {
                    let t = Float(i)*dt
                    if toy == .statue && t > 1.94 && t < 2.29 {
                        mouse += (cat.center-mouse)*damp(3.2,dt)
                    } else if let ball = cat.worldActor, t > 1.57 && t < 1.96 {
                        let sign: Float = ball.position.x > cat.center.x ? 1 : -1
                        mouse = ball.position+V2(sign*(1.21-(t-1.57)*5.76),0)*o.unit
                    }
                    cat.step(dt,mouse:mouse,bounds:area,options:o)
                    hits = max(hits,cat.dailyScene?.statue?.stops ?? cat.dailyScene?.fetch?.passes ?? 0)
                }
                expect(hits == 1 && LifeNote(word:cat.lifeNote).toy == toy,
                       "one deliberate hand motion, one response for \(toy) @\(hz)")
                cat.recall()
                expect(cat.dailyScene == nil && cat.worldActor == nil && cat.extraActor == nil,
                       "recall retires both props for \(toy)")
            }
            for hour in [2,14] {
                var typist = Motion(companionSeed:6,live:true)
                typist.place(at:start,o)
                typist.clock(hour:hour,stamp:503200)
                typist.invite(true)
                var nod: Float = 0, curl: Float = 0, board: Float = 0
                for i in 0..<hz*28 {
                    if i % (hz/5) == 0 { typist.key(caret:start) }
                    typist.step(dt,mouse:start,bounds:area,options:o)
                    if typist.pastime == .keyboard {
                        nod = max(nod,typist.pose.expression.nod)
                        curl = max(curl,typist.pose.activity.loaf)
                        board = max(board,typist.pose.activity.keyboard.reveal)
                    }
                }
                expect(board > 0.95 && (hour == 2 ? nod > 0.43 && curl > 0.9 : nod == 0 && curl == 0),
                       "a long typing streak nods off only at night @\(hour), \(hz)")
            }
            var fisher = Motion(companionSeed:6,live:true)
            fisher.place(at:start,o)
            fisher.lure(.feather)
            let spot = fisher.center+V2(2.61,-0.12)*o.unit
            var duration: Float = 0, strain: Float = 0
            for _ in 0..<hz*6 {
                let cursor = spot+V2(min(2.58,duration*3),0)*o.unit
                fisher.step(dt,mouse:cursor,bounds:area,options:o)
                if fisher.tugging, let feather = fisher.worldActor {
                    duration += dt
                    strain = max(strain,simd_distance(feather.position,cursor)/o.unit)
                }
            }
            expect(duration > 1 && duration < 3 && strain > 1.2,"the feather resists the hand, then releases @\(hz)")
        }
        var cat = Motion(companionSeed:12,live:true)
        cat.place(at:start,o)
        cat.invite(true)
        cat.together(.paper)
        for _ in 0..<110 { cat.step(1/60,mouse:start,bounds:area,options:o) }
        expect(cat.dailyScene?.kind == .paper,"an unused typing invitation does not block an explicit game")
        cat.protectInput(true)
        expect(cat.worldActor == nil && cat.heldPlan == nil,"protected input immediately puts toys away")
        for (speed,allowed) in [(Float(36),true),(36,false),(350,true)] {
            let point = start+V2(1.2,0)*o.unit
            let delta = V2(speed/60,0)*o.unit
            let s = playSpace(start,mouse:point+delta*0.5,step:delta,enabled:allowed)
            expect((s.sweep(at:point,radius:0.69,minimum:3.2) != nil) == (allowed && speed == 36) &&
                    s.brush?.allowed == false,"a flick can kick paper without petting, dragging or teleporting")
        }
    }

    private static func playSpace(_ center: V2, mouse: V2, yaw: Float = 0, step: V2 = .zero,
                                  enabled: Bool = true, nature: Temperament = .curious) -> PlaySpace {
        let u = Options().unit, dt: Float = 1/60
        let brush = Brush(mouse,from:mouse-step,center:center,unit:u,dt:dt,enabled:enabled)
        return PlaySpace(dt:dt,mouse:mouse,center:center,yaw:yaw,low:V2(60,60),high:V2(1450,922),
                         unit:u,brush:brush,nature:nature)
    }

    private static func testDailyStories() {
        let start = V2(591,396), cursor = V2(740,374)
        let base = playSpace(start,mouse:cursor)
        func play(_ kind: Everyday, touch: Bool = false, nature: Temperament = .curious) -> (DailyScene,Float) {
            var story = DailyScene(kind,space:base,hour:14,corner:1)
            var center = start, mouse = cursor
            var yaw: Float = 0, rub: Float = 0
            var sound = false, napping = false, inside = false, released = false
            for frame in 0..<(kind == .sun ? 11000 : 1700) {
                var step = V2.zero
                if touch && !story.responded && frame > 105, let item = story.primary {
                    let previous = mouse
                    mouse = item.position+V2(1.21*cos(story.age*5.3),0)*base.unit
                    step = mouse-previous
                }
                let s = playSpace(center,mouse:mouse,yaw:yaw,step:step,nature:nature)
                let guide = story.advance(s,hour:14)
                let d = guide.goal-center
                center += d*min(1,guide.pace*s.unit*s.dt/max(0.0001,simd_length(d)))
                yaw += wrap(guide.heading-yaw)*damp(10,s.dt)
                if story.cue != nil { sound = true }
                rub = max(rub,story.art.rub)
                napping = napping || story.resting
                if let box = story.primary, let yarn = story.secondary, box.kind == .box && yarn.kind == .yarn {
                    if box.progress > 0.9 && yarn.reveal < 0.02 { inside = true }
                    if inside && yarn.reveal > 0.87 { released = true }
                }
                if story.finished { break }
            }
            expect(story.finished,"\(kind) never needs a click to finish")
            if kind == .gift || kind == .leaf {
                expect(story.responded == touch && (!touch && kind == .leaf || sound),
                       "\(kind) branches only on a real brush")
            }
            if kind == .boxBall { expect(inside && released,"one ball disappears inside a box and rolls back out") }
            if kind == .sun { expect(napping && story.shifts == 2,"the cat follows the patch twice and sleeps between moves") }
            if kind == .cuddle || kind == .paper || kind == .yarn {
                expect(napping,"\(kind) settles with the forgotten toy")
            }
            return (story,rub)
        }
        let ignored = play(.gift)
        let thanked = play(.gift,touch:true)
        expect(ignored.1 == 0 && thanked.1 > 0.93 && thanked.0.age < ignored.0.age,"the cat eats unclaimed fish or rubs in thanks")
        _ = play(.leaf)
        _ = play(.leaf,touch:true)
        for kind in [Everyday.sun,.boxBall,.cuddle,.paper,.yarn,.statue] { _ = play(kind) }
        let close = play(.greet,nature:.close), shy = play(.greet,nature:.reserved)
        expect(close.1 > shy.1 && close.0.age < shy.0.age,"the same reunion preserves each cat's temperament")

        var sun = DailyScene(.sun,space:base,hour:14,corner:1)
        for _ in 0..<36 { _ = sun.advance(base,hour:14) }
        let spot = sun.primary!
        var brightness = spot.reveal
        for _ in 0..<90 where !sun.finished {
            _ = sun.advance(playSpace(start,mouse:spot.position),hour:14)
            precondition(sun.primary!.reveal <= brightness && simd_distance(sun.primary!.position,spot.position) < 1)
            brightness = sun.primary!.reveal
        }
        expect(sun.finished && brightness == 0,"a hand entering a new sun patch fades it in place without flashing")
    }

    private static func testLifeNotes() {
        let b = V4(0,0,1512,982), mouse = V2(742,441)
        let space = playSpace(V2(690,372),mouse:mouse)
        func run(_ day: inout CatDay, _ now: Float, canPlay: Bool = true, auto: Bool = true) {
            _ = day.advance(space,now:now,hour:14,bounds:b,canStart:true,
                            canPlay:canPlay,automatic:auto,yielding:false)
        }
        for invalid: UInt32 in [0,0xffffffff,0x40000081,0x40000014,0x60000020] {
            expect(LifeNote(word:invalid) == LifeNote(),"ignore unknown, reserved and damaged life data")
        }
        var day = CatDay(seed:45)
        day.restore(0,for:"official-0",stamp:500000,now:0)
        day.rest(at:2,center:V2(1282,704),bounds:b,asleep:true)
        day.rest(at:9,center:V2(1282,704),bounds:b,asleep:true)
        day.played(.pass,now:17)
        day.played(.pass,now:22)
        let word = day.note.word
        expect(word == (0x40000000 | (500000 << 8) | 32 | 16 | 2) && LifeNote(word:word) == day.note,
               "one stable word stores corner, play, yarn and UTC hour")
        run(&day,94)
        expect(day.scene?.kind == .yarn,"repeated play earns an invitation during the same session")
        day.cancel(now:97)
        run(&day,98)
        expect(!day.occupied && day.note.word == word,"recall clears an invitation but preserves a shared experience")
        for (gap,kind) in [(-5,nil),(1,nil),(4,Everyday.cuddle),(53,.cuddle),(74,.greet),(360,nil)] {
            var next = CatDay(seed:18)
            next.restore(word,for:"official-0",stamp:500000+gap,now:0)
            run(&next,2)
            expect(next.scene?.kind == kind,"time gap \(gap) has the right reunion, including a backward clock")
            if kind == .cuddle {
                for i in 0..<60 { run(&next,2+Float(i)/60) }
                expect(!next.note.yarn && next.note.toy == .pass,"only one overnight cuddle per shared ball")
            }
            next.restore(0,for:"custom-2",stamp:500000+gap,now:5)
            expect(next.note.corner == 0 && next.note.toy == nil && !next.occupied,"changing cats isolates memory")
        }
        var early = CatDay(seed:77)
        early.request(.paper,now:0)
        early.restore(word,for:"official-0",stamp:500024,now:0)
        run(&early,0)
        expect(early.scene?.kind == .paper,"the first clock sync respects an explicit startup request")
        var quiet = CatDay(seed:77)
        quiet.restore(word,for:"custom-3",stamp:500024,now:0)
        run(&quiet,95,canPlay:false)
        expect(!quiet.occupied,"quiet mode suppresses unsolicited reunions")
        quiet.request(.paper,now:97)
        run(&quiet,97,canPlay:false)
        expect(quiet.scene?.kind == .paper && !quiet.note.yarn,"a directed invitation still works in quiet mode")
        quiet.interrupt(now:101,work:false)
        var chained = quiet
        chained.afterWork(now:108,busy:false,bounds:b,unit:space.unit,dt:7)
        chained.interrupt(now:108,work:true)
        chained.interrupt(now:800,work:true)
        expect(chained.intent?.expires == 1901,"chained interruptions never extend the original 30 minute budget")
        var expired = quiet
        expired.afterWork(now:124,busy:false,bounds:b,unit:space.unit)
        expect(expired.intent == nil && expired.parked == nil,"short interruptions expire")
        quiet.afterWork(now:108,busy:false,bounds:b,unit:space.unit)
        run(&quiet,109,canPlay:false)
        expect(quiet.scene?.kind == .paper,"a short interruption resumes the previous game")
        quiet.interrupt(now:110,work:false)
        run(&quiet,113,canPlay:false)
        expect(!quiet.occupied && quiet.intent == nil,"typing twice does not renew the same unfinished invitation")
        quiet.request(.pass,now:115)
        run(&quiet,115,canPlay:false)
        quiet.interrupt(now:116,work:true)
        expect(quiet.intent?.working == true && quiet.parked != nil,"a fresh request has its own recovery")
        for (time,bounds,size) in [(Float(1917),b,space.unit),(119,b,space.unit+1),(119,b+V4(0,0,120,0),space.unit)] {
            var held = quiet
            held.afterWork(now:time,busy:true,bounds:bounds,unit:size)
            expect(held.intent == nil && held.parked == nil,"expired or relocated props cannot return")
        }
    }

    private static func testPlayHandoffs() {
        let area = V4(0,0,1512,982), mouse = V2(730,452), o = Options()
        let bar = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        var cat = Motion(companionSeed:64,live:true)
        func advance(_ frames: Int) {
            for _ in 0..<frames { cat.step(1/60,mouse:mouse,bounds:area,options:o,perch:bar) }
        }
        for invitation in Invitation.allCases {
            cat = Motion(companionSeed:64,live:true)
            cat.place(at:mouse,o)
            cat.together(invitation)
            cat.putToysAway()
            advance(10)
            expect(cat.dailyScene == nil && !cat.independent,"withdraw a queued invitation \(invitation)")
            cat.together(invitation)
            advance(100)
            let note = cat.lifeNote
            var stopped = cat
            stopped.putToysAway()
            for _ in 0..<45 { stopped.step(1/60,mouse:mouse,bounds:area,options:o,perch:bar) }
            expect(cat.dailyScene?.kind == Everyday(invitation) && stopped.dailyScene == nil &&
                   stopped.worldActor == nil && stopped.extraActor == nil && stopped.lifeNote == note,
                   "put toys away closes the game and preserves the shared experience \(invitation)")
            cat.setPresence(AgentPresence(state:.working,source:"Test",ttl:4))
            advance(75)
            expect(cat.heldPlan?.kind == Everyday(invitation),"a toy can wait behind work \(invitation)")
            cat.putToysAway()
            expect(cat.heldPlan == nil && cat.extraActor == nil && cat.delivery.active,
                   "put toys away clears the suspended invitation and leaves the work panel alone")
            advance(240)
            expect(cat.dailyScene == nil && cat.worldActor == nil,"an explicitly withdrawn toy stays away after work")
        }
        cat = Motion(companionSeed:64,live:true)
        var guest = o
        guest.select(.ginkgo)
        cat.place(at:mouse,o)
        _ = cat.visit(guest,resident:o)
        advance(90)
        cat.putToysAway()
        advance(30)
        expect(cat.guestFrame != nil,"put toys away does not send a visitor home")
        cat = Motion(companionSeed:64,live:true)
        cat.place(at:mouse,o)
        cat.recall()
        advance(90)
        cat.together(.pass)
        advance(15)
        expect(cat.dailyScene?.kind == .yarn,"the return-to-pointer timer cannot swallow a new invitation")
        cat.triggerTop(.tail)
        cat.together(.paper)
        advance(40)
        expect(!cat.onTop && cat.dailyScene?.kind == .paper,"last menu action wins even within one frame")
        cat.lure(nil)
        advance(40)
        expect(cat.dailyScene?.kind == .paper,"putting a wand away leaves an unrelated game alone")
        cat.key(caret:mouse)
        advance(8)
        let ball = cat.extraActor?.position
        var changed = cat
        changed.enterDisplay(at:mouse,mouse:mouse)
        expect(ball != nil && changed.heldPlan == nil && changed.extraActor == nil,
               "equally sized adjacent displays do not share parked coordinates")
        cat.setPresence(AgentPresence(state:.working,source:"Codex",ttl:32))
        advance(60*24)
        expect(cat.heldPlan?.working == true && cat.extraActor?.position == ball,
               "a short interruption followed by work keeps the original toy")
        advance(60*10)
        expect(cat.dailyScene?.kind == .paper && cat.extraActor == nil,"resume exactly one game after work")
        cat.announce(.alert)
        advance(65)
        cat.together(.pass)
        cat.together(.statue)
        advance(5)
        expect(cat.delivery.active && cat.dailyScene == nil && cat.extraActor == nil,
               "a reminder holds the stage while a new request replaces the old one")
        advance(60*4)
        expect(!cat.delivery.active && cat.dailyScene?.kind == .statue,"play the latest request after the reminder")
        cat.triggerTop(.tail)
        advance(64)
        expect(cat.onTop && cat.dailyScene == nil && cat.extraActor == nil,"going up retires desktop play")
        cat.together(.pass)
        advance(90)
        expect(!cat.onTop && cat.dailyScene?.kind == .yarn,"a live shelf yields to a desktop invitation")

        for lure in Lure.allCases {
            cat = Motion(companionSeed:64,live:true)
            cat.place(at:mouse,o)
            cat.triggerTop(.tail)
            advance(110)
            expect(cat.onTop,"start the chase on the taskbar")
            cat.lure(.laser)
            cat.lure(lure)
            advance(18)
            let kind: WorldActorKind = lure == .laser ? .laser : lure == .feather ? .feather : .fish
            expect(!cat.onTop && cat.currentLure == lure && cat.worldActor?.kind == kind,
                   "the latest pointer toy survives the trip off the shelf \(lure)")

            cat = Motion(companionSeed:64,live:true)
            cat.place(at:mouse,o)
            cat.together(.paper)
            advance(80)
            for _ in 0..<6 { cat.key(caret:mouse); advance(7) }
            advance(44)
            expect(cat.heldPlan?.kind == .paper,"typing parks the paper before choosing \(lure)")
            var typing = cat
            cat.lure(lure)
            advance(75)
            expect(cat.currentLure == lure && cat.worldActor?.kind == kind && cat.heldPlan == nil,
                   "choosing \(lure) after typing replaces the parked paper")
            cat.key(caret:mouse)
            advance(115)
            expect(cat.currentLure == nil && cat.worldActor == nil && cat.heldPlan == nil,
                   "fresh input ends \(lure) without replaying the old invitation")
            typing.protectInput(true)
            typing.lure(lure)
            expect(typing.currentLure == nil && typing.heldPlan == nil,
                   "the toy menu cannot override protected input \(lure)")
        }
        cat = Motion(companionSeed:64,live:true)
        cat.lure(.feather)
        advance(10)
        expect(cat.worldActor?.kind == .feather,"a toy chosen before the first frame survives placement")
        cat.triggerTop(.tail)
        advance(60)
        cat.lure(.laser)
        cat.lure(nil)
        advance(15)
        expect(!cat.onTop && cat.currentLure == nil && cat.worldActor == nil,"putting a toy away cancels it before landing")

        cat = Motion(companionSeed:64,live:true)
        cat.place(at:mouse,o)
        cat.play(.tail)
        cat.triggerTop(.boxHide)
        advance(30)
        var desktop = o
        desktop.top.scope = .desktopOnly
        for _ in 0..<45 { cat.step(1/60,mouse:mouse,bounds:area,options:desktop,perch:bar) }
        expect(!cat.onTop && cat.pastime == nil,"returning from the taskbar does not revive an older pending trick")
        cat.triggerTop(.topSleep)
        advance(100)
        cat.triggerTop(.tail)
        cat.followingMessage = true
        cat.announce(.alert)
        advance(430)
        expect(!cat.onTop && !cat.delivery.active && cat.topStage.requested,
               "a following card keeps a queued game off the bar even after its animation")
        cat.followingMessage = false
        advance(60)
        expect(cat.onTop && cat.topStage.scene == .tail,"dismiss the card to play the queued bar game")
        cat.recall()
        advance(30)
        cat.triggerTop(.tail)
        cat.protectInput(true)
        cat.play(.box)
        cat.triggerTop(.boxHide)
        advance(70)
        expect(cat.pose.coverEyes > 0.9 && !cat.onTop,"protected input cancels an unstarted trick and blocks new ones")
        cat.protectInput(false)
        advance(70)
        expect(!cat.onTop && cat.pastime == nil,"no delayed trick when protected input ends")
        for target in 0..<3 {
            cat = Motion(companionSeed:64,live:true)
            cat.place(at:mouse,o)
            cat.setPresence(AgentPresence(state:.working,source:"Test",ttl:4))
            advance(45)
            if target == 0 { cat.triggerTop(.tail) }
            else if target == 1 { cat.play(.tail) }
            else { cat.lure(.feather) }
            advance(95)
            expect(!cat.onTop && cat.delivery.active && cat.pose.activity.workPanel.reveal > 0.9,
                   "a pending game never moves the work panel onto the shelf")
            advance(140)
            let played = target == 0 ? cat.onTop && cat.topStage.scene == .tail :
                target == 1 ? cat.pastime == .tail : cat.worldActor?.kind == .feather
            expect(!cat.delivery.active && played,"only the selected game starts after the panel retires \(target)")
        }
    }

    private static func testTaskReturn() {
        let area = V4(0,0,1512,982), mouse = V2(730,462)
        var o = Options()
        o.workmateMode = .partner
        var cat = Motion(companionSeed:8,live:true)
        cat.place(at:mouse,o)
        cat.together(.pass)
        func advance(_ frames: Int) {
            for _ in 0..<frames { cat.step(1/60,mouse:mouse,bounds:area,options:o) }
        }
        advance(110)
        let position = cat.worldActor?.position
        let rotation = cat.worldActor?.phase
        cat.setPresence(AgentPresence(state:.working,source:"Codex",ttl:210,taskID:"tests"))
        advance(250)
        expect(position != nil && cat.heldPlan?.working == true && cat.extraActor?.position == position &&
               cat.worldActor == nil && cat.pose.activity.workPanel.reveal > 0.92,
               "a running job pauses the game and leaves one quiet ball")
        if let position {
            let away = position+V2(5,0)*o.unit
            var busy = cat
            func linger(_ frames: Int, at point: V2) {
                for _ in 0..<frames { busy.step(1/60,mouse:point,bounds:area,options:o) }
            }
            linger(60,at:away)
            expect(busy.extraActor?.opacity == 0.52 && busy.extraActor?.phase == rotation,
                   "parked yarn keeps its angle and is visible away from work")
            linger(30,at:position)
            expect(busy.extraActor?.opacity == 0,"parked yarn clears the pointer")
            linger(60,at:away)
            busy.key(caret:position)
            linger(30,at:away)
            expect(busy.extraActor?.opacity == 0,"parked yarn also clears the text caret")
            busy.endInput()
            linger(780,at:away)
            expect(abs((busy.extraActor?.opacity ?? 0)-0.22) < 0.005 && busy.extraActor?.position == position,
                   "a long job leaves a dim toy at the same spot")
            busy.setPresence(AgentPresence())
            for _ in 0..<90 where busy.worldActor == nil { linger(1,at:away) }
            expect(busy.worldActor?.position == position && busy.worldActor?.phase == rotation &&
                   busy.worldActor?.reveal == 1 && abs((busy.worldActor?.opacity ?? 0)-0.22) < 0.02,
                   "picking up the same toy never flashes out or resets the yarn")
        }
        var delayed = cat
        delayed.step(1801,mouse:mouse,bounds:area,options:o)
        expect(delayed.heldPlan == nil && delayed.extraActor == nil,"long frame gaps age a parked toy without replaying the movements")
        var cancelled = cat
        cancelled.recall()
        expect(cancelled.extraActor == nil && cancelled.heldPlan == nil,"manual recall cancels the return plan")
        cat.setPresence(AgentPresence())
        advance(85)
        expect(cat.heldPlan == nil && cat.dailyScene?.kind == .yarn && cat.extraActor == nil,
               "return to one ball, without a duplicate after work")
        var delivery = Delivery()
        delivery.state = .working
        var pose = Pose(), cue: Cue?
        delivery.perform(181.25,center:mouse,unit:o.unit,pose:&pose,cue:&cue)
        delivery.perform(1/60,center:mouse,unit:o.unit,pose:&pose,cue:&cue)
        expect(pose.expression.nod > 0.2 && pose.activity.workPanel.reveal > 0.92,"a long task keeps its screen while nodding")
        for mode in WorkmateMode.allCases {
            delivery = Delivery()
            delivery.state = .error
            delivery.workmateMode = mode
            for _ in 0..<110 {
                pose = Pose()
                delivery.prepare(1/60)
                delivery.perform(1/60,center:mouse,unit:o.unit,pose:&pose,cue:&cue)
            }
            expect((delivery.actor?.kind == .bug) == (mode != .clean) &&
                   (pose.expression.reach > 0.47) == (mode != .clean),"a bug only visits with helpers enabled")
            if let bug = delivery.actor {
                let paw = Rig(pose,options:o).projectedToe(1)
                expect(pose.fall == 0 && simd_distance(paw,(bug.position-mouse)/o.unit) < 0.19,
                       "keep the bug under the paw instead of tumbling through the catch")
                var overlap = false, tumbled = false
                for _ in 0..<250 {
                    pose = Pose()
                    delivery.prepare(1/60)
                    delivery.perform(1/60,center:mouse,unit:o.unit,pose:&pose,cue:&cue)
                    if pose.fall > 0 {
                        tumbled = true
                        if delivery.actor != nil { overlap = true }
                    }
                }
                expect(tumbled && !overlap,"the later dazed reaction only follows the catch")
            }
        }
    }

    private static func testGuests() {
        for (hz,width,size,host,friend) in [(30,1440,56,9,11),(60,1440,86,0,5),(120,1100,184,5,4)] {
            var o = Options(size:Float(size),coatIndex:host)
            if hz == 120 { o.habits.mode = .roam }
            var guest = o
            guest.select(Coat(rawValue:friend)!)
            var cat = Motion(companionSeed:6,live:true)
            let area = V4(0,0,Float(width),900), dt = 1/Float(hz)
            let mouse = V2(Float(width)*0.63,443)
            cat.place(at:mouse,o)
            expect(!cat.visit(o,resident:o) && cat.visit(guest,resident:o),"a visit needs a distinct guest @\(hz)")
            var parts = Set<GuestVisit.Part>(), minGap: Float = 200, biggest: Float = 0
            var nap = false, playing = false, previous: V2?
            for _ in 0..<hz*57 {
                cat.step(dt,mouse:mouse,bounds:area,options:o)
                if let part = cat.visitPart { parts.insert(part) }
                if let frame = cat.guestFrame {
                    minGap = min(minGap,simd_distance(frame.center,cat.center)/o.unit)
                    if let previous { biggest = max(biggest,simd_distance(previous,frame.center)/o.unit) }
                    previous = frame.center
                    if frame.pose.sleep > 0.99 && cat.pose.sleep > 0.99 && cat.fps <= 18 { nap = true }
                    if cat.visitPart == .rally && cat.worldActor?.kind == .yarn { playing = true }
                }
            }
            expect(Set(GuestVisit.Part.allCases.filter { $0 != .goodbye }) == parts && playing && nap,
                   "hello, one shared ball, chase, wash and a low-rate nap @\(hz)")
            expect(minGap > 2.28 && biggest < 0.86,"separate bodies, no guest teleport @\(hz)")
            cat.step(240,mouse:mouse,bounds:area,options:o)
            expect(cat.visitPart == .goodbye,"a visit ends with a goodbye despite long frames")
            cat.step(3.2,mouse:mouse,bounds:area,options:o)
            expect(cat.guestID == nil && cat.guestFrame == nil && cat.worldActor == nil,
                   "a visit really ends at five minutes")
        }

        let area = V4(0,0,1512,982), mouse = V2(730,462), o = Options()
        var cat = Motion(companionSeed:11,live:true)
        cat.place(at:mouse,o)
        var guest = o
        guest.activeCustomCat = CustomCatRecipe(name:"豆沙",pattern:.tabby,hat:.orange)
        expect(cat.visit(guest,resident:o),"a decoded recipe can visit without replacing the resident")
        var point = mouse
        for i in 0..<60*14 {
            if let item = cat.worldActor, item.kind == .yarn, cat.visitReturns == 0 {
                point = item.position+V2(1.16*cos(Float(i)/9),0)*o.unit
            }
            cat.step(1/60,mouse:point,bounds:area,options:o)
        }
        expect(cat.visitReturns == 1 && cat.guestFrame?.options.appearanceIdentity == guest.appearanceIdentity,
               "a visitor accepts a genuine shared pass")
        let frozen = cat.guestFrame!.center
        var branch = cat
        for _ in 0..<282 { branch.step(1/60,mouse:mouse,bounds:area,options:o) }
        expect(cat.guestFrame!.center == frozen && branch.guestFrame!.center != frozen,
               "branched simulations own their guest solver")
        branch.recall()
        expect(branch.guestID == nil && cat.guestID != nil,"a recall only retires its own guest")
        branch = cat
        let part = cat.visitPart
        branch.key(caret:mouse)
        branch.step(1/60,mouse:mouse,bounds:area,options:o)
        expect(part == .rally && branch.visitPart == part && branch.guestFrame != nil,
               "one key is not a new greeting or a typing streak")
        for _ in 0..<3 { branch.key(caret:mouse); branch.step(1/60,mouse:mouse,bounds:area,options:o) }
        expect(branch.guestFrame == nil && branch.guestID != nil && branch.worldActor == nil,
               "typing pauses both the guest and the shared ball")
        branch = cat
        branch.setPresence(AgentPresence(state:.working,source:"Claude",ttl:60))
        branch.step(1/60,mouse:mouse,bounds:area,options:o)
        expect(branch.guestFrame == nil && branch.guestID != nil,"a job pauses the visit")
        branch.setPresence(AgentPresence())
        for _ in 0..<150 { branch.step(1/60,mouse:mouse,bounds:area,options:o) }
        expect(branch.guestFrame != nil && branch.visitPart == part,"a short job returns to the same friend and game")
        branch.protectInput(true)
        expect(branch.guestID == nil && !branch.visit(guest,resident:o),"no visits while covering the eyes")
        branch = cat
        branch.step(1/60,mouse:mouse,bounds:area,options:guest)
        expect(branch.guestID == nil,"changing the resident ends a visit")
        var bar = o
        bar.top.scope = .topOnly
        cat.step(1/60,mouse:mouse,bounds:area,options:bar)
        expect(cat.guestID == nil && !cat.visit(guest,resident:bar),"a desktop visit never occupies the system strip")
    }
}
