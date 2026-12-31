import Foundation
import simd

extension Checks {
    static func testPatience() {
        let area=V4(0,0,1512,982), origin=V2(756,491)
        func path(_ t: Float) -> V2 {
            origin+V2(562*cos(t*3.14),348*sin(t*3.14))
        }
        func follower(_ o: Options) -> Motion {
            var m=Motion(companionSeed:545)
            m.place(at:origin,o)
            for _ in 0..<90 { m.step(1/60,mouse:origin,bounds:area,options:o) }
            return m
        }
        var thresholds: [Float] = []
        for nature in Temperament.allCases {
            var o=Options()
            o.nature=nature
            var onset: [Float] = []
            for hz: Float in [30,60,120] {
                var m=follower(o)
                let dt=1/hz
                for f in 0..<Int(12*hz) {
                    m.step(dt,mouse:path(Float(f)*dt),bounds:area,options:o)
                    if m.breakPart != nil { onset.append(Float(f)*dt); break }
                }
                expect(m.breakPart == .protest && m.independent && m.pose.run>0.61,
                       "a long pursuit can tire a \(nature) cat @\(hz)")
                let active=m
                var comparison=m
                var stopped=false, walked=false, sat=false, finished=false
                var huffs=0, peak: Float=0, distance: Float=0, seconds: Float=0
                var lastSulk: Float=0, steepest: Float=0
                for f in 0..<Int(17*hz) {
                    let old=m.center
                    if f == Int(hz*1.9) { m.scroll(18,enabled:true) }
                    m.step(dt,mouse:path(Float(f)*dt),bounds:area,options:o)
                    comparison.step(dt,mouse:origin,bounds:area,options:o)
                    let a=m.pose.activity.performance
                    let v=simd_distance(m.center,old)*hz
                    if m.cue == .huff { huffs += 1; m.cue=nil }
                    guard let part=m.breakPart else { finished=true; break }
                    if part == .protest { precondition(m.pose.activity.call == 0 && !m.pose.activity.calling) }
                    if f==Int(hz) { stopped = v<0.1 && a.sulk>0.93 }
                    peak = max(peak,a.sulk)
                    steepest = max(steepest,abs(a.sulk-lastSulk)*hz)
                    lastSulk = a.sulk
                    seconds += dt
                    if part == .leave {
                        distance += v*dt
                        if m.pose.walk > 0.83 && m.pose.run<0.15 && v>1.4*o.unit { walked=true }
                    }
                    if part == .relax && m.pose.sit>0.8 { sat=true }
                    precondition(v<o.topSpeed+1 && m.pose.tuck==0 && m.pose.wheelPaw.weight==0 && m.independent &&
                                 simd_distance(m.center,comparison.center)<0.06*o.unit)
                }
                expect(stopped && huffs==1 && peak>0.99 && steepest<4.2 && walked && sat && finished &&
                       seconds>8 && seconds<16 && distance>5*o.unit && !m.independent && !m.detached,
                       "brake, narrow eyes, huff, turn away, stroll and settle @\(hz) \(nature)")
                for _ in 0..<Int(6*hz) { m.step(dt,mouse:origin,bounds:area,options:o) }
                expect(simd_distance(m.center,origin)<3.95*o.unit,"resume the previous follow mode @\(hz)")
                for f in 0..<Int(12*hz) {
                    m.step(dt,mouse:path(Float(f)*dt),bounds:area,options:o)
                    precondition(m.breakPart==nil)
                }
                if hz == 60 && nature == .playful {
                    for action in 0..<6 {
                        var interrupted = active
                        var opts=o
                        for _ in 0..<66 { interrupted.step(dt,mouse:origin,bounds:area,options:o) }
                        switch action {
                        case 0: interrupted.recall()
                        case 1: interrupted.key(caret:origin)
                        case 2: interrupted.protectInput(true)
                        case 3: opts.habits.mode = .quiet
                        case 4: interrupted.lure(.feather)
                        default: interrupted.play(.yarn)
                        }
                        for _ in 0..<35 { interrupted.step(dt,mouse:origin,bounds:area,options:opts) }
                        expect(interrupted.breakPart==nil && (action != 3 || interrupted.detached) &&
                               (action != 4 || interrupted.currentLure == .feather) &&
                               (action != 5 || interrupted.pastime == .yarn),
                               "recall, input, mode and explicit play take priority \(action)")
                    }
                }
            }
            expect(onset.count==3 && onset.max()!-onset.min()!<0.21,"consistent patience at 30/60/120 Hz for \(nature)")
            thresholds.append(onset[1])
        }
        expect(thresholds[Temperament.playful.rawValue]-thresholds[Temperament.reserved.rawValue]>2.1,
               "personality changes pursuit patience")
        var lesson=LessonPlayer()
        var expressed=false, gone=false, returned=false
        for f in 0..<570 {
            let pose=lesson.sample(.patience,time:Float(f)/30,options:Options())
            if pose.activity.performance.sulk>0.94 { expressed=true }
            if expressed && lesson.breakPart == .leave && pose.walk>0.88 { gone=true }
            if gone && lesson.breakPart == nil { returned=true }
            if pose.clearance.w < -0.30 {
                precondition(simd_length(V2(pose.clearance.x,pose.clearance.y))<0.5*lesson.chaseSpan)
            }
        }
        expect(expressed && gone && returned,"the chase lesson plays the live escape, walk-off and return")
        for activity in 0...5 {
            var o=Options()
            o.habits.independent = activity != 0
            if activity==1 { o.habits.mode = .quiet }
            var m=follower(o)
            if activity==2 { m.button(0,down:true,at:origin) }
            if activity==3 { m.context.pointer = .text }
            for frame in 0..<760 {
                let t=Float(frame)/60
                let p=activity==4 ? path(1) : path(activity==5 ? t*0.08 : t)
                m.step(1/60,mouse:p,bounds:area,options:o)
                precondition(m.breakPart == nil)
            }
            expect(true,"no sulk on solo-off, quiet, dragging, editing, one fling or slow following \(activity)")
        }
    }

    static func testPlaytime() {
        var o = Options()
        o.habits.mode = .roam
        let u = o.unit
        let b = V4(-260,-48,1360,935)
        let origin = V2(545,290)
        for toy in Lure.allCases {
            var m=Motion(companionSeed:9)
            for _ in 0..<100 { m.step(1/60,mouse:origin,bounds:b,options:o) }
            let start=m.center
            let destination = start + (toy == .laser ? V2(3.15,-1.13) : V2(0.3,2.41))*u
            m.lure(toy)
            var seen=false, offered=false, leftFloor=false
            var endX: Float = 0
            for frame in 0..<800 {
                let point = leftFloor ? origin-V2(360,0) : destination
                m.step(1/60,mouse:point,bounds:b,options:o)
                if frame==24 { m.scroll(18,enabled:true) }
                precondition(m.pose.tuck==0 && m.pose.wheelPaw.weight==0)
                let a=m.pose.activity.performance
                if let actor=m.worldActor, actor.reveal>0.95 {
                    offered = actor.kind == (toy == .laser ? .laser : toy == .treat ? .fish : .feather)
                }
                switch toy {
                case .laser:
                    if a.leap>0.4 { leftFloor = true }
                    if leftFloor && a.land>0.83 {
                        seen=true
                        endX = m.center.x
                    }
                case .feather: seen = seen || a.beg>0.96 && a.reach.x>0.72
                case .treat: seen = seen || a.prayer>0.97
                }
                if seen && toy == .laser { m.key(caret:nil) }
                if m.currentLure == nil { break }
            }
            expect(offered && seen && m.currentLure == nil && m.worldActor == nil &&
                   (toy != .laser || endX>start.x+u),"real \(toy) play, finish landing, stop on typing or timeout")
        }
        // Cancel during anticipation, during flight, and by changing toys.
        for interruption in 0...3 {
            var m=Motion(companionSeed:9)
            for _ in 0..<100 { m.step(1/60,mouse:origin,bounds:b,options:o) }
            let start=m.center
            let destination=start+V2(3.15,-1.13)*u
            m.lure(.laser)
            var cancelled=false, landed=false, switched=false, covered=false
            var lastLeap: Float=0, afterCancel: Float=0, drop: Float=0
            for _ in 0..<360 {
                m.step(1/60,mouse:destination,bounds:b,options:o)
                let a=m.pose.activity.performance
                if cancelled {
                    drop=max(drop,lastLeap-a.leap)
                    afterCancel=max(afterCancel,a.leap)
                    landed = landed || a.land>0.92
                    if m.worldActor?.kind == .feather { switched=true; break }
                    covered = covered || m.pose.coverEyes>0.99
                    if interruption == 3 { precondition(m.worldActor == nil) }
                    if m.currentLure == nil && interruption<2 { break }
                } else if interruption == 0 ? (a.crouch>0.95 && a.wiggle < -0.88) : a.leap>0.68 {
                    switch interruption {
                    case 0: m.lure(nil)
                    case 1: m.key(caret:nil)
                    case 2: m.lure(.feather)
                    default: m.protectInput(true)
                    }
                    cancelled=true
                }
                lastLeap=a.leap
            }
            expect(cancelled && drop<0.18 && (interruption == 0 ? afterCancel == 0 && simd_distance(start,m.center)<0.02*u : landed) &&
                   (interruption != 2 || switched) && (interruption != 3 || covered),
                   "no late launch or broken landing on interruption \(interruption)")
        }
        var mind=Temper()
        mind.advance(1,appearanceIdentity:"official-3",asleep:false)
        mind.notice(.rally,nature:.playful)
        mind.notice(.rally,nature:.playful)
        expect(mind.excitement>0.96 && mind.favorites(.playful,mayApproach:true).contains(.yawn),
               "rounds can lead to a tired yawn")
        mind.notice(.fright,nature:.shy)
        expect(mind.wary==1 && mind.excitement<0.2,"surprise overrides excitement")
        mind.advance(120,appearanceIdentity:"official-3",asleep:true)
        expect(mind.wary<0.01 && mind.tired<0.01 && mind.favorites(.close,mayApproach:true).contains(.nuzzle),
               "mood fades and a close friend can ask for attention")
        mind.advance(1,appearanceIdentity:"official-2",asleep:false)
        expect(mind.alone<2 && mind.tired==0,"changing cats resets short-lived feelings")
        var firstCat = Options()
        firstCat.activeCustomCat = CustomCatRecipe(id:"one")
        var secondCat = firstCat
        secondCat.activeCustomCat?.id = "two"
        mind.advance(1,appearanceIdentity:firstCat.appearanceIdentity,asleep:false)
        mind.notice(.stroke,nature:.close)
        firstCat.activeCustomCat?.name = "桃桃"
        mind.advance(1,appearanceIdentity:firstCat.appearanceIdentity,asleep:false)
        expect(mind.comfort > 0.8 && firstCat.resolvedAppearance.identityKey == "custom-one","改昵称保留自己的心情")
        mind.advance(1,appearanceIdentity:secondCat.appearanceIdentity,asleep:false)
        expect(mind.comfort == 0 && mind.alone == 1,"切到同外观的另一只工坊猫不继承心情")
    }

    static func testCrossing() {
        let source=V4(0,0,1440,900)
        let cases:[V4]=[V4(1440,-231,4000,1209),V4(-1280,364,0,1164),
                        V4(-192,900,1458,1980),V4(320,-960,1600,0),
                        V4(1440,900,3360,1980),V4(1440,895,3360,1975),
                        V4(-1918,900,2,1980),V4(1440,-1076,3360,4)]
        var o=Options()
        o.habits.independent=false
        let start=V2(510,420)
        for target in cases {
            let destination=V2(target.x+221,target.y+294)
            var m=Motion(companionSeed:71)
            m.place(at:start,o)
            for _ in 0..<200 { m.step(1/60,mouse:start,bounds:source,options:o) }
            var elapsed=0, stride:Float=0
            var arrived=false
            for _ in 0..<720 {
                m.route(from:source,to:target,toward:destination,options:o)
                let old=m.center
                m.step(1/120,mouse:destination,bounds:source,options:o)
                elapsed+=1
                stride=max(m.pose.run,stride)
                precondition(simd_distance(m.center,old)<=o.topSpeed/120+0.01)
                if let link=m.crossing,link.signedDistance(m.center)>3.2*o.unit {
                    let uv=link.positionInDestination(m.center)
                    let pt=V2(target.x,target.y)+uv*V2(target.z-target.x,target.w-target.y)
                    let phase=m.pose.phase, yaw=m.pose.yaw, velocity=m.velocity
                    m.enterDisplay(at:pt,mouse:destination)
                    precondition(m.pose.phase==phase && m.pose.yaw==yaw && m.velocity==velocity &&
                        abs(pt.x-(old.x+link.translation.x))<o.topSpeed/120+0.01 &&
                        abs(pt.y-(old.y+link.translation.y))<o.topSpeed/120+0.01)
                    arrived=true
                    break
                }
            }
            expect(arrived && elapsed>55 && stride>0.7 && m.crossing==nil,
                   "run all the way to the seam without resetting cadence \(target)")
            for _ in 0..<420 {
                let old=m.center
                m.step(1/60,mouse:destination,bounds:target,options:o)
                precondition(simd_distance(m.center,old)<=o.topSpeed/60+0.01)
            }
            expect(simd_distance(m.center,destination)<o.unit*4,"arrival follows the real pointer \(target)")
        }
        let point=V2(1577,390)
        var m=Motion(companionSeed:21)
        m.place(at:start,o)
        for _ in 0..<300 {
            m.route(from:source,to:cases[0],toward:point,options:o)
            m.step(1/60,mouse:point,bounds:source,options:o)
            if m.center.x>=1439 { break }
        }
        let edge=m.center
        m.route(from:source,to:nil,toward:start,options:o)
        m.step(1/60,mouse:start,bounds:source,options:o)
        expect(edge.x>1438 && m.crossing==nil && simd_distance(m.center,edge)<o.topSpeed/60+0.01,
               "turning back at the seam does not snap to a margin")
        o.habits.mode = .roam
        m.place(at:start,o)
        m.route(from:source,to:cases[0],toward:point,options:o)
        expect(m.crossing==nil,"free roaming stays on its own screen")
    }

    static func testOffice() {
        let screens = [V4(0,0,1920,1080),V4(-1512,192,0,1174)]
        var rules = DeskRules()
        let old = try! JSONDecoder().decode(DeskRules.self,from:Data(#"{"language":0,"shortcut":true,"fullscreen":false,"applications":{}}"#.utf8))
        expect(old.shortcut && old.shortcutKey == nil && ShortcutBinding.standard.label == "⌃⌥M" &&
               !old.detectsMeeting(["us.zoom.xos"]) && old.lowPowerCap30 == nil,"旧办公偏好保留默认快捷键，会议和省电默认关闭")
        var updated = old
        updated.shortcutKey = ShortcutBinding(keyCode:35,modifiers:768,label:"⇧⌘P")
        updated.autoHideInMeeting = true
        updated.lowPowerCap30 = true
        precondition(updated.detectsMeeting(["us.zoom.xos"]) && !updated.detectsMeeting(["us.zoom.xos.beta"]))
        updated.meetingList["us.zoom.xos"] = nil
        updated.meetingList["test.meeting"] = "Meeting"
        let restored = try! JSONDecoder().decode(DeskRules.self,from:JSONEncoder().encode(updated))
        expect(restored == updated && restored.detectsMeeting(["test.meeting"]) && !restored.detectsMeeting(["us.zoom.xos"]),
               "自定义组合键与会议名单增删按完整 Bundle ID 往返")
        for fps in [12,30,60,120] {
            precondition(DeskRules.renderRate(fps,cap:true,conserving:true) == min(30,fps))
            precondition(DeskRules.renderRate(fps,cap:false,conserving:true) == fps)
            precondition(DeskRules.renderRate(fps,cap:true,conserving:false) == fps)
        }
        expect(true,"电池或低电量只降低上限，保留打盹 12 fps，接电后恢复")
        expect(!rules.shouldHide(appID:nil,window:screens[0],displays:screens),"office exclusions default off")
        rules.applications["example.video"] = "Presenter"
        expect(rules.shouldHide(appID:"example.video",window:nil,displays:screens) &&
               !rules.shouldHide(appID:"example.video.foo",window:nil,displays:screens),
               "foreground exclusion uses exact app id, no window metadata required")
        rules.fullscreen=true
        expect(rules.shouldHide(appID:nil,window:screens[1],displays:screens) &&
               rules.shouldHide(appID:nil,window:V4(0.5,0.1,1920,1079.5),displays:screens) &&
               !rules.shouldHide(appID:nil,window:V4(0,0,1920,1056),displays:screens) &&
               !rules.shouldHide(appID:nil,window:V4(-1400,192,112,1174),displays:screens),
               "distinguish a fullscreen display from a zoomed or spanning window")
        var pause = PauseState()
        pause.meetingManual = true
        pause.meetingAuto = true
        pause.meetingManual = false
        precondition(pause.hidden && pause.suppressesBubbles)
        pause.meetingAuto = false
        expect(!pause.hidden && !pause.suppressesBubbles,"会议手动和自动隐身互不覆盖，解除后同时恢复气泡")
        pause.manual=true
        pause.automatic=true
        pause.automatic=false
        expect(pause.hidden,"leaving a meeting never clears a manual pause")
        pause.automatic=true
        pause.manual=false
        expect(pause.hidden,"a shortcut cannot override automatic protection")
        let data=try! JSONEncoder().encode(rules)
        let read=try! JSONDecoder().decode(DeskRules.self,from:data)
        expect(read == rules,"save only user-selected office preferences")
        expect(Coat.allCases.count==14 && Coat.allCases.allSatisfy { $0.rawValue == $0.traits.pattern.rawValue },
               "Li Hua extends the thirteen stored pattern IDs")
        var o=Options()
        let legacy=try! JSONDecoder().decode(Options.self,from:JSONEncoder().encode(o))
        expect(legacy.accessory==nil && legacy.decoration == .none,"old documents open with no accessory")
        for cat in Coat.allCases {
            o.coatIndex=cat.rawValue
            for tag in Accessory.allCases {
                o.decoration=tag
                let header=Rig(Pose(),coat:cat).uniforms(o,pixels:256)
                precondition(header[44].w==Float(tag.rawValue) && header.count==373)
            }
        }
        expect(o.decoration == .bow && o.coat == .lihua && Coat.lilac.rawValue == 12,"accessory ID travels through slot 44 in the 373-vector ABI")
        let p = Pose()
        let short=Rig(p,coat:.toast)
        let regular=Rig(p,coat:.apricot)
        expect(short.chest.y<regular.chest.y-0.16 && short.head.y<regular.head.y-0.12,
               "short legs lower the shoulders and head together")
    }

    static func testBirdHunt() {
        let area=V4(-1512,40,0,1022)
        for hz: Float in [30,60,120] {
            for coat in [Coat.apricot,.ginkgo,.toast,.lilac,.lihua] {
                let o=Options(size:coat == .toast ? 56 : coat == .lilac ? 136 : 86,coatIndex:coat.rawValue)
                let u=o.unit, dt=1/hz
                let pointer=V2(coat == .apricot || coat == .toast ? -1380 : -134,524)
                var cat=Motion(companionSeed:47)
                for _ in 0..<Int(3*hz) { cat.step(dt,mouse:pointer,bounds:area,options:o) }
                cat.play(.birdHunt)
                var perch: V2?, takeoff: V2?, landing: V2?, jumpFrame: Int?, flightFrame: Int?
                var ground=0, peck=false, frames=0, stable=0, steps=0
                var chirps=0, flaps=0, sighs=0, jumps=0
                var peak: Float=0, run: Float=0, prowl: Float=0, sag: Float=0
                var flew=false, exhaled=false, arrived=false, done=false, airborne=false
                var cancelOnGround: Motion?, cancelInAir: Motion?
                var freezes=[Float](), freeze: Float=0, dash: Float=0
                var lowPose=[Bool](repeating:false,count:2)
                var support: [V2]?, maxSlip: Float=0, hipLeft: Float=0, hipRight: Float=0
                var swings=0, hipSide: Float=0, raised=false, reaches=false
                var clearance: Float=canvasSpan, closest: Float=canvasSpan
                for i in 0..<Int(hz*31) {
                    let before=cat.center, feet=cat.pose.feet
                    cat.cue=nil
                    cat.step(dt,mouse:pointer,bounds:area,options:o)
                    guard let bird=cat.worldActor else {
                        if perch != nil && !cat.independent { done=true; break }
                        continue
                    }
                    precondition(bird.kind == .bird)
                    if perch==nil { perch=bird.position }
                    if cat.cue == .chirp { chirps+=1 }
                    if cat.cue == .rustle { flaps+=1 }
                    if cat.cue == .huff { sighs+=1 }
                    let p=cat.pose, a=p.activity.performance
                    let speed=simd_distance(cat.center,before)/(dt*u)
                    precondition(speed<=o.topSpeed/u+0.03 && p.visibleClearance.w==0)
                    precondition(bird.position.x>=area.x && bird.position.x<=area.z &&
                                 bird.position.y>=area.y && bird.position.y<=area.w)
                    if speed<0.015 && a.flatten>0.75 && peak==0 {
                        freeze+=dt
                        if a.flatten>0.96 && a.haunch<0.05 && p.plantWeight>0.98 && freezes.count<2 {
                            let r=Rig(p,coat:coat)
                            let elbows=r.limbs.prefix(2).allSatisfy {
                                $0.bend.z < $0.socket.z-0.21 && $0.ankle.z > $0.socket.z+0.26 && $0.bend.y<0.34
                            }
                            let knees=r.limbs.suffix(2).allSatisfy {
                                $0.bend.z > $0.socket.z+0.17 && $0.bend.z > $0.ankle.z+0.25
                            }
                            if r.head.y<0.87 && r.chest.y<0.58 && r.hip.y<0.74 && elbows && knees {
                                lowPose[freezes.count]=true
                            }
                        }
                        if abs(a.wiggle)>0.31 {
                            let r=Rig(p,coat:coat)
                            let points=(0..<2).map { cat.center+r.projectedToe($0)*u }
                            if let support {
                                for j in 0..<2 { maxSlip=max(maxSlip,simd_distance(points[j],support[j])) }
                            } else { support=points }
                            hipLeft=min(hipLeft,r.hip.x)
                            hipRight=max(hipRight,r.hip.x)
                            if r.hip.y>r.chest.y+0.45 { raised=true }
                            if a.wiggle*hipSide<0 { swings+=1 }
                            hipSide=a.wiggle
                        }
                    } else if freeze>0 {
                        freezes.append(freeze)
                        freeze=0
                    }
                    if a.dart>0.6 && freezes.count==1 { dash=max(dash,speed) }
                    if a.leap>0.95 {
                        let r=Rig(p,coat:coat), tips=r.pack(o,pixels:256)[11]
                        clearance=min(clearance,canvasSpan*0.5-max(tips.y,tips.w)-0.21)
                        reaches = reaches || (r.limbs.prefix(2).allSatisfy { $0.toe.z>2.1 && $0.toe.y>1.2 } &&
                            r.limbs.suffix(2).allSatisfy { $0.toe.z < -1.23 })
                    }
                    if let depth=bird.peck {
                        precondition(!flew && bird.position==perch)
                        ground+=1
                        peck = peck || depth>0.96
                        if a.prowl<0.20 { run=max(run,speed) }
                        if a.prowl>0.91 && speed>0.7 && p.plantWeight>0.9 {
                            if cancelOnGround==nil { cancelOnGround=cat }
                            prowl=max(prowl,speed)
                            frames+=1
                            for leg in 0..<min(feet.count,p.feet.count) where p.feet[leg].planted {
                                if feet[leg].planted {
                                    let old=before+feet[leg].offset*u
                                    if simd_distance(old,cat.center+p.feet[leg].offset*u)<0.02 { stable+=1 }
                                } else { steps+=1 }
                            }
                        }
                        if a.coil>0.65 && a.leap==0 {
                            if let takeoff { precondition(simd_distance(takeoff,cat.center)<0.012*u) }
                            takeoff=cat.center
                        }
                    } else {
                        if flightFrame==nil { flightFrame=i }
                        if a.leap>0 {
                            let airborneRig=Rig(p,coat:coat)
                            for paw in 0..<2 {
                                let point=cat.center+airborneRig.projectedToe(paw)*u
                                closest=min(closest,simd_distance(point,bird.position)/u)
                            }
                        }
                        flew=true
                        if a.leap>0.96 && cancelInAir==nil { cancelInAir=cat }
                        if a.land>0.91 {
                            arrived=true
                            landing=cat.center
                            precondition(bird.position.y>perch!.y+2.1*u)
                        }
                        sag=max(sag,a.regret)
                        if a.regret>0.95 { exhaled = p.sit>0.9 && bird.reveal==0 && a.leap==0 }
                    }
                    if a.leap>0 && jumpFrame==nil { jumpFrame=i }
                    if a.leap>0.2 && !airborne { jumps+=1 }
                    airborne=a.leap>0.2
                    peak=max(peak,a.leap)
                }
                let label="\(coat) @\(Int(hz))"
                expect(ground>Int(hz) && peck && frames>Int(hz*0.30) && stable>frames &&
                       steps>=2 && prowl<3.6 && run>prowl && takeoff != nil,
                       "ground pecks, decelerate and stalk on support paws \(label)")
                expect(freezes.count==2 && freezes[0]>0.38 && freezes[1]>0.65 && dash>5.8 && run>dash &&
                       lowPose.allSatisfy { $0 },"two distinct rushes and low stops, elbows back and knees folded \(label)")
                expect(raised && hipLeft < -0.18 && hipRight>0.18 && swings>=2 && support != nil && maxSlip<0.08,
                       "wind up over fixed front paws, rocking the hips only \(label)")
                expect(reaches && clearance>0.025 && closest>0.95 && closest<2.4,
                       "extend the legs, frame the ears and narrowly miss the bird \(label)")
                let delay=Float((flightFrame ?? 0)-(jumpFrame ?? 9999))*dt
                expect(delay>0.05 && delay<0.15 && jumps==1 && peak>0.97 && arrived && exhaled &&
                       sag>0.98 && chirps==1 && flaps==1 && sighs==1 && done && cat.worldActor==nil,
                       "launch first, bird escapes, paws land, ears fall and one sigh \(label)")
                guard let origin=perch,let end=landing,let mark=takeoff,let walk=cancelOnGround,let air=cancelInAir
                else { preconditionFailure("bird sequence truncated") }
                expect(simd_distance(end,origin)<1.9*u && simd_distance(mark,end)>1.5*u,
                       "commit to the empty patch with no flight retarget \(label)")
                for (jumping,initial) in [(false,walk),(true,air)] {
                    var interrupted=initial, landed=false, extra=false
                    interrupted.recall()
                    for _ in 0..<Int(18*hz) {
                        interrupted.step(dt,mouse:pointer,bounds:area,options:o)
                        let a=interrupted.pose.activity.performance
                        if a.land>0.9 { landed=true }
                        if !jumping && a.leap>0 { extra=true }
                        if !interrupted.independent { break }
                    }
                    precondition(landed==jumping && !extra && !interrupted.independent && interrupted.worldActor==nil)
                }
            }
            expect(true,"recall on approach and in midair without a stranded bird @\(hz)")
        }
        for coat in [Coat.apricot,.ginkgo,.toast,.lilac,.opal] {
            var preview=PreviewCycle(options:Options(coatIndex:coat.rawValue),demo:.birdHunt)
            var room: Float = 5, samples=0
            for k in 0..<330 {
                let p=preview.sample(Float(k)/30)
                guard p.activity.performance.prowl>0.52 else { continue }
                let rig=Rig(p,coat:coat)
                for node in rig.tail {
                    let q=project3D(rig.worldPt(V3(node.x,node.y,node.z)))
                    let portrait=preview.span*0.5-max(abs(q.x),abs(q.y))
                    let desktop=canvasSpan*0.5-max(abs(q.x-p.framingX),abs(q.y))
                    room=min(room,min(portrait,desktop)-node.w-0.08)
                }
                samples+=1
            }
            expect(samples>45 && room>0.065,"stalking tail fits both desktop and preview for \(coat)")
        }
        let small=BirdHunt(from:V2(-57,-53),near:V2(-50,-40),low:V2(-55,-50),high:V2(-55,-50),
                           screen:V4(-100,-100,-10,0),unit:50)
        expect(small.yaw.isFinite && small.approach == small.landing && small.pace(from:small.landing,normal:12).isFinite,
               "clamped bird perch on a tiny work area")
    }

    static func testTogether() {
        testBirdHunt()
        let screen=V4(0,0,1512,982), mouse=V2(686,475)
        for role in [PointerRole.hand,.text,.precision] {
            for h in [30,60,120] {
                let dt=1/Float(h)
                for style in HoverStyle.allCases {
                    var cat=Motion(companionSeed:2)
                    var o=Options(coatIndex:Coat.ginkgo.rawValue)
                    o.hoverStyle=style
                    for _ in 0..<(3*h) { cat.step(dt,mouse:mouse,bounds:screen,options:o) }
                    let target=cat.center+V2(0.06,0.22)*o.unit
                    let facing=cat.yaw
                    cat.context.pointer=role
                    var active=false
                    for i in 0..<(h*3) {
                        cat.step(dt,mouse:target,bounds:screen,options:o)
                        if i<h/2 {
                            precondition(abs(wrap(cat.yaw-facing))<0.16,"a nearby target must not spin a seated cat \(h) \(role) \(style) \(i) \(facing) \(cat.yaw)")
                        }
                        if Float(i)*dt<0.42 { precondition(cat.pose.visibleClearance.w==0) }
                        if cat.pose.visibleClearance.w>0.99 { active=true }
                        precondition(cat.pose.opacity==1)
                    }
                    expect(active==(style != .solid) && cat.pose.visibleClearance.w==0 &&
                           simd_distance(cat.center,target)>3.6*o.unit,
                           "stay facing the user and yield on foot: \(role) \(style) @\(h)")
                }
            }
        }
        for coat in [Coat.ginkgo,.opal] {
            for style in [HoverStyle.eraser,.outline] {
                var o=Options(coatIndex:coat.rawValue)
                o.habits.independent=false
                o.hoverStyle=style
                o.hoverDelay = .quick
                var cat=Motion(companionSeed:18)
                for _ in 0..<(60*15) {
                    cat.step(1/60,mouse:mouse,bounds:screen,options:o)
                    precondition(cat.pose.opacity==1 && cat.pose.visibleClearance.w==0)
                }
                expect(cat.pose.sleep>0.95,"a long-haired cat sleeping by a stationary pointer stays whole \(coat) \(style)")
            }
        }
        let old=Options(size:109,coatIndex:Coat.ginkgo.rawValue)
        let previous=try! JSONEncoder().encode(old)
        let defaults=try! JSONDecoder().decode(Options.self,from:previous)
        expect(defaults.hoverStyle == .solid && defaults.hoverDelay == .normal && defaults == old,
               "earlier preferences default to a solid coat without changing the cat")
        for style in HoverStyle.allCases {
            for delay in HoverDelay.allCases {
                var next=old
                next.hoverStyle=style
                next.hoverDelay=delay
                let stored=try! JSONEncoder().encode(next)
                let loaded=try! JSONDecoder().decode(Options.self,from:stored)
                precondition(loaded==next && loaded.hoverStyle==style && loaded.hoverDelay==delay)
            }
        }
        expect(true,"hover styles and timings persist independently")
        testOffice()
        testPatience()
        testCrossing()
        testPlaytime()
        let frame = V4(0,0,1512,982)
        let cursor = V2(640,460)
        for hz: Float in [30,60,120] {
            var o = Options()
            o.nature = .playful
            o.size = hz == 60 ? 184 : hz == 30 ? 56 : 86
            let u = o.unit
            var m = Motion(companionSeed:5)
            func tick(_ point: V2) { m.step(1/hz,mouse:point,bounds:frame,options:o) }
            for _ in 0..<Int(13*hz) { tick(cursor) }
            let home = m.center
            let end = home+V2(0.91,-0.47)*u
            var sounds=0, flick: Float = 0
            for f in 0..<Int(3*hz) {
                tick(cursor+(end-cursor)*min(1,Float(f)/(hz*2)))
                if m.cue == .purr { sounds += 1 }
                m.cue = nil
                flick = max(flick,m.pose.touchedEar.y)
            }
            expect(sounds == 1 && flick>0.94 && m.pose.sleep>0.99 && simd_distance(m.center,home)<0.1,
                   "a slow stroke leaves the nap in place at \(hz) Hz")
            let far = cursor+V2(-220,0)
            for _ in 0..<Int(4*hz) { tick(far) }
            expect(m.pose.sleep<0.01 && simd_distance(m.center,home)>u,"wake normally after leaving the nap")
            let spot = m.center
            var chin=false, roll=false, hug=false, release=false
            var heel1: Float = 0, heel2: Float = 0
            var peak: Float = 0
            for f in 0..<Int(hz*6) {
                let t=Float(f)/hz
                var p=V2(0.66*sin(m.pose.yaw)+0.41*sin(min(1.69,t)*5.64),0.78)
                p.y -= 1.21*smooth(1.58,2.41,t)
                if t>2.46 { p.x += 0.62*sin((t-2.46)*8) }
                let old=m.pose.activity.performance.pet
                tick(spot+p*u)
                let a=m.pose.activity.performance
                peak = max(peak,abs(a.pet-old)*hz)
                if a.chin>0.66 { chin=true }
                if a.rollChest>0.9 && chin { roll=true }
                if a.embrace>0.8 && roll {
                    hug=true
                    heel1=max(heel1,a.kick.x-a.kick.y)
                    heel2=max(heel2,a.kick.y-a.kick.x)
                }
                if hug && a.embrace == 0 { release=true }
            }
            expect(chin && roll && hug && release && heel1>0.7 && heel2>0.7 && peak<6.5,
                   "head to flank, arms then alternating kicks, smooth release")
        }
        for lesson in [PlayLesson.cuddle,.nap,.pass] {
            var demo=LessonPlayer(), peak: Float=0
            for frame in 0..<380 {
                let p=demo.sample(lesson,time:Float(frame)/60,options:Options())
                let value = lesson == .pass ? Float(demo.passes)/2 : lesson == .nap ? p.touchedEar.y : p.activity.performance.embrace
                peak = max(peak,value)
            }
            expect(peak>0.94,"the isolated lesson triggers the real response for \(lesson)")
        }
        for mode in Company.allCases {
            var o = Options()
            o.habits.mode = mode
            o.nature = .playful
            let u=o.unit
            var m=Motion(companionSeed:5)
            m.step(1/60,mouse:cursor,bounds:frame,options:o)
            m.play(.yarn)
            var previous: WorldActor?
            var count=0, hitFrame = -100, passedBack=false, ended=false, maxStep: Float=0
            var pointer=cursor
            for f in 0..<1800 {
                if let ball=m.worldActor {
                    let d: Float = ball.position.x>m.center.x ? 1 : -1
                    if let previous, m.rallyCount>0 {
                        maxStep=max(maxStep,simd_distance(ball.position,previous.position)/u)
                    }
                    previous=ball
                    if m.rallyCount>0 && d*ball.velocity.x>0 { passedBack=true }
                    if m.rallyCount>count { count=m.rallyCount; hitFrame=f }
                    if count<2 && f-hitFrame>30 && d*ball.velocity.x>0 {
                        let target=ball.position-V2(d*0.18*u,0)
                        if simd_distance(pointer,ball.position)>u*3 {pointer=ball.position+V2(d*2.73*u,0)}
                        else {
                            let delta=target-pointer
                            pointer += delta*min(1,0.16*u/max(0.01,simd_length(delta)))
                        }
                    } else if count>0 { pointer=cursor }
                } else if count>0 && m.pastime == nil { ended=true; break }
                m.step(1/60,mouse:pointer,bounds:frame,options:o)
            }
            expect(count==2 && passedBack && ended && maxStep<0.66,"two passes then resume the solo game in \(mode)")
        }
        let ball=WorldActor(kind:.yarn,position:V2(3,0),scale:1)
        for (from,to,enabled) in [(V2(3,0),V2(3,0),true),(V2(6,0),V2(3,0),true),
                                   (V2(3.3,0),V2(3.2,0),false),(V2(3.1,0),V2(3.3,0),true)] {
            let brush=Brush(to,from:from,center:.zero,unit:1,dt:1/60,enabled:enabled)
            expect(!YarnRally.meets(brush,ball:ball,center:.zero,side:1),
                   "ignore idle, fling, held drag and coasting cursor")
        }
        for (kind,progress,unchanged) in [(WorldActorKind.box,Float(1),true),(.litter,0,true),(.litter,0.9,false),
                                         (.bowl,1,false),(.water,1,true),(.water,0.8,false),(.yarn,1,false),(.butterfly,1,false)] {
            var a=WorldActor(kind:kind,position:.zero,progress:progress)
            let b=a
            a.phase += 0.1
            a.position.x += 3
            a.opacity = 0.4
            expect(a.sameDrawing(as:b) == unchanged,"reuse only static ink for \(kind) / \(progress)")
        }
    }
}
