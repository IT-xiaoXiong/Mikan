import Foundation
import simd

extension Checks {
    static func testPursuit() {
        let display = V4(0,0,1512,982)
        for hz in [30,60,120] {
            for size: Float in [56,84,184] {
                let dt = 1/Float(hz), o = Options(size:size,coatIndex:5)
                let start = V2(20,25), end = V2(1490,956)
                var pet = Motion(companionSeed:56)
                for _ in 0..<hz*3 { pet.step(dt,mouse:start,bounds:display,options:o) }
                var last = [V2?](repeating:nil,count:4)
                var peak: Float = 0, slide: Float = 0, bound: Float = 0, arrived: Float = 0
                var steps = 0, flight = 0, plants = 0
                for frame in 0..<(hz*8) {
                    let old = pet.center
                    pet.step(dt,mouse:end,bounds:display,options:o)
                    peak = max(peak,simd_distance(old,pet.center)/dt)
                    if arrived == 0 && simd_distance(end,pet.center) < 4.5*o.unit { arrived = Float(frame)*dt }
                    let p = pet.pose
                    if p.run > 0.93 && p.walk > 0.9 {
                        bound += dt
                        let rig = Rig(p,coat:o.coat)
                        var airborne = true
                        for (i,leg) in p.gallop.legs.enumerated() {
                            guard leg.influence == 1 else { last[i] = nil; continue }
                            airborne = false
                            let ground = pet.center + rig.projectedToe(i)*o.unit
                            if let prior = last[i] {
                                slide = max(slide,simd_distance(ground,prior))
                                plants += 1
                            } else { steps += 1 }
                            last[i] = ground
                        }
                        if airborne { flight += 1 }
                    }
                    precondition(p.sleep == 0)
                }
                print("sprint",hz,size,"pt/s",peak,"arrival",arrived,"run",bound,"contacts",steps,plants,"drift",slide)
                expect(peak <= o.topSpeed+0.05 && arrived > 1.85 && arrived < 5 && bound > 1.5 &&
                       pet.pose.sit > 0.95 && simd_distance(pet.center,end)<4.6*o.unit,
                       "corner chase has a speed limit, sustained gallop and a final turn @\(hz) / \(size)")
                expect(steps>25 && plants>6 && flight>3 && slide<0.08,
                       "sprint contacts and flight alternate without skidding @\(hz) / \(size)")
            }
        }
    }

    static func testCompany() throws {
        let display = V4(0,0,1512,982), point = V2(720,512)
        var o = Options()
        let u = o.unit, dt: Float = 1/60
        var areas = Set<Int>()
        for seed in 0..<24 {
            var m = Motion(companionSeed:UInt64(seed))
            for _ in 0..<200 { m.step(dt,mouse:point,bounds:display,options:o) }
            let start = m.center
            let delta = (start-point)/u
            areas.insert((delta.x > 0 ? 1 : 0)+(delta.y > 0 ? 2 : 0))
            precondition(simd_length(delta) > 1.9 && simd_length(delta) < 2.6)
            for _ in 0..<140 {
                m.step(dt,mouse:point+V2(1,1),bounds:display,options:o)
                precondition(simd_distance(start,m.center)<0.12 && m.pose.sit>0.95)
            }
        }
        expect(areas.count == 4,"settle on all sides without rerolling for tiny movements")
        let saved = #"{"independent":true,"typing":true,"letters":true}"#
        var settings = try JSONDecoder().decode(CompanionOptions.self,from:Data(saved.utf8))
        expect(settings.bubbles == .letters && settings.mode == .follow,"legacy letter preference survives")
        expect(settings.strictInput,"旧版已启用字母时保留原来的多行限制")
        settings.bubbles = .off
        settings.bubbles = .letters
        precondition(settings.strictInput)
        settings.bubbles = .off
        settings.mode = .roam
        o.habits = settings
        let roundTrip = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(o))
        expect(roundTrip == o && !settings.letters,"silent keyboard mode revokes letter input")
        var fresh = CompanionOptions()
        expect(fresh.bubbles == .hearts && !fresh.strictInput,"新用户默认显示图案，严格识别默认关闭")
        fresh.bubbles = .letters
        precondition(!fresh.strictInput)
        for strict in [true,false] {
            fresh.strictInput = strict
            fresh.bubbles = .hearts
            fresh.bubbles = .letters
            let loaded = try JSONDecoder().decode(CompanionOptions.self,from:JSONEncoder().encode(fresh))
            expect(loaded.strictInput == strict && loaded.bubbles == .letters,"严格识别选择独立持久化 \(strict)")
        }
        var pet = Motion(companionSeed:88)
        pet.step(dt,mouse:point,bounds:display,options:o)
        let original = pet.center, far = V2(130,155)
        for _ in 0..<240 {
            pet.button(0,down:true,at:far); pet.button(0,down:false,at:far)
            pet.scroll(4,enabled:true)
            pet.step(dt,mouse:far,bounds:display,options:o)
            precondition(pet.pose.left == 0 && pet.pose.roll == 0 && pet.pose.wheelPaw.weight == 0 && pet.center == original)
        }
        expect(pet.pose.sit > 0.98,"free mode ignores distant click, motion and wheel")
        pet.recall()
        for _ in 0..<380 { pet.step(dt,mouse:far,bounds:display,options:o) }
        expect(!pet.detached && simd_distance(pet.center,far)<2.75*u,"summon walks to the pointer")
        for _ in 0..<650 { pet.step(dt,mouse:far,bounds:display,options:o) }
        expect(pet.detached && o.habits.mode == .roam,"temporary visit ends without changing mode")
        o.habits.mode = .quiet
        for _ in 0..<25*60 { pet.step(dt,mouse:point,bounds:display,options:o) }
        expect(!pet.independent && pet.pose.sleep>0.98 && pet.center.y < u*5,
               "quiet mode walks to a corner and sleeps")
        pet.play(.puff)
        var called = false, chewed = false
        for _ in 0..<540 {
            pet.step(dt,mouse:point,bounds:display,options:o)
            called = called || pet.cue == .yowl
            chewed = chewed || pet.pose.activity.chew>0.5
        }
        expect(called && chewed,"explicit surprise plays even in quiet mode")
    }

    static func testPettingApproach(live: Bool = false) {
        let area=V4(0,0,1512,982), mouse=V2(720,480)
        for hz in [30,60,120] {
            let dt=1/Float(hz)
            for size: Float in [56,86,184] {
                let options=Options(size:size,coatIndex:size == 86 ? 0 : 5)
                let u=options.unit
                func pixel(_ p: V2) -> V2 { V2(p.x.rounded(),p.y.rounded()) }
                for seed: UInt64 in [1,4,7,11] {
                    var seated=Motion(companionSeed:seed,live:live,projectTail:live ? Rig.projectTail : nil)
                    for _ in 0..<4*hz { seated.step(dt,mouse:mouse,bounds:area,options:options) }
                    let center=seated.center, yaw=seated.yaw
                    for onHead in [true,false] {
                        let target=pixel(center+u*(onHead ? V2(seated.pose.foreheadX,0.54) : .zero))
                        var cat=seated
                        for i in 1...Int(Float(hz)*1.13) {
                            let route=pixel(mouse+(target-mouse)*min(1,Float(i)*dt/0.32))
                            cat.step(dt,mouse:route,bounds:area,options:options)
                            precondition(abs(wrap(cat.yaw-yaw)) < 0.10 && simd_distance(center,cat.center) < 0.18*u,
                                         "turned away at \(hz) Hz, \(size) pt, \(seed), head \(onHead), frame \(i)")
                        }
                        precondition(cat.pose.interest > 0.44 && cat.pastime == nil)
                        var leave=cat
                        // Leave enough runway for the 184 pt cat to still
                        // be galloping, before it has to brake for the goal.
                        let away=V2(1340,206)
                        for _ in 0..<hz/2 { leave.step(dt,mouse:away,bounds:area,options:options) }
                        precondition(simd_distance(leave.center,center) > u && leave.pose.run > 0.5 &&
                                         simd_distance(leave.center,away) < simd_distance(center,away),
                                         "delayed release @\(hz) / \(size) / \(seed)")
                        if onHead {
                            var glance: Float=0
                            for i in 1...2*hz {
                                let cursor=pixel(target+V2(0.56*u*sin(Float(i)*dt*5.54),0))
                                cat.step(dt,mouse:cursor,bounds:area,options:options)
                                if cat.pastime != nil { break }
                                glance=max(glance,abs(cat.pose.look))
                            }
                            precondition(cat.pastime == .caress && glance > 0.042,
                                         "lost forehead @\(hz) / \(size) / \(seed)")
                        } else {
                            for _ in 0..<3*hz { cat.step(dt,mouse:target,bounds:area,options:options) }
                            precondition(simd_distance(cat.center,target) > 1.7*u && !cat.independent)
                        }
                    }
                }
                expect(true,"approach, pause, gaze, stroke, release and follow with pixel steps @\(hz) / \(size)")
            }
        }
    }

    static func testTeasing(live: Bool = false) {
        let display=V4(0,0,1512,982), start=V2(720,480)
        let o=Options(), u=o.unit
        for hz in [30,60,120] {
            let dt=1/Float(hz)
            for seed:UInt64 in [1,4,7,11] {
                var base=Motion(companionSeed:seed,live:live,projectTail:live ? Rig.projectTail : nil)
                for _ in 0..<4*hz { base.step(dt,mouse:start,bounds:display,options:o) }
                let spot=base.center
                for action in [Pastime.caress,.beg,.puff,.chase] {
                    var pet=base
                    for frame in 0..<hz*2 {
                        let t=Float(frame)*dt
                        var d=V2.zero
                        switch action {
                        case .caress: d=V2(0.64*sin(t*5.64),0.52)
                        case .beg: d=V2(0,1.68)
                        case .puff: d=V2(t<1 ? -2.3*cos(t*tau):2.3,0.23)
                        case .chase: d=V2(min(4,-1+min(0.52,t)*3+max(0,t-0.52)*18),-0.82)
                        default: break
                        }
                        pet.step(dt,mouse:spot+d*u,bounds:display,options:o)
                        if pet.pastime != nil { break }
                    }
                    precondition(pet.pastime == action && pet.pose.dazed == 0,"\(action) @\(hz), \(seed)")
                }
                var close=base, backing=false
                for frame in 0..<Int(Float(hz)*2.4) {
                    let point=start+(spot-start)*(Float(frame)*dt/2.4)
                    close.step(dt,mouse:point,bounds:display,options:o)
                    backing = backing || close.pose.backing>0.7
                    precondition(abs(wrap(close.yaw-base.yaw))<0.2 && !close.independent)
                    precondition(simd_length(close.velocity)<1.1*u)
                }
                precondition(backing && simd_dot(close.center-spot,spot-start)>0)
                var top=Motion(companionSeed:seed,live:live,projectTail:live ? Rig.projectTail : nil)
                for _ in 0..<hz*6 { top.step(dt,mouse:V2(720,975),bounds:display,options:o) }
                precondition(!top.independent && top.pose.sit>0.97)
            }
            expect(true,"petting, held toy, two fly-bys, low chase, yielding and quiet top edge @\(hz)")
        }

        for role in [PointerRole.text,.precision,.wait,.forbidden] {
            var pet=Motion(companionSeed:0)
            pet.context.pointer=role
            for _ in 0..<220 { pet.step(1/60,mouse:start,bounds:display,options:o) }
            let drop=pet.center
            pet.button(0,down:true,at:drop)
            pet.scroll(24,enabled:true)
            for _ in 0..<14 { pet.step(1/60,mouse:drop,bounds:display,options:o) }
            expect(pet.pose.opacity==1 && pet.pose.visibleClearance.w==0 && pet.pose.tuck==0 && pet.pose.wheelPaw.weight==0 && pet.pose.left==0 && !pet.independent,
                   "\(role) keeps a solid coat on press and suppresses accidental paw/scroll tricks")
        }
    }

    static func testExcursions() {
        let o=Options(size:84,coatIndex:5), area=V4(0,0,1512,982), pointer=V2(760,520)
        let u=o.unit
        let menu = Set(Demo.activities.compactMap(\.pastime))
        expect(menu.count == 33 && menu == Set(Pastime.allCases.dropFirst(3)),
               "every performable action has a unique preview")
        expect(Pastime.toys.count == 33 && Set(Pastime.toys) == Set(Pastime.allCases).subtracting([.nap,.aside,.keyboard]),
               "the grouped menu contains each manually playable action once")
        for act in Pastime.toys {
            var cat=Motion(companionSeed:11)
            cat.context.window = V4(125,60,1100,740)
            for _ in 0..<240 { cat.step(1/60,mouse:pointer,bounds:area,options:o) }
            let home=cat.center
            cat.play(act)
            var began=false, seen=false, released=false, leaping=false, jumps=0
            // The old outing ended at the tray. Check the return greeting
            // inside that budget, then allow it to finish before walking home.
            var greeted = false
            let greetingFrames = act == .litter ? Int(60*(Pastime.nuzzle.duration+1)) : 0
            for i in 0..<(1600+greetingFrames) {
                if i == 1600 { precondition(greeted && cat.worldActor == nil) }
                let last=cat.center
                cat.step(1/60,mouse:pointer,bounds:area,options:o)
                let p=cat.pose.activity.performance
                if p.leap>0.3 && !leaping { jumps+=1 }
                leaping=p.leap>0.3
                precondition(simd_distance(last,cat.center)<=o.topSpeed/60+0.035)
                if cat.pastime==act || (act == .lounge && cat.ledgeActivity == .lounge) {
                    began=true
                    if i%23==0 { cat.scroll(25,enabled:true) }
                    precondition(cat.pose.tuck == 0 && cat.pose.wheelPaw.weight == 0)
                } else if began && !cat.independent { released=true; break }
                switch act {
                case .yarn: seen = seen || (p.ball.w>0.95 && p.bat>0.9)
                case .box: seen = seen || (p.hide>0.9 && p.box>0.9)
                case .meal: seen = seen || (cat.worldActor?.kind == .bowl && cat.cue == .munch)
                case .drink: seen = seen || (cat.worldActor?.kind == .water && p.tongue > 0.91)
                case .litter:
                    seen = seen || (cat.worldActor?.kind == .litter && cat.cue == .scratch)
                    greeted = greeted || (cat.pose.activity.rub > 0.8 && simd_distance(cat.center,pointer) < 1.4*u)
                case .fish: seen = seen || (cat.worldActor?.kind == .fish && p.bat > 0.92)
                case .edge: seen = seen || (p.peek>0.9 && cat.center.x>area.z-1.1*u)
                case .perch: seen = seen || (p.perch>0.92 && p.content>0.92 && abs(cat.center.y-740-1.28*u)<1)
                case .puff: seen = seen || cat.pose.activity.chew>0.8
                case .beg: seen = seen || p.reach.y>0.93
                case .pray: seen = seen || (p.prayer>0.95 && p.reach.x>0.95 && p.reach.y==p.reach.x)
                case .hiss: seen = seen || (p.hiss>0.94 && cat.cue == .hiss)
                case .caress: seen = seen || p.pet>0.94
                case .knead: seen = seen || p.paws.x>0.92
                case .belly: seen = seen || p.kick.y>0.9
                case .wander: seen = seen || cat.pose.activity.sniff>0.82
                case .loaf: seen = seen || cat.pose.activity.loaf>0.92
                case .nuzzle: seen = seen || cat.pose.activity.rub>0.92
                case .wash: seen = seen || cat.pose.activity.wipe>0.92
                case .hunt: seen = seen || cat.pose.activity.bat>0.92
                case .tail: seen = seen || p.spin>0.95
                case .scratch: seen = seen || p.itch>0.88
                case .shake: seen = seen || p.shiver>0.85
                case .blep: seen = seen || p.tongue>0.9
                case .sneeze: seen = seen || p.sneeze>0.8
                case .yawn: seen = seen || p.yawnGap>0.96 && p.tongue>0.8
                case .birdHunt: seen = seen || cat.worldActor?.kind == .bird && p.regret>0.96
                case .sploot: seen = seen || p.repose.stretch>0.95 && p.repose.sploot>0.95
                case .lounge: seen = seen || p.repose.lounge>0.95 && p.perch>0.95
                case .tailTuck: seen = seen || p.repose.tuck>0.95 && p.repose.listen>0.95
                case .birdWatch: seen = seen || cat.worldActor?.kind == .bird && cat.pose.activity.chew>0.8
                case .flutter: seen = seen || cat.worldActor?.kind == .butterfly && p.sneeze>0.8
                case .chase: seen = seen || p.leap>0.95
                default: break
                }
            }
            expect(began && seen && released && simd_distance(cat.center,home)<0.17*u &&
                   (![.perch,.lounge].contains(act) || jumps == 2) && (act != .chase || jumps == 1) && (act != .birdHunt || jumps == 1),
                   "play, ignore wheel, complete and return on foot: \(act)")
        }
        for cutoff in [0.02,0.98] as [Float] {
            var pet=Motion(companionSeed:2)
            pet.context.window=V4(120,70,1100,665)
            for _ in 0..<240 { pet.step(1/60,mouse:pointer,bounds:area,options:o) }
            pet.play(.perch)
            var closed=false
            for _ in 0..<840 {
                let current=pet.center
                pet.step(1/60,mouse:pointer,bounds:area,options:o)
                if !closed && pet.pose.activity.performance.leap >= cutoff {
                    closed=true
                    pet.context.window=nil
                }
                precondition(simd_distance(current,pet.center)<o.topSpeed/60+0.035)
            }
            expect(closed && !pet.independent && simd_distance(pet.center,pointer)<3*u,
                   "closing a window during flight never teleports its visitor")
        }
    }

    static func testSurfaces() {
        let o=Options(size:84,coatIndex:5), area=V4(-1512,-98,0,884), pointer=V2(-752,382)
        let u=o.unit, low=V2(area.x,area.y)+V2(2.96,2.83)*u
        let high=V2(area.z,area.w)-V2(2.96,2.83)*u
        let field=V4(-1040,485,-290,562), window=V4(-1600,-120,-172,650)
        var context=DesktopContext(window:area,editor:field)
        func shelf(_ allow: Bool=true) -> DesktopContext.Ledge? {
            context.ledge(near:pointer,low:low,high:high,unit:u,allowEditor:allow)
        }
        expect(shelf(false)==nil && shelf()?.field==true,
               "a maximized window leaves room only on the idle editor")
        for unusable in [V4(-924,161,-830,225),V4(-1160,20,-140,536),V4(-720,501,-250,507),
                         V4(400,460,927,585),V4(-1180,800,-270,871),V4(.nan,200,320,294)] {
            context.editor=unusable
            precondition(shelf()==nil)
        }
        context.editor=field
        context.window=window
        let ledge=shelf()!
        expect(!ledge.field && ledge.matches(context) && ledge.from.y==ledge.to.y &&
               ledge.from.x>=low.x && ledge.to.x<=high.x,
               "prefer the visible window edge on a negative-origin display")
        for hz in [30,60,120] {
            for editor in [false,true] {
                let dt=1/Float(hz)
                var pet=Motion(companionSeed:11)
                pet.context=DesktopContext(window:editor ? area : window,editor:field)
                for _ in 0..<4*hz { pet.step(dt,mouse:pointer,bounds:area,options:o) }
                let start=pet.center, line=(editor ? field.w : window.w)+1.28*u
                precondition(!pet.needsWindow(o))
                pet.play(.perch)
                precondition(pet.needsWindow(o))
                var first: Float?, travel: Float=0, drift: Float=0
                var planted=[V2?](repeating:nil,count:4), contacts=0, support=4
                var interrupted=false, left=false, dismounted=false, time: Float=0, takeoff: Float=0
                for _ in 0..<17*hz {
                    let old=pet.center
                    pet.step(dt,mouse:pointer,bounds:area,options:o)
                    precondition(simd_distance(old,pet.center)<o.topSpeed*dt+0.035)
                    let pose=pet.pose
                    if interrupted {
                        time+=dt
                        if pose.activity.performance.leap>0.08 && takeoff==0 { takeoff=time }
                        if pose.activity.performance.leap>0.8 { dismounted=true }
                        if !pet.independent { left=true; break }
                    } else if abs(pet.center.y-line)<0.45 {
                        if first==nil { first=pet.center.x }
                        travel=max(travel,abs(pet.center.x-first!))
                        if pose.walk>0.46 && pose.plantWeight>0.99 && abs(pet.velocity.x)>u {
                            var down=0
                            let rig=Rig(pose,coat:o.coat)
                            for (i,paw) in pose.feet.enumerated() {
                                guard paw.planted else { planted[i]=nil; continue }
                                let toe=pet.center+rig.projectedToe(i)*u
                                if let anchor=planted[i] { drift=max(drift,simd_distance(toe,anchor)) }
                                else { planted[i]=toe; contacts+=1 }
                                down+=1
                            }
                            support=min(support,down)
                        } else { planted=[V2?](repeating:nil,count:4) }
                        if travel>4*u {
                            interrupted=true
                            if editor { pet.key(caret:pet.center) }
                            else { pet.context.window=window+V4(0,-66,0,-66) }
                        }
                    }
                }
                print("ledge",hz,editor,"walk",travel,"contacts",contacts,"support",support,"drift",drift,"takeoff",takeoff,"return",time)
                expect(travel>4*u && contacts>=6 && support>=2 && drift<0.08,
                       "four paws take turns on a level rim @\(hz), editor \(editor)")
                expect(dismounted && takeoff>0 && takeoff<0.65 && left && time<8 &&
                       !pet.needsWindow(o) && simd_distance(pet.center,start)<0.2*u,
                       "a moved frame or renewed typing ends the outing @\(hz), editor \(editor)")
            }
        }
        for coat in Coat.allCases {
            let opts=Options(size:84,coatIndex:coat.rawValue)
            let caret=V2(-760,524)
            var cat=Motion(companionSeed:11)
            cat.context.editor=field
            for _ in 0..<180 { cat.step(1/60,mouse:caret,bounds:area,options:opts) }
            cat.play(.perch)
            for _ in 0..<690 {
                cat.step(1/60,mouse:caret,bounds:area,options:opts)
                if cat.pose.activity.performance.content>0.86 { break }
            }
            precondition(cat.pose.activity.performance.content>0.86)
            cat.invite(true)
            var next: Pastime?, cleared=false
            for frame in 0..<540 {
                if frame%12==0 { cat.key(caret:caret) }
                cat.step(1/60,mouse:caret,bounds:area,options:opts)
                if cat.pastime != .perch, next == nil { next=cat.pastime }
                if frame>108 { precondition(cat.center.y>field.w) }
                if cat.wantsKeys && simd_distance(cat.center,caret)>3*u { cleared=true; break }
            }
            expect(next == .keyboard && cleared,
                   "from a seated editor perch straight to a clear typing position: \(coat)")
        }
        var pet=Motion(companionSeed:66)
        pet.context.editor=field
        for _ in 0..<180 { pet.step(1/60,mouse:pointer,bounds:area,options:o) }
        pet.key(caret:pointer)
        pet.play(.perch)
        pet.step(1/60,mouse:pointer,bounds:area,options:o)
        expect(pet.pastime == .edge,"use a screen-side peek instead of perching over recent input")
    }

    static func testBubbleModes() {
        let example=V2(520,430), caret=V2(870,670), display=V4(0,0,1400,900)
        for style in Bubbles.allCases {
            var o=Options()
            o.habits.bubbles=style
            var pet=Motion(companionSeed:17)
            pet.invite(true)
            var strokes=Set<V2>(), letters=Set<UInt8>(), visible=false
            for f in 0..<610 {
                if f%14==0 { pet.key(caret:caret,glyph:17) }
                pet.step(1/60,mouse:example,bounds:display,options:o)
                let pad=pet.pose.activity.keyboard
                if pad.press.x>0.9 { strokes.insert(pad.targets[0]) }
                if pad.press.y>0.9 { strokes.insert(pad.targets[1]) }
                if !pad.bubbles.isEmpty { visible=true }
                letters.formUnion(pad.bubbles.map(\.glyph))
            }
            switch style {
            case .letters: expect(strokes==[KeyLayout.key(17)!.center] && letters==[17],"identified Q consistently hits Q")
            case .hearts: expect(strokes.count>=10 && letters==[0],"anonymous beats vary their landing without revealing letters")
            case .off: expect(strokes.count>=10 && !visible,"paw motion continues with no bubbles")
            }
            o.habits.bubbles = .off
            pet.step(1/60,mouse:example,bounds:display,options:o)
            precondition(pet.pose.activity.keyboard.bubbles.isEmpty)
        }
        let practice=KeyboardPractice()
        practice.setActive(true)
        for i: UInt8 in 1...26 {
            let t=Float(i-1)*0.42
            _=practice.sample(t)
            practice.press(i,shifted:false)
            let hit=practice.sample(t+TinyKeyboard.contact).activity.keyboard
            let key=KeyLayout.key(i)!
            precondition(hit.press[key.paw] > 0.99 && hit.targets[key.paw]==key.center)
            let after=practice.sample(t+0.23).activity.keyboard
            precondition(after.press[key.paw]==0 && after.light[key.paw]>0.76)
        }
        practice.setActive(false)
        practice.press(17,shifted:false)
        expect(practice.sample(13).activity.keyboard.bubbles.isEmpty,
               "all A-Z keys light after contact and clear immediately on leaving practice")
    }
}
