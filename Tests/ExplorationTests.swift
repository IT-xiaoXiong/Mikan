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
                    if player.result == lesson.action { seen=true }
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
                for _ in 0..<1750 {
                    cat.cue=nil
                    cat.step(dt,mouse:mouse,bounds:area,options:o)
                    let act=cat.pose.activity
                    guard let item=cat.worldActor else {
                        if began && !cat.independent { gone=true; break }
                        continue
                    }
                    if !began { origin=item.position; began=true }
                    if item.reveal>0 && item.position == origin && simd_distance(cat.center,item.position)<2.35*o.unit {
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

    static func testModeMix() {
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
                for i in 0..<7200 {
                    let t=Float(i)*0.1
                    let mouse=seed==88 ? base+V2(sin(t*1.2)*380,sin(t*2)*120) : base
                    pet.step(0.1,mouse:mouse,bounds:screen,options:o)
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
                    if pet.pose.sleep>0.96 {sleeps+=1}
                    lo=simd_min(lo,pet.center)
                    hi=simd_max(hi,pet.center)
                }
                let span=hi-lo
                let report="\(mode) seed \(seed) • \(visits) visits, \(games) games, \(items.count) objects in 12 min"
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
            for frame in 0..<8040 {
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
