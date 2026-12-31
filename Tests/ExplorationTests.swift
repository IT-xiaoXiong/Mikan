import Foundation
import simd

extension Checks {
    static func testGaitAndLessons() throws {
        var o = Options(size:84)
        let area = V4(0,0,1512,982), mouse = V2(500,480)
        let loaded = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(o))
        expect(loaded.chaseSpeed == .brisk && loaded.stepSize == .open,"updated defaults do not need new keys")
        var times = [ChaseSpeed:Float](), cycles = [StepSize:Float]()
        for speed in ChaseSpeed.allCases {
            var duration: Float = 0
            for stride in StepSize.allCases {
                o.chaseSpeed = speed
                o.stepSize = stride
                let data = try JSONEncoder().encode(o)
                let decoded = try JSONDecoder().decode(Options.self,from:data)
                precondition(decoded == o)
                var m = Motion(companionSeed:11)
                for _ in 0..<120 { m.step(1/60,mouse:V2(30,40),bounds:area,options:o) }
                var wraps: Float = 0, peak: Float = 0
                var frames = 0, plants = 0
                // Keep this segment below the top control band, whose
                // deliberately larger stand-off is covered by testHover.
                let target = V2(1380,826)
                for frame in 0..<360 {
                    let before = m.pose, last = m.center
                    m.step(1/60,mouse:target,bounds:area,options:o)
                    peak = max(peak,simd_distance(last,m.center)*60)
                    if m.pose.run > 0.95 && m.pose.walk > 0.90 {
                        let diff = m.pose.phase-before.phase
                        wraps += diff < 0 ? diff+1 : diff
                        frames += 1
                        plants += m.pose.gallop.legs.filter { $0.influence == 1 }.count
                    }
                    if simd_distance(m.center,target) < 4*o.unit {
                        duration = Float(frame)/60
                        break
                    }
                }
                print("gait",speed,stride, duration,peak,"cap",o.topSpeed,frames,plants,wraps)
                expect(duration>1.67 && duration<4 && peak<=o.topSpeed+0.05 && peak>o.topSpeed*0.94 &&
                       frames>83 && plants>16,"sprint cap and contacts \(speed) / \(stride)")
                if stride == .open { times[speed] = duration }
                if speed == .brisk { cycles[stride] = wraps*60/Float(frames) }
            }
        }
        // Traversal time and cadence are independent controls.
        expect(times[.classic]!>times[.brisk]! && times[.brisk]!>times[.swift]! &&
               cycles[.compact]!>cycles[.open]! && cycles[.open]!>cycles[.long]!,
               "higher speed cuts travel time, larger strides reduce cycles per second")
        for size: Float in [56,86,184] {
            o.size=size
            o.habits.mode = .quiet
            o.habits.independent = false
            for lesson in PlayLesson.allCases {
                var player = LessonPlayer(), seen=false, marker=false
                for frame in 0..<90 {
                    let t=Float(frame)/30
                    let p=player.sample(lesson,time:t,options:o)
                    let indicator=p.visibleClearance
                    if indicator.w < -0.9 {
                        marker=true
                        if lesson == .stroke && t < 1.38 {
                            let rig=Rig(p,coat:o.coat)
                            let head=project3D(rig.worldPt(rig.head))
                            precondition(abs(head.x-indicator.x)<0.78 && indicator.y>head.y,
                                         "stroke should run over the forehead")
                        }
                    }
                    if lesson == .patience {
                        if player.breakPart == .protest && p.activity.performance.sulk>0.94 { seen=true }
                    } else if lesson == .ambush || lesson == .statue || lesson == .paper {
                        if player.responded && (lesson != .ambush || player.result == .box) { seen=true }
                    } else if let target=lesson.action, player.result == target { seen=true }
                    precondition(p.dazed==0)
                }
                expect(seen && marker,"real recognizer in \(lesson) lesson / \(Int(size)) pt")
            }
        }
        for hz in [30,60,120] {
            let dt=1/Float(hz)
            for role in [PointerRole.arrow,.hand,.text] {
                var c=Motion(companionSeed:11)
                let opt=Options()
                for _ in 0..<hz*4 {c.step(dt,mouse:mouse,bounds:area,options:opt)}
                c.context.pointer=role
                let center=c.center
                for frame in 0..<(hz/10) {
                    let position = center + V2(Float(frame)*14-18,7)
                    c.step(dt,mouse:position,bounds:area,options:opt)
                    precondition(c.pose.opacity==1 && c.pose.visibleClearance.w==0)
                }
                if role == .text { continue }
                for button in 0..<3 {
                    var m=c
                    m.button(button,down:true,at:center)
                    var tapped=false
                    for f in 0..<(hz*4/10) {
                        if f == hz/12 { m.button(button,down:false,at:center) }
                        m.step(dt,mouse:center,bounds:area,options:opt)
                        precondition(m.pose.visibleClearance.w==0 && m.pose.opacity==1)
                        tapped = tapped || max(m.pose.left,m.pose.right,m.pose.hop) > 0.36
                    }
                    precondition(tapped)
                }
            }
            expect(true,"fly-bys and left, right or middle taps stay opaque @\(hz)")
        }
    }

    static func testFinds() {
        let area=V4(-1512,40,0,1022), mouse=V2(-853,552), dt: Float = 1/60
        for size: Float in [56,86,184] {
            let o=Options(size:size,coatIndex:5)
            for action in Pastime.finds {
                var cat=Motion(companionSeed:47)
                for _ in 0..<120 { cat.step(dt,mouse:mouse,bounds:area,options:o) }
                cat.play(action)
                var began=false, gone=false, arrived=false, bat=false, wall=false, back=false
                var chew=0, scratch=0, lick=0, lastTongue: Float = 0, remaining: Float = 1
                var origin: V2?
                // A small cat can take almost 4 s to cross this display.
                // The tray still has to be gone by the original deadline.
                let laps = action == .litter ? Int(6*60*(area.z-area.x)/o.topSpeed) : 0
                for frame in 0..<(1750+laps) {
                    if frame == 1750 { precondition(began && arrived && cat.worldActor == nil) }
                    cat.cue=nil
                    cat.step(dt,mouse:mouse,bounds:area,options:o)
                    let act=cat.pose.activity
                    guard let item=cat.worldActor else {
                        if began && !cat.independent { gone=true; break }
                        continue
                    }
                    if !began { origin=item.position; began=true }
                    if action == .birdHunt, let origin {
                        if item.peck == nil && simd_distance(origin,item.position)>2.3*o.unit &&
                           simd_distance(cat.center,origin)<1.9*o.unit { arrived=true }
                    } else if item.reveal>0 && item.position == origin && simd_distance(cat.center,item.position)<2.35*o.unit {
                        arrived=true
                    }
                    precondition(item.position.x>=area.x && item.position.x<=area.z &&
                        item.position.y>=area.y && item.position.y<=area.w,"object left the monitor")
                    if action == .meal || action == .drink {
                        precondition(item.position==origin && item.progress<=remaining+0.0001)
                        remaining=item.progress
                        if cat.cue == .munch { chew+=1 }
                        if lastTongue<0.5 && act.performance.tongue>=0.5 { lick+=1 }
                        lastTongue=act.performance.tongue
                    }
                    if action == .litter && cat.cue == .scratch { scratch+=1 }
                    if action == .yarn {
                        if act.performance.bat>0.92 {bat=true}
                        if !bat {precondition(item.position==origin)}
                        let gap=min(area.z-item.position.x,item.position.x-area.x)/o.unit
                        if gap<1.17 && bat {wall=true}
                        if item.velocity.x*item.facing<0 {
                            precondition(wall)
                            back=true
                        }
                        precondition(act.call==0 || back)
                    }
                }
                expect(began && arrived && gone,"reach and clean up \(action) at \(Int(size)) pt")
                switch action {
                case .yarn: expect(bat && wall && back,"strike, reach display edge, rebound")
                case .meal: expect(chew==6 && remaining==0,"six bites empty one bowl")
                case .drink: expect(lick>=10 && remaining<0.4 && chew==0,"drink with a separate lapping rhythm")
                case .litter: expect(scratch>=6,"dig on both sides of the pause")
                default: break
                }
            }
        }
        var surprised=false, caught=false
        for seed: UInt64 in 1...16 {
            let o=Options()
            var m=Motion(companionSeed:seed)
            m.step(dt,mouse:mouse,bounds:area,options:o)
            m.play(.yarn)
            var calls=0, chew=false, bounced=false, landed=false, apex=false
            var liftOff: V2?
            var frames=0
            for _ in 0..<720 {
                m.cue=nil
                m.step(1/30,mouse:mouse,bounds:area,options:o)
                let act=m.pose.activity.performance
                if let item=m.worldActor, item.velocity.x*item.facing<0 { bounced=true }
                if act.startle>0 {
                    precondition(bounced && !landed && calls==0)
                    if liftOff==nil { liftOff=m.center }
                    precondition(simd_distance(liftOff!,m.center)<0.10*o.unit,"sliding during startled jump")
                    frames+=1
                    if act.startle>0.98 {
                        let rig=Rig(m.pose,coat:o.coat)
                        precondition(rig.limbs.allSatisfy { rig.worldPt($0.toe).y>1.7 })
                        apex=true
                    }
                }
                if act.land>0.95 && act.startle==0 && apex {landed=true}
                if m.cue == .yowl {
                    precondition(landed)
                    calls+=1
                }
                if m.pose.activity.chew>0.65 {chew=true}
                if !m.independent {break}
            }
            precondition(bounced)
            if liftOff != nil {
                precondition((14...15).contains(frames) && landed && calls==1 && chew)
                surprised=true
            } else {
                precondition(calls==0 && !chew)
                caught=true
            }
        }
        expect(surprised && caught,"yarn rebounds before a catch or a stationary four-paw jump, landing and single yowl")
        var preview=ActivityPreview()
        let pose=preview.sample(.yarn,time:4.59)
        for coat in Coat.allCases {
            let rig=Rig(pose,coat:coat)
            precondition(pose.activity.performance.startle>0.99)
            for side: Float in [-1,1] {
                let ear=rig.head+rig.headBasis*V3(0.68*side,1.06,0.05)
                precondition(project3D(rig.worldPt(ear)).y<3.2)
            }
        }
        let ordinary=preview.sample(.puff,time:0.51)
        expect(ordinary.activity.performance.startle==0 && ordinary.activity.spring>0.8,
               "preview fits the ears at the apex and keeps the ordinary puff separate")
    }

    static func testRoamSleep() {
        var plan = RoamSleep(seed:45)
        var draws = [0,0,0]
        for i in 0..<1000 {
            let now = Float(i)*600
            plan.reset(at:now)
            plan.plan(at:now+290,delay:300)
            precondition(plan.started == nil)
            plan.plan(at:now+300,delay:300)
            let d = plan.duration
            precondition((20...45).contains(d) || (60...300).contains(d))
            draws[d<60 ? 0 : d<180 ? 1 : 2] += 1
            plan.plan(at:now+301,delay:10)
            precondition(plan.duration == d && plan.started == now+300)
        }
        expect((625...775).contains(draws[0]) && (175...325).contains(draws[1]) && (20...80).contains(draws[2]),
               "three lengths, one draw per nap, respect a long idle preference")

        let bounds=V4(0,0,1512,982), point=V2(620,490)
        var o=Options(size:84)
        o.habits.mode = .roam
        var cat=Motion(companionSeed:11)
        for _ in 0..<2400 {
            cat.step(0.1,mouse:point,bounds:bounds,options:o)
            if cat.pose.sleep>0.999 { break }
        }
        expect(cat.restingInRoam && cat.pose.sleep>0.999 && cat.fps==12 && !cat.independent,
               "roam goes to sleep at low power without blocking near clicks")
        let other = cat.center.x<756 ? V2(1400,300) : V2(50,300)
        let menu = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:nil,
                              leftZone:V4(0,950,756,982),trayZone:V4(756,950,1512,982))
        var nap=cat, turn=false, stretch=false, resumed=false
        for i in 0..<3900 {
            if i<160 && i%4==0 { nap.key(caret:other) }
            if i==60 {
                nap.button(0,down:true,at:other)
                nap.button(0,down:false,at:other)
                nap.scroll(8,enabled:true)
            }
            nap.step(1/12,mouse:other,bounds:bounds,options:o,perch:menu)
            if i<238 {
                precondition(nap.detached && nap.restingInRoam && nap.pose.sleep>0.999 && nap.fps==12 &&
                             !nap.onTop && nap.pastime==nil && nap.worldActor==nil)
            }
            turn = turn || nap.pose.sprawl>0.94
            stretch = stretch || nap.pose.stretch>0.5
            if stretch && (nap.pastime != nil || !nap.detached || nap.independent) { resumed=true;break }
        }
        expect(turn && stretch && resumed,"distant typing, scroll and walks past a sleeper leave time to roll over and wake naturally")
        for event in 0..<8 {
            var m=cat, options=o
            switch event {
            case 0: m.button(0,down:true,at:m.center);m.button(0,down:false,at:m.center)
            case 1: m.recall()
            case 2: m.play(.wash)
            case 3: m.announce(.alert)
            case 4: m.protectInput(true)
            case 5: m.invite(true)
            case 6: options.habits.mode = .follow
            default: m.lure(.laser)
            }
            for i in 0..<25 {
                if event==5 && i%5==0 { m.key(caret:other) }
                m.step(1/30,mouse:other,bounds:bounds,options:options)
            }
            expect(!m.restingInRoam && m.pose.sleep<0.05,"direct wake-up event \(event)")
        }
    }

    static func testModeMix() {
        testRoamSleep()
        let screen = V4(0,0,1512,982), base = V2(620,490)
        for seed: UInt64 in [11,37,88] {
            for mode in Company.allCases {
                var o=Options(size:84)
                o.habits.mode = mode
                var pet=Motion(companionSeed:seed)
                var visits=0, away=0, run=0, walk=0, sleeps=0, games=0
                var items=[Pastime](), previous: Pastime?
                var lo=V2(1512,982), hi=V2.zero, last=V2.zero
                var longest=0, began=0
                var detached = mode != .follow
                // Keep twelve minutes of exploration under test, excluding
                // intentional naps only. A stuck sleep must fail as well.
                var i=0, slept=0
                while i<7200 {
                    let t=Float(i)*0.1
                    let mouse=seed==88 ? base+V2(sin(t*1.2)*380,sin(t*2)*120) : base
                    pet.step(0.1,mouse:mouse,bounds:screen,options:o)
                    if pet.pose.sleep>0.96 {sleeps+=1}
                    if mode == .roam && pet.restingInRoam {
                        slept+=1
                        precondition(slept<36000)
                        continue
                    }
                    defer { i+=1 }
                    if !pet.detached && detached {visits+=1}
                    if pet.detached {away+=1}
                    detached=pet.detached
                    if previous != pet.pastime {
                        if let action=pet.pastime {
                            games+=1
                            if Pastime.finds.contains(action) {items.append(action)}
                        }
                        previous=pet.pastime
                    }
                    if simd_distance(last,pet.center)>2*o.unit {
                        longest=max(longest,i-began)
                        began=i
                        last=pet.center
                    }
                    if pet.pose.walk>0.75 {
                        if pet.pose.run>0.75 {run+=1}
                        if pet.pose.run<0.25 {walk+=1}
                    }
                    lo=simd_min(lo,pet.center)
                    hi=simd_max(hi,pet.center)
                }
                let span=hi-lo
                let report="\(mode) seed \(seed) • \(visits) visits, \(games) games, \(items.count) objects in 12 min plus \(slept/10)s planned rest"
                switch mode {
                case .roam:
                    expect(visits>=5 && away>4900 && span.x>screen.z*0.65 && span.y>screen.w*0.65 &&
                           min(walk,run,sleeps)>100 && max(longest,7200-began)<550,report)
                    expect(items.count>=12 && Set(items)==Set(Pastime.finds) &&
                           zip(items,items.dropFirst()).allSatisfy { $0 != $1 },"rotate all six discoveries")
                case .follow:
                    expect(visits==0 && away==0 && (2...7).contains(games) && (1...3).contains(items.count),report)
                case .quiet:
                    expect((1...4).contains(visits) && away>6500 && sleeps>4000 &&
                           games<11 && (1...2).contains(items.count),report)
                }
            }
        }
        var o=Options(size:86)
        o.habits.mode = .roam
        for interrupt in [false,true] {
            var pet=Motion(companionSeed:11), seen=false
            for _ in 0..<600 {
                pet.step(0.05,mouse:base,bounds:screen,options:o)
                if pet.worldActor != nil { seen=true;break }
            }
            precondition(seen)
            if interrupt { pet.invite(true) } else { pet.recall() }
            for i in 0..<240 {
                if interrupt && i%4 == 0 { pet.key(caret:base) }
                pet.step(0.05,mouse:base,bounds:screen,options:o)
                if interrupt && pet.wantsKeys { break }
            }
            expect(pet.worldActor == nil && (interrupt ? pet.wantsKeys : !pet.detached),
                   interrupt ? "typing invitation interrupts an autonomous object" : "recall clears an object and visits")
        }
    }

    static func testPrivateFocus() {
        let bounds=V4(0,0,1512,982), mouse=V2(620,490)
        for coat in Coat.allCases {
            var o=Options(size:84,coatIndex:coat.rawValue)
            o.habits.bubbles = .letters
            var m=Motion(companionSeed:20)
            m.invite(true)
            for i in 0..<410 {
                if i%10==0 { m.key(caret:mouse,glyph:13) }
                m.step(1/60,mouse:mouse,bounds:bounds,options:o)
                if m.pose.activity.keyboard.bubbles.contains(where: { $0.glyph == 13 }) {break}
            }
            precondition(m.wantsKeys && !m.pose.activity.keyboard.bubbles.isEmpty)
            let center=m.center
            m.protectInput(true)
            precondition(!m.wantsKeys && m.pose.activity.keyboard.bubbles.isEmpty)
            for i in 0..<214 {
                // Even a late event cannot carry a key across the boundary.
                if i%10==0 { m.key(caret:mouse,glyph:13) }
                m.step(1/60,mouse:mouse,bounds:bounds,options:o)
                let p=m.pose
                precondition(p.activity.keyboard.bubbles.isEmpty && !m.wantsKeys)
                if p.coverEyes>0.30 { precondition(p.slowBlink==1 && p.activity.keyboard.reveal==0) }
            }
            let r=Rig(m.pose,coat:coat)
            for leg in r.limbs.prefix(2) {
                let pad=r.headBasis.transpose*(leg.toe-r.head)
                precondition(leg.side*pad.x>0.28 && leg.side*pad.x<0.53 && abs(pad.y)<0.15 && pad.z>0.68)
            }
            expect(simd_distance(center,m.center)<o.unit*0.12 && r.blink==1 && m.pose.coverEyes==1 &&
                   !m.wantsKeys && m.fps==24,"both pads cover closed eyes, no typing at a secure field • \(coat)")
            m.protectInput(false)
            m.step(1/60,mouse:mouse,bounds:bounds,options:o)
            precondition(m.pose.coverEyes>0.91 && m.pose.slowBlink==1)
            for _ in 0..<60 { m.step(1/60,mouse:mouse,bounds:bounds,options:o) }
            precondition(m.pose.coverEyes==0 && !m.independent)
        }
        // Same-paw syllables often land within one contact. Only the
        // newest outstanding target may follow the current downstroke.
        for hz in [30,60,120] {
            let step = 1/Float(hz)
            var rapid = TinyKeyboard()
            rapid.advance(1,reveal:1)
            rapid.tap(13)
            rapid.advance(0.067,reveal:1)
            rapid.tap(9)
            precondition(rapid.targets[1] == KeyLayout.key(13)!.center)
            var cleared=rapid
            cleared.anonymize()
            for _ in 0..<hz/3 {
                rapid.advance(step,reveal:1)
                cleared.advance(step,reveal:1)
            }
            expect(rapid.bubbles.map(\.glyph) == [13,9] && rapid.bubbles[1].age > 0 &&
                   cleared.bubbles.allSatisfy { $0.glyph==0 } && cleared.targets == KeyLayout.home,
                   "same-paw IME pair and cancellation @\(hz)")
        }
        var syllable=TinyKeyboard()
        for id: UInt8 in [13,9,1,15,KeyLayout.space] {
            syllable.advance(0.16,reveal:1)
            syllable.tap(id)
        }
        expect(syllable.bubbles.map(\.glyph) == [13,9,1,15,0],
               "the four physical Pinyin letters and a confirmation heart coexist")
        var board = TinyKeyboard()
        for _ in 0..<KeyBubble.capacity {
            board.advance(0.16,reveal:1)
            board.tap(KeyLayout.space)
        }
        board.advance(0.16,reveal:1)
        board.tap(13)
        expect(board.bubbles.count==KeyBubble.capacity && board.bubbles.last?.glyph==13,
               "a letter can displace a space heart during fast IME confirmations")
    }


    static func testDailyLife() {
        let area=V4(-1512,40,0,1022), mouse=V2(-853,552)
        var counts = Set<Int>()
        for hz in [30,60,120] {
            let dt=1/Float(hz)
            for seed: UInt64 in [11,47] {
                var o=Options(size:seed == 11 ? 84 : 106,coatIndex:seed == 11 ? 0 : Coat.ginkgo.rawValue)
                if hz == 120 { o.habits.mode = .roam }
                if hz == 30 { o.chaseSpeed = .classic }
                let u=o.unit
                var m=Motion(companionSeed:seed)
                for _ in 0..<(2*hz) { m.step(dt,mouse:mouse,bounds:area,options:o) }
                m.play(.litter)
                var stages=[Float](), last: V2?, origin: V2?
                var steps=false, lifted=[Int](), hits=[0,0], planted=false, tapping=false
                var hidden=false, ran=false, edges=0, side=0, rub=false, complete=false
                var scratch=0, recalled=false
                for frame in 0..<(55*hz) {
                    let old = m.center
                    m.cue=nil
                    m.step(dt,mouse:mouse,bounds:area,options:o)
                    let p=m.pose, a=p.activity, act=a.performance
                    precondition(simd_distance(old,m.center) <= o.topSpeed*dt+0.13)
                    if m.cue == .scratch { scratch+=1 }
                    if let tray=m.worldActor {
                        if origin == nil { origin=tray.position }
                        precondition(!hidden && tray.kind == .litter && tray.position == origin)
                        if stages.last != tray.progress { stages.append(tray.progress) }
                        guard stages.count>=5 else { continue }
                        let gap=abs(m.center.x-tray.position.x)/u
                        if gap>0.55 && gap<3.6 {
                            precondition(p.walk>0.65 && p.run<0.14 && tray.reveal==1)
                            steps=true
                        }
                        let lift=act.rearLift
                        precondition(lift.x*lift.y==0)
                        if max(lift.x,lift.y)>0.90 {
                            let leg=lift.x>0 ? 0 : 1
                            if lifted.last != leg { lifted.append(leg) }
                            precondition(steps && gap>3.8 && tray.reveal==1 && simd_distance(m.center,old)<0.02*u)
                            if let last { precondition(simd_distance(last,m.center)<0.03*u) }
                            last=m.center
                            let rig=Rig(p,coat:o.coat)
                            let active=rig.limbs[2+leg].toe, bearing=rig.limbs[3-leg].toe
                            precondition(active.y>bearing.y+0.23 && active.z<bearing.z-0.39 && bearing.y<0.25,
                                         "heel \(leg) \(active) vs \(bearing) lift \(lift) gait \(p.walk), \(hz) Hz")
                            if act.flick>0.58 && !tapping {hits[leg]+=1}
                            tapping=act.flick>0.58
                            if !recalled {
                                var interrupted=m
                                interrupted.recall()
                                for f in 0..<(hz*5) {
                                    interrupted.step(dt,mouse:mouse,bounds:area,options:o)
                                    if f >= hz/2 {
                                        precondition(interrupted.worldActor == nil &&
                                            interrupted.pose.activity.performance.rearLift == .zero)
                                    }
                                }
                                precondition(interrupted.pastime != .litter)
                                recalled=true
                            }
                        } else if lifted.count==2 && lift == .zero { planted=true }
                    } else if origin != nil {
                        if !hidden {
                            precondition(planted && lifted == [0,1] && scratch>=6 && hits == [2,2])
                            hidden=true
                        }
                        if !rub {
                            let edge = m.center.x < area.x+u*3.2 ? -1 : m.center.x > area.z-u*3.2 ? 1 : 0
                            if edge != 0 && edge != side {
                                edges+=1
                                side=edge
                            }
                        }
                        if p.run>0.93 && p.walk>0.94 { ran=true }
                        if a.rub>0.82 {
                            precondition(simd_distance(m.center,mouse)<1.35*u && p.visibleClearance.w==0)
                            rub=true
                        }
                        if !m.independent { complete=true;break }
                    }
                    if frame == hz*52 { precondition(rub) }
                }
                expect(stages == [0,0.3,0.6,0.9,0] && recalled && steps && planted && hidden && ran &&
                       [4,6].contains(edges) && rub && complete,"dig, cover, walk clear, rear-paw flicks, \(edges/2) laps and cheek rub @\(hz)")
                counts.insert(edges/2)
            }
        }
        expect(counts == [2,3],"both two and three round trips are reachable")

        for action in [Pastime.meal,.drink] {
            for mode in Company.allCases {
                var o=Options()
                o.habits.mode=mode
                var m=Motion(companionSeed:14)
                m.step(1/60,mouse:mouse,bounds:area,options:o)
                m.play(action)
                var done=false, ate=false, wiped=false, licks=0, tongue=false, stood=false
                for _ in 0..<1440 {
                    m.step(1/60,mouse:mouse,bounds:area,options:o)
                    let p=m.pose, a=p.activity
                    if p.eating>0.8 { ate=true }
                    if a.wash>0.75 {
                        precondition(ate && p.eating<0.02 && p.sit>0.89 && (m.worldActor?.reveal ?? 0)<0.1)
                        if !tongue && a.lick>0.7 { licks+=1 }
                        tongue=a.lick>0.7
                        if a.wipe>0.8 {
                            let rig=Rig(p,coat:o.coat)
                            let paw=rig.limbs[a.side>0 ? 0 : 1]
                            precondition(paw.toe.y>1.54)
                            wiped=true
                        }
                    }
                    if wiped && a.wash==0 { stood=true }
                    if !m.independent { done=true; break }
                }
                expect(licks==3 && wiped && stood && done,"\(mode) finishes \(action) with three paw licks and face wipes")
            }
        }
    }


    static func testCarePreviews() {
        let options = Options(size:128,coatIndex:Coat.ginkgo.rawValue)
        for hz in [30,60] {
            for demo in [Demo.litter,.topLitter] {
                var cycle=PreviewCycle(options:options,demo:demo)
                var left=false, right=false, running=false, greeted=false
                for i in 0..<(hz*29) {
                    let p=cycle.sample(Float(i)/Float(hz))
                    let lift=p.activity.performance.rearLift
                    if max(lift.x,lift.y)>0.9 {
                        if demo == .litter {
                            guard let item = cycle.previewItem else { preconditionFailure("vanished tray") }
                            precondition(abs(item.position.x)+2.1<cycle.span/2 && item.reveal==1)
                            precondition(abs(p.framingX)+2.62<cycle.span/2)
                            var local=p
                            local.framingX=0
                            let a=Rig(p,coat:options.coat), b=Rig(local,coat:options.coat)
                            for leg in 0..<4 {
                                let delta=a.projectedToe(leg)-b.projectedToe(leg)
                                precondition(simd_distance(delta,V2(p.framingX,0))<0.001)
                            }
                        }
                        if lift.x>0.9 {left=true}
                        if lift.y>0.9 && left {right=true}
                    }
                    if right && p.run>0.85 {
                        precondition(cycle.previewItem == nil && cycle.motion.worldActor == nil)
                        running=true
                    }
                    if running && p.activity.rub>0.80 {greeted=true;break}
                }
                expect(greeted,"\(demo) preview shows both feet, then the run and rub @\(hz)")
            }
            for demo in [Demo.meal,.drink,.topEat] {
                var cycle=PreviewCycle(options:options,demo:demo)
                var bowl=false, licked=false, washed=false
                for i in 0..<(hz*11) {
                    let p=cycle.sample(Float(i)/Float(hz))
                    let prop=cycle.previewItem ?? cycle.motion.worldActor
                    if let prop,prop.reveal>0.94 && p.eating>0.6 {bowl=true}
                    if bowl && p.activity.wash>0.88 && p.activity.lick>0.55 {
                        precondition((prop?.reveal ?? 0) == 0)
                        licked=true
                    }
                    if licked && p.activity.wipe>0.65 {washed=true;break}
                }
                expect(washed,"\(demo) preview licks paw and wipes cheek @\(hz)")
            }
        }
    }

    static func testBarCare() {
        let menu = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                              leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        let shelf = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        let pointer=V2(308,390)
        for z in [menu,shelf] {
            let bounds = V4(0,z.taskbar ? 48 : 0,1512,982)
            var o=Options(size:86,coatIndex:Coat.ginkgo.rawValue)
            let label=z.taskbar ? "taskbar" : "menu bar"
            for scope in [ActivityScope.topOnly,.both] {
                o.top.scope=scope
                var m=Motion(companionSeed:3)
                m.step(1/60,mouse:pointer,bounds:bounds,options:o,perch:z)
                m.triggerTop(.litter)
                var seated=false, exited=false, shakes=[Int](), jumped=false, greeted=false
                var laps=0, prev=1, finished=false
                var heading: Float?
                for _ in 0..<(60*48) {
                    m.step(1/60,mouse:pointer,bounds:bounds,options:o,perch:z)
                    let p=m.pose, lift=p.activity.performance.rearLift
                    if let tray=m.worldActor, tray.kind == .litter {
                        if tray.progress==0.6 {seated=true}
                        if seated && p.walk==1 && p.run==0 {exited=true}
                        if max(lift.x,lift.y)>0.92 {
                            precondition(exited && tray.reveal==1 && abs(tray.position.x-m.center.x)>3.8*tray.scale)
                            let leg=lift.x>0 ? 0 : 1
                            if shakes.last != leg {shakes.append(leg)}
                        }
                    } else if seated {
                        precondition(shakes==[0,1])
                        if scope == .topOnly && m.topStage.scenario == .litter && p.walk > 0.5 {
                            if let heading { precondition(abs(wrap(heading-p.yaw)) < 0.32) }
                            heading = p.yaw
                        }
                        if !m.onTop && p.activity.performance.leap>0.7 {jumped=true}
                        if p.run>0.65 && (scope == .topOnly || jumped) {
                            let edge = m.center.x<117 ? -1 : m.center.x>1395 ? 1 : 0
                            if edge != 0 && edge != prev { prev=edge; laps+=1 }
                        }
                        if p.activity.rub>0.80 {
                            precondition(abs(m.center.x-pointer.x)<o.unit*1.5)
                            if scope == .both {precondition(!m.onTop && abs(m.center.y-pointer.y)<o.unit*1.5)}
                            greeted=true
                        }
                    }
                    if scope == .topOnly { precondition(m.onTop) }
                    if greeted && (scope == .topOnly ? m.topStage.scenario != .litter : !m.independent) {
                        finished=true
                        break
                    }
                }
                expect(greeted && finished && [4,6].contains(laps) && jumped == (scope == .both),
                       "\(label) \(scope) tray stays through both shakes, \(laps) crossings, dismount \(jumped) and greeting \(greeted)")
            }
            o.top.scope = .topOnly
            var cat=Motion(companionSeed:9)
            cat.triggerTop(.topEat)
            var chewed=false, raised=false, wiped=false
            for _ in 0..<(60*14) {
                cat.step(1/60,mouse:pointer,bounds:bounds,options:o,perch:z)
                let p=cat.pose
                if p.activity.chew>0.6 { chewed=true }
                if chewed && p.sit==1 && p.activity.wash>0.9 && p.activity.lick>0.7 {
                    precondition(cat.worldActor?.kind != .bowl)
                    raised=true
                }
                if raised && p.activity.wipe>0.82 {wiped=true}
            }
            expect(wiped,"\(label) washes paws and cheeks after eating")
            var scenes=Set<TopScenario>()
            for playing in [false,true] {
                for seed: UInt64 in 1...13 {
                    var m=Motion(companionSeed:seed)
                    m.triggerTop(.notchPeek)
                    var at: Int?, left=false, batted=false
                    for frame in 0..<(60*16) {
                        var mouse=pointer
                        if let at {
                            let age=frame-at
                            if age%9==0 { m.key(caret:nil) }
                            if playing {
                                let offset: Float = (100..<110).contains(age) && age%4>=2 ? 36 : 188
                                mouse.x = z.taskbar ? 1512-offset : 660-offset
                            }
                            if age==540 && playing {precondition(!left)}
                            if age>540 && !playing {precondition(left)}
                        }
                        m.step(1/60,mouse:mouse,bounds:bounds,options:o,perch:z)
                        if m.pose.peekSide != 0 && at == nil { at=frame }
                        if m.pose.teaserResponse>0.6 {batted=true}
                        if at != nil, let action=m.topStage.scenario, action != .notchPeek {
                            if !playing {scenes.insert(action)}
                            left=true
                            if frame-at!>540 {break}
                        }
                    }
                    precondition(left && (!playing || batted))
                }
            }
            expect(scenes.count>=3,"\(label) typing alone releases peek, real play extends it, then varied activities")
        }
    }


    static func testQuietRest() {
        var sides = [0,0,0]
        let low=V2(-1430,86),high=V2(-80,915), mouse=V2(-650,410)
        let unit: Float=24
        for seed: UInt64 in 0..<180 {
            var planner=QuietRest(seed:seed)
            func pick(_ t: Float, _ center: V2, _ pointer: V2) -> V2 {
                planner.spot(1/60,at:t,center:center,mouse:pointer,low:low,high:high,unit:unit)
            }
            let first=pick(0,mouse,mouse)
            let fraction=(first.x-low.x)/(high.x-low.x)
            sides[fraction<0.26 ? 0 : fraction>0.74 ? 2 : 1]+=1
            precondition(first.y>=low.y && first.y<low.y+1.2*unit)
            for frame in 0..<90 { precondition(pick(20+Float(frame)/60,first,first)==first) }
            precondition(pick(36,first,mouse)==first)
            planner.afterOuting(at:126)
            let second=pick(127,first,first)
            precondition(abs(second.x-first.x)>3*unit)
        }
        expect(sides.min()!>12 && sides[0]+sides[2]>132,"quiet beds cover both edges and the lower middle \(sides)")
        for bounds in [V4(-1512,40,0,1022),V4(0,-700,1050,0)] {
            var cat=Motion(companionSeed:24)
            var o=Options()
            o.habits.mode = .quiet
            let mid=V2((bounds.x+bounds.z)/2,(bounds.y+bounds.w)/2)
            for _ in 0..<1500 {cat.step(1/60,mouse:mid,bounds:bounds,options:o)}
            let first=cat.center
            precondition(cat.pose.sleep>0.98)
            for _ in 0..<48 {cat.step(1/60,mouse:first,bounds:bounds,options:o)}
            precondition(cat.center == first)
            var stretch=false,walk=false
            for _ in 0..<1380 {
                let before=cat.center
                cat.step(1/60,mouse:first,bounds:bounds,options:o)
                precondition(simd_distance(before,cat.center)<=o.topSpeed/60+0.1)
                precondition(cat.center.x>=bounds.x && cat.center.x<=bounds.z)
                if cat.pose.stretch>0.75 {stretch=true}
                if cat.pose.walk>0.7 {walk=true}
            }
            expect(stretch && walk && abs(cat.center.x-first.x)>o.unit*5 &&
                   cat.center.y<bounds.y+4.3*o.unit && cat.pose.sleep>0.95,
                   "quiet bed ignores passers-by, yields on sustained hover, stretches and settles on \(bounds)")
        }
        var r=Exploration(seed:12)
        var naps=[Float]()
        for _ in 0..<120 {
            let seconds = r.rest(.roam,sleep:10,afterTrip:true)
            if seconds>10 { naps.append(seconds) }
        }
        expect(naps.count>10 && naps.allSatisfy { $0>=18 && $0<=28 } &&
               Pastime.loaf.duration==12.5 && WindowVisit(.nap).duration>17,
               "longer naps and tucked paws, short exploration stops unchanged")
    }

    static func testDeliberateHover() {
        for hz in [30,60,120] {
            let dt=1/Float(hz), area=V4(0,0,1512,982), cursor=V2(512,448)
            for role in [PointerRole.arrow,.hand,.text,.precision,.forbidden,.wait] {
                for style in HoverStyle.allCases {
                    for delay in HoverDelay.allCases {
                        var space=PointerSpace(7)
                        var clock: Float = 0
                        func sample(_ point: V2, center: V2, interacting: Bool=false, mode: HoverStyle?=nil) -> Pose {
                            clock+=dt
                            var p=Pose()
                            p.time=clock
                            space.observe(dt,time:clock,cursor:point,center:center,bounds:area,unit:24,
                                role:role,react:false,style:mode ?? style,delay:delay,interacting:interacting)
                            space.apply(to:&p,cursor:point,center:center,unit:24,role:role,pressed:false,busy:true)
                            precondition(p.opacity==1)
                            return p
                        }
                        for frame in 0..<(hz*2) {
                            let center = frame<hz ? cursor+V2(300,0) : cursor
                            let p = sample(cursor,center:center)
                            precondition(p.visibleClearance.w==0,"a cat walking under a parked pointer cannot arm hover")
                        }
                        for i in 0..<hz {
                            // Tiny input noise while resting over the cat.
                            let p=sample(cursor+V2(Float(i%3),0),center:cursor)
                            precondition(p.visibleClearance.w==0)
                        }
                        _=sample(cursor+V2(100,0),center:cursor)
                        for i in 0..<(hz+3) {
                            let p=sample(cursor,center:cursor)
                            let age = Float(i)*dt
                            if style == .solid || age<=delay.seconds-0.001 { precondition(p.visibleClearance.w==0) }
                            if age>delay.seconds+0.131 {
                                switch style {
                                case .solid: precondition(p.clearanceScale==0 && space.roomy)
                                case .eraser: precondition(p.visibleClearance.z*24>=15.99 && p.visibleClearance.w>p.visibleClearance.z)
                                case .outline: precondition(-p.visibleClearance.z*24>=15.99 && p.visibleClearance.w == 1)
                                }
                            }
                        }
                        let leaving=sample(cursor+V2(180,0),center:cursor)
                        if style == .outline { precondition(leaving.clearanceScale>0 && leaving.clearanceScale<1) }
                        for _ in 0..<hz/3 { _=sample(cursor+V2(180,0),center:cursor) }
                        space.press(at:clock)
                        for i in 0..<(hz*2) {
                            let p=sample(cursor,center:cursor,interacting:i<hz/3)
                            precondition(p.visibleClearance.w==0,"clicks should not arm a delayed hover")
                        }
                        _=sample(cursor+V2(120,0),center:cursor)
                        for i in 0..<(hz*2) {
                            let p=sample(cursor,center:cursor,interacting:i<hz/2)
                            precondition(p.visibleClearance.w==0,"petting cannot leave a pending hover")
                        }
                        _=sample(cursor+V2(120,0),center:cursor)
                        for _ in 0..<(hz+3) { _=sample(cursor,center:cursor) }
                        precondition(sample(cursor,center:cursor,mode:.solid).visibleClearance.w==0)
                    }
                }
            }
            expect(true,"solid, cutout and ink across tools and delays, no stationary, pressed or gesture triggers @\(hz)")
            var box=DesktopFind(.box,at:cursor,screen:area,low:V2(50,50),high:V2(1400,850),unit:24,surprise:false)
            for i in 0..<(2*hz) {
                box.update(dt,playAge:0,weight:0,fade:1,mouse:i<hz ? .zero : box.origin)
                if i<hz+hz*2/5 { precondition(box.actor.opacity==1) }
            }
            expect(box.actor.opacity<0.48,"hover requires dwelling on the same cat or box @\(hz)")
        }
    }

    static func testYarnChases() {
        let screen=V4(-1680,30,0,1080), mouse=V2(-1080,560)
        var counts=Set<Int>()
        for seed: UInt64 in 1...35 {
            var o=Options(size:seed%2==0 ? 86 : 116)
            o.chaseSpeed = .classic
            var cat=Motion(companionSeed:seed)
            cat.step(1/60,mouse:mouse,bounds:screen,options:o)
            cat.play(.yarn)
            var strikes=0, bounced=false, moving=false, returned=false
            for _ in 0..<660 {
                cat.step(1/30,mouse:mouse,bounds:screen,options:o)
                guard let item=cat.worldActor else {
                    if !cat.independent {returned=true;break}
                    continue
                }
                let roll=item.velocity.x*item.facing
                if !moving && roll>0 {
                    let gap=simd_distance(item.position,cat.center)/o.unit
                    precondition(gap<3.65 && cat.pose.activity.performance.bat>0.85 && !bounced)
                    strikes+=1
                }
                if roll<0 {bounced=true}
                moving=roll != 0
            }
            precondition((1...3).contains(strikes) && bounced && returned)
            counts.insert(strikes)
        }
        expect(counts == [1,2,3],"one shot on short tracks, two or three planted swats on open ground")
    }

    static func testAutomaticBarTrips() {
        let menu = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                              leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        let taskbar = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        let o=Options(), mouse=V2(220,380)
        for zones in [menu,taskbar] {
            let bounds=V4(0,zones.taskbar ? 48 : 0,1512,982)
            var pet=Motion(companionSeed:11)
            var visit=false, turned=false, entry=false, exit=false, running=false
            var peak: Float=0
            for frame in 0..<(60*147) {
                let center=pet.center, before=pet.onTop
                pet.step(1/60,mouse:mouse,bounds:bounds,options:o,perch:zones)
                if frame<4000 || (before && pet.onTop) {continue}
                peak=max(peak,simd_distance(pet.center,center))
                if !visit && pet.pose.run>0.55 {running=true}
                if pet.pose.activity.performance.leap>0.55 {
                    if visit {exit=true}
                    else {entry=true;turned=zones.taskbar ? cos(pet.pose.yaw)>0.75 : cos(pet.pose.yaw)<(-0.75)}
                }
                if pet.onTop { visit=true }
            }
            expect(entry && exit && running && turned && !pet.onTop && peak<=o.topSpeed/60+0.2 &&
                   simd_distance(pet.center,mouse)<o.unit*4.5,
                   "walk, jump onto \(zones.taskbar ? "taskbar" : "menu bar"), land and return without warping")
        }
    }
}
