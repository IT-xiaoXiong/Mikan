import Foundation
import simd

@main struct Checks {
    static var passed = 0
    static func expect(_ truth: Bool, _ reason: String) {
        guard truth else { print("FAILED",reason); exit(1) }
        print("PASS",reason)
        passed += 1
    }
    static func testLocomotion() throws {
        let o=Options(), b=V4(0,0,1512,982)
        var m=Motion()
        var cursor=V2(520,300)
        let dt:Float=1/60
        func advance(_ n:Int) {
            for _ in 0..<n { m.step(dt,mouse:cursor,bounds:b,options:o) }
        }
        advance(60)
        let atRest=m.center
        cursor.x+=1
        advance(9)
        expect(simd_distance(m.center,atRest)<9,"one point correction does not orbit the cursor")
        for _ in 0..<90 { cursor.y+=4; advance(1) }
        expect(m.center.y < cursor.y - 1.55*o.unit && cos(m.pose.yaw) < -0.96,"approach upward from below")
        advance(17)
        expect(m.center.y < cursor.y - 1.51*o.unit,"brief pause before pivoting")
        var maxAngle:Float=0
        var sideStep:Float=0
        var turnSteps:Float=0
        var drift:Float=0
        for _ in 0..<69 {
            let old=m.pose.yaw, point=m.center
            advance(1)
            maxAngle=max(maxAngle,abs(wrap(m.pose.yaw-old)))
            sideStep=max(sideStep,m.center.x-cursor.x)
            turnSteps=max(turnSteps,m.pose.walk)
            drift=max(drift,simd_distance(point,m.center))
        }
        expect(sideStep > o.unit*1.6 && turnSteps>0.75,"take steps around the right of the hotspot")
        expect(m.center.x>cursor.x+0.73*o.unit && m.center.y>cursor.y+1.46*o.unit && sin(m.pose.yaw)<0,
               "finish above and right with head toward cursor")
        expect(maxAngle<0.13 && drift<o.unit*0.36,"no angle snap or position jump on settling")
        advance(90)
        let settled=m.center
        advance(100)
        expect(m.pose.sit>0.98 && simd_distance(m.center,settled)<0.5,"sit after turn and hold position")
        cursor=V2(220,434)
        m=Motion()
        advance(10)
        for _ in 0..<80 { cursor.x+=7; advance(1) }
        let running=Rig(m.pose)
        let runHeight=running.tail[12].y-running.tail[0].y
        expect(m.pose.run>0.88 && runHeight<1.15,"lower tail in a sprint")
        for _ in 0..<15 { cursor.y+=5; advance(1) }
        expect(abs(m.pose.tailLag[11])>abs(m.pose.tailLag[0])+0.15,"tail tip turns after the base")
        advance(19)
        let raised=Rig(m.pose)
        expect(raised.tail[12].y-raised.tail[0].y>runHeight+0.30,"tail comes back up after braking")
        cursor=V2(1505,451)
        advance(170)
        expect(m.center.x<cursor.x-1.4*o.unit && sin(m.pose.yaw)>0,"mirror rest position at right display edge")
        var p=Pose()
        p.walk=1
        p.phase=0.15
        p.stride=1.96
        let first=Rig(p).limbs[0].toe
        p.phase += 0.09
        let next=Rig(p).limbs[0].toe
        expect(abs((first.z-next.z)-0.09*p.stride)<0.001 && abs(first.y-next.y)<0.0001,
               "support paw compensates travel")
        p.run=1
        p.phase=0.486
        let extensionPose=Rig(p)
        p.phase=0.01
        let collection=Rig(p)
        let reach=extensionPose.limbs[0].toe.z-extensionPose.limbs[2].toe.z
        expect(reach>2.2 && reach>collection.limbs[0].toe.z-collection.limbs[2].toe.z+1.0,
               "stretch and gather on the bound")
    }
    static func testContacts() {
        var o=Options()
        o.size=94
        let bounds=V4(0,0,1450,900)
        for hz in [30,60,120] {
            let dt:Float = 1/Float(hz)
            for path in ["walk","reverse","turn","unprompted return"] {
                var m=Motion()
                var anchors=[V2?](repeating:nil,count:4)
                var maxSlide:Float=0, maxReach:Float=0, maxLift:Float=0
                var support=4, contacts=0, frames=0
                for f in 0..<(6*hz) {
                    let t=Float(f)*dt
                    let up=smooth(0.22,1.12,t)
                    let approach=path == "unprompted return" ? 0 : sat((t-1.51)/2.16)
                    let mouse=path == "walk" ? V2(810-56*max(0,t-0.35),370)
                        : V2(581+8*approach,326+132*up-91*approach)
                    m.step(dt,mouse:mouse,bounds:bounds,options:o)
                    let observe: Bool
                    switch path {
                    case "walk": observe = t>1.3 && t<5.9
                    case "reverse": observe = t>2.14 && t<3.64
                    case "turn": observe = t>=4.40 && t<=5.64
                    default: observe = t>=1.74 && t<=2.65
                    }
                    if !observe { continue }
                    frames += 1
                    let rig=Rig(m.pose)
                    var grounded=0
                    for (i,paw) in m.pose.feet.enumerated() {
                        let leg=rig.limbs[i]
                        maxReach=max(maxReach,simd_distance(leg.socket,leg.toe))
                        maxLift=max(maxLift,paw.lift)
                        if paw.planted {
                            // Measure the actual toe after all IK, yaw, tilt and
                            // squash, independently of its intended contact point.
                            let point=m.center + rig.projectedToe(i)*o.unit
                            if let start=anchors[i] { maxSlide=max(maxSlide,simd_distance(start,point)) }
                            else { anchors[i]=point; contacts+=1 }
                            grounded+=1
                        } else { anchors[i]=nil }
                    }
                    support=min(support,grounded)
                }
                expect(frames>0 && support>=2 && contacts>=8 && maxLift>0.15,
                       "\(path) alternates paws with continuous support @\(hz)")
                expect(maxSlide<0.08 && maxReach<1.45,
                       "\(path) holds screen contacts without overstretching @\(hz)")
            }
        }
    }

    static func testWakePose() {
        let o=Options(), b=V4(0,0,1512,982), mouse=V2(650,372)
        var m=Motion()
        for _ in 0..<720 { m.step(1/60,mouse:mouse,bounds:b,options:o) }
        let nap=Rig(m.pose)
        expect(nap.head.y<0.81 && nap.head.z-nap.hip.z>1.77 &&
               nap.tail[12].z>nap.hip.z && nap.tail[12].y<0.46,
               "rest on forepaws with the tail curled forward")
        m.arouse()
        var poses=[Rig]()
        var tip=nap.tail[12], maxStep:Float=0
        for f in 1...119 {
            m.step(1/120,mouse:mouse,bounds:b,options:o)
            let rig=Rig(m.pose)
            maxStep=max(maxStep,simd_distance(tip,rig.tail[12]))
            tip=rig.tail[12]
            if [12,48,96,119].contains(f) { poses.append(rig) }
        }
        expect(maxStep<0.27, "uncurl the tail without a single-frame flip")
        let peek=poses[0], bow=poses[1], gather=poses[2], stand=poses[3]
        expect(peek.blink<0.5 && peek.head.y>nap.head.y+0.2 && peek.hip.y<0.7,
               "open eyes and raise chin before lifting the hips")
        expect(bow.hip.y-bow.chest.y>0.73 && bow.limbs[0].toe.z>2.15 &&
               bow.limbs[0].toe.y<0.21 && bow.tail[12].y>bow.hip.y+1.85,
               "reach forward on the floor with low shoulders and a raised tail")
        expect(gather.midCtl.y>stand.midCtl.y+0.25 && gather.limbs[0].toe.z<0.9,
               "round the back and gather the paws before departure")
        for corner in [V2(0,981),V2(1511,981),V2(0,0),V2(1511,0)] {
            var edge=Motion()
            var big=o
            big.size=184
            for _ in 0..<720 { edge.step(1/60,mouse:corner,bounds:b,options:big) }
            let bed=edge.center
            edge.arouse()
            var margin: Float = 100
            for _ in 0..<115 {
                edge.step(1/120,mouse:corner,bounds:b,options:big)
                let rig=Rig(edge.pose)
                let tail=rig.tail[12]
                let tip=rig.projectedTailTip()
                let padding=V2(repeating:tail.w+0.175)
                let upper=bed+(tip+padding)*big.unit
                let lower=bed+(rig.projectedToe(0)-V2(repeating:0.41))*big.unit
                margin=min(margin,b.w-upper.y,lower.y)
            }
            expect(margin>0 && simd_distance(edge.center,bed)<0.1, "space for tail and forepaws at \(corner)")
        }
        expect(stand.tail[12].w>stand.tail[0].w*0.65 && stand.chest.z-stand.hip.z>1.18,
               "rounded tail tip and long flexible torso")
    }

    static func testToy() {
        let b = V4(0,0,1512,982)
        for hz in [30,60,120] {
            var m = Motion()
            let o = Options(), dt = 1/Float(hz)
            var mouse = V2(615,370)
            func advance(_ frames:Int) {
                for _ in 0..<frames { m.step(dt,mouse:mouse,bounds:b,options:o) }
            }
            advance(hz)
            for _ in 0..<hz { mouse.y += 220 * dt; advance(1) }
            advance(hz/3)
            let original = m.center
            let originalHeading = m.yaw
            var nearest:Float = 1e3, rotation:Float = 0, fastest:Float = 0
            var planted = false
            for i in 0..<(2*hz) {
                mouse.y -= dt * 1.72 * o.unit
                mouse.x += dt * 0.08 * o.unit
                let old = m.yaw
                advance(1)
                if i == hz/4 {
                    expect(simd_distance(original,m.center) < 1.8, "watch the approaching toy before moving @\(hz)")
                }
                nearest = min(nearest,simd_distance(mouse,m.center))
                rotation += abs(wrap(m.yaw-old))
                fastest = max(fastest,simd_length(m.velocity))
                if m.pose.backing > 0.95 && m.pose.walk > 0.85 && m.pose.backwardStride.y < -0.45 {
                    planted = true
                }
            }
            expect(nearest < 0.36 * o.unit && rotation < 0.12, "pointer can cross the cat without orbiting @\(hz)")
            expect(m.center.y < original.y - o.unit && fastest < 1.1 * o.unit && planted, "short backwards steps independent of cursor speed @\(hz)")
            advance(Int(0.62 * Float(hz)))
            expect(abs(wrap(m.yaw-originalHeading)) < 0.1 && m.pose.sit < 0.01, "wait before circling @\(hz)")
            advance(Int(1.1 * Float(hz)))
            expect(m.center.x > mouse.x && m.center.y > mouse.y && m.pose.sit < 0.01, "walk to upper right before sitting @\(hz)")
            advance(hz)
            expect(m.pose.sit > 0.95, "sit after the turn @\(hz)")
            advance(hz * 9)
            let bed = m.center
            let heading = m.pose.yaw
            var slide:Float = 0, stretch:Float = 0, step:Float = 0
            for i in 0..<Int(0.94 * Float(hz)) {
                if i < hz/3 { mouse.x += 850 * dt }
                advance(1)
                slide = max(slide,simd_distance(m.center,bed))
                stretch = max(stretch,m.pose.stretch)
                step = max(step,m.pose.walk,m.pose.run)
            }
            expect(slide < 0.1 && step < 0.01 && stretch > 0.97 && abs(wrap(m.pose.yaw-heading)) < 0.01,
                   "finish stretching at the sleeping spot @\(hz)")
            advance(hz/4)
            expect(m.pose.stretch == 0 && m.center.x > bed.x + o.unit && m.pose.run > 0.50,
                   "take off toward the latest pointer even if it stopped @\(hz)")
        }
    }

    static func testCloseCircles() {
        let bounds = V4(0,0,1512,982)
        for size: Float in [56,86,184] {
            var m = Motion(), o = Options()
            o.size = size
            let start = V2(665,345)
            let dt:Float = 1/120
            func tick(_ point:V2) { m.step(dt, mouse:point, bounds:bounds, options:o) }
            for _ in 0..<400 { tick(start) }
            let initial = m.center, heading = m.yaw
            for i in 1...170 { tick(start + (initial-start) * (Float(i)/170)) }
            var deviation:Float = 0, near:Float = 99, run:Float = 0
            for i in 1...330 {
                let t = Float(i)/120
                let wiggle = V2(cos(5.3*t),sin(5.3*t)) * (o.unit * 0.24 * smooth(0,0.3,t))
                let point = initial + wiggle
                tick(point)
                near = min(near,simd_distance(point,m.center)/o.unit)
                deviation = max(deviation, abs(wrap(m.yaw-heading)))
                run = max(run, m.pose.run)
            }
            expect(near < 0.75 && deviation < 0.16 && run < 0.02, "track a toy circling near the face at \(size) pt")
        }
    }

    static func testPaws() {
        let o = Options(), b = V4(0,0,1512,982), cursor = V2(530,364)
        for button in 0...1 {
            var m = Motion()
            func advance(_ n:Int) {
                for _ in 0..<n { m.step(1/120,mouse:cursor,bounds:b,options:o) }
            }
            advance(380)
            m.button(button,down:true,at:cursor)
            m.button(button,down:false,at:cursor)
            advance(13)
            let high = Rig(m.pose)
            expect(high.limbs[button].toe.y > 1.04 && high.limbs[1-button].toe.y < 0.21 && m.cue == nil,
                   "lift only the selected paw before contact \(button)")
            advance(11)
            let low = Rig(m.pose)
            let toe = low.limbs[button].toe
            let side:Float = button == 0 ? 1 : -1
            expect(high.chest.x * side < -0.13 && low.chest.x * side > 0.10 &&
                   high.limbs[button].socket.z < high.limbs[1-button].socket.z - 0.18 &&
                   low.limbs[button].socket.z > low.limbs[1-button].socket.z + 0.22,
                   "transfer weight and twist the active shoulder forward \(button)")
            expect(high.limbs[1-button].toe.y < 0.20 && low.limbs[1-button].toe.y < 0.20 &&
                   abs(wrap(high.pose.yaw-low.pose.yaw)) < 0.01, "plant the supporting foot without orbiting \(button)")
            expect(toe.y < 0.19 && toe.z > 1.76 && low.chest.y < high.chest.y-0.19 && m.cue == .pat,
                   "strike down and forward with synchronized pat \(button)")
            advance(14)
            expect(Rig(m.pose).limbs[button].toe.y > toe.y + 0.08,"brief rebound \(button)")
            advance(20)
            expect(Rig(m.pose).limbs[button].toe.z < 0.75, "bring paw back under shoulder \(button)")
        }
        var sleeper = Motion()
        for _ in 0..<700 { sleeper.step(1/60,mouse:cursor,bounds:b,options:o) }
        var poked = sleeper
        let nose = sleeper.center
        for _ in 0..<83 { poked.step(1/60,mouse:nose,bounds:b,options:o) }
        expect(simd_distance(nose,poked.center) < 0.23 * o.unit && abs(wrap(poked.yaw-sleeper.yaw)) < 0.05 &&
               poked.pose.backing > 0.88 && poked.pose.run < 0.01,
               "stay approachable after waking with the pointer over the body")
        for action in 0...3 {
            var m = sleeper
            if action == 3 { m.scroll(10,enabled:true) }
            else { m.button(action,down:true,at:cursor); m.button(action,down:false,at:cursor) }
            var early:Float = 0, response:Float = 0
            for i in 0..<81 {
                m.step(1/60,mouse:cursor,bounds:b,options:o)
                let p = m.pose
                let weight = [p.left,p.right,p.hop,p.tuck][action]
                if i<56 { early = max(early,weight) }
                else { response = max(response,weight) }
            }
            expect(early < 0.001 && response > 0.86, "finish waking before input \(action)")
        }
    }

    static func testGinkgo() throws {
        expect(Coat.allCases.prefix(5).map(\.rawValue)==[0,1,2,3,4] &&
               Coat(rawValue:0) == .apricot && Coat(rawValue:2) == .smoke &&
               Coat(rawValue:5) == .ginkgo, "keep existing palette IDs and add Ginkgo")
        var o=Options()
        o.coatIndex=Coat.ginkgo.rawValue
        let saved=try JSONEncoder().encode(o)
        let restored=try JSONDecoder().decode(Options.self,from:saved)
        expect(restored.coat.name=="银杏" && restored.coat.description=="长毛银渐层",
               "restore long-haired silver shaded cat by name")
        let p=Pose()
        let fluffy=Rig(p,coat:o.coat)
        expect(fluffy.tail[7].w > 1.75 * Rig(p).tail[7].w && fluffy.tail[7].w > fluffy.tail[12].w,
               "distinct plume profile with rounded silver tip")
        for cat in Coat.allCases {
            var opts=o
            opts.coatIndex=cat.rawValue
            let data=Rig(p,coat:cat).uniforms(opts,pixels:312)
            let counts=data[1]
            expect(data.count==Rig.uniformCount && counts.x<=Float(Rig.capsuleCapacity) &&
                   (cat.longHair ? (counts.x>50 && counts.y==20 && data[41].w>0) :
                                       (counts.x==39 && counts.y==19 && data[41].w==0)),
                   "Metal buffer size and active geometry \(cat.name)")
        }
        let b=V4(0,0,1512,982)
        for hz in [30,60,120] {
            let dt:Float=1/Float(hz)
            let mouse=V2(700,410)
            var m=Motion(), classic=Motion()
            for _ in 0..<(12*hz) {
                m.step(dt,mouse:mouse,bounds:b,options:o)
                classic.step(dt,mouse:mouse,bounds:b,options:Options())
            }
            let nap=Rig(m.pose,coat:o.coat)
            expect(m.pose.sprawl>0.99 && classic.pose.sprawl==0 && m.center==classic.center &&
                   nap.limbs[3].toe.y>nap.hip.y+0.84 && nap.limbs[2].toe.y<0.24,
                   "one back paw up in the silver cat's private sleeping pose @\(hz)")
            let bed=m.center
            var tip=nap.tail[12], peak:Float=0, movement:Float=0
            for _ in 0..<Int(0.93*Float(hz)) {
                m.step(dt,mouse:mouse+V2(270,45),bounds:b,options:o)
                let r=Rig(m.pose,coat:o.coat)
                peak=max(peak,m.pose.stretch)
                movement=max(movement,simd_distance(tip,r.tail[12])/dt)
                tip=r.tail[12]
            }
            expect(m.pose.sprawl==0 && simd_distance(m.center,bed)<0.1 && peak>0.98 &&
                   movement<43, "fold the legs, uncurl and stretch in place @\(hz)")
            for _ in 0..<hz/4 { m.step(dt,mouse:mouse+V2(270,45),bounds:b,options:o) }
            expect(m.center.x>bed.x+o.unit && m.pose.run>0.5,"silver cat chases again @\(hz)")
        }
        var m=Motion()
        let spot=V2(1450,880)
        for _ in 0..<650 { m.step(1/60,mouse:spot,bounds:b,options:o) }
        let partial=m.pose.sprawl
        m.button(0,down:true,at:spot)
        m.button(0,down:false,at:spot)
        m.step(1/60,mouse:spot,bounds:b,options:o)
        expect(partial>0 && partial<1 && abs(m.pose.sprawl-partial)<0.04,
               "wake from a partial roll without snapping")
        var struck=false
        for _ in 0..<84 {
            m.step(1/60,mouse:spot,bounds:b,options:o)
            struck = struck || (m.pose.pawPress>0.95 && m.pose.sprawl==0)
        }
        expect(struck,"play a queued swat after silver cat's wake sequence")

        o.size=184
        for corner in [V2(0,0),V2(0,981),V2(1511,981),V2(1511,0)] {
            var edge=Motion()
            var clearance:Float=10
            for i in 0..<910 {
                if i==785 { edge.arouse() }
                edge.step(1/60,mouse:corner,bounds:b,options:o)
                if i<600 { continue }
                let rig=Rig(edge.pose,coat:o.coat)
                let data=rig.uniforms(o,pixels:640)
                let available=V4(edge.center.x,edge.center.y,b.z-edge.center.x,b.w-edge.center.y)/o.unit
                // Packed bounds include a 0.55-unit distance evaluation apron.
                // Check the actual silhouettes plus the full sticker outline.
                for j in 0..<Int(data[1].y) {
                    let box=data[Rig.headerCount+Rig.primitiveStride*(Rig.capsuleCapacity+j)+3]
                    let room=available+V4(box.x,box.y,-box.z,-box.w)+V4(repeating:0.55-data[10].w)
                    clearance=min(clearance,room.x,room.y,room.z,room.w)
                }
                for j in 0..<Int(data[1].x) {
                    let c=data[Rig.headerCount+j*Rig.primitiveStride], r=data[Rig.headerCount+j*Rig.primitiveStride+1]
                    let ends=[V3(c.x,c.y,r.x),V3(c.z,c.w,r.y)]
                    for e in ends {
                        let room=available+V4(e.x,e.y,-e.x,-e.y)-V4(repeating:e.z+data[10].w)
                        clearance=min(clearance,room.x,room.y,room.z,room.w)
                    }
                }
            }
            expect(clearance>0,"keep silver ears, paws and plume visible during side nap and wake at \(corner)")
        }
    }

    static func testWheel() {
        var rolls=0
        var play=WheelPlay(seed:19)
        for n in 0..<1000 {
            let t=Float(n)*1.1
            play.receive(-1,now:t)
            if play.advance(at:t,waiting:false,yaw:0) { rolls += 1 }
            else { precondition(play.paws(at:t+0.18,available:1).weight>0.95) }
        }
        expect((240...320).contains(rolls),"fresh gestures include rolls and favour raking")
        let b=V4(0,0,1512,982), mouse=V2(660,420)
        var o=Options()
        o.habits.independent=false
        for hz in [30,60,120] {
            let dt:Float=1/Float(hz)
            var cat=Motion(companionSeed:4)
            var roller=Motion(companionSeed:0)
            var strikes=[Float](), last:Float=0, rolls=0
            var lift:Float=0, sweep:Float=0, drop:Float=0, focus:Float=1
            var wasRolling=false
            for i in -hz..<(3*hz) {
                if i>=0 && i<2*hz {
                    cat.scroll(0,horizontal:-120,enabled:true)
                    roller.scroll(-0.125,enabled:true)
                }
                cat.step(dt,mouse:mouse,bounds:b,options:o)
                roller.step(dt,mouse:mouse,bounds:b,options:o)
                let p=cat.pose, hand=p.wheelPaw
                let rolling=roller.pose.tuck>0.05
                if rolling && !wasRolling { rolls+=1 }
                wasRolling=rolling
                precondition(roller.pose.wheelPaw.weight == 0 && p.tuck == 0)
                if i>hz/2 && i<2*hz { focus=min(focus,hand.focus) }
                if hand.weight>0.05 {
                    if last != hand.side { strikes.append(hand.side) }
                    last=hand.side
                    let limbs=Rig(p).limbs, active=hand.side>0 ? 0 : 1
                    let tip=limbs[active].toe
                    let support=limbs[1-active].toe
                    precondition(support.y<0.24 && support.y>0.1,"unplanted support paw at \(hz) Hz, step \(i), height \(support.y)")
                    lift=max(lift,tip.y)
                    if hand.plant>0.94 {
                        drop=max(drop,abs(tip.y-0.165))
                        sweep=max(sweep,tip.z)
                    }
                }
            }
            expect(rolls==1 && roller.pose.tuck==0 && cat.pose.wheelPaw.focus==0,
                   "one roll per gesture, no backlog after release @\(hz)")
            expect((6...8).contains(strikes.count) && strikes.contains(-1) && focus>0.97 &&
                   lift>0.7 && sweep>1.94 && drop<0.05,
                   "alternate paws, keep gaze low, lift wrist and plant pad @\(hz)")
        }
        for hz in [30,60,120] {
            var pet=Motion(companionSeed:4)
            var up=Set<Int>(), down=Set<Int>()
            var longest:Float=0, turn:Float=0, last:Float=0
            let dt=1/Float(hz)
            // One continuous gesture, with small off-axis trackpad samples.
            for i in -hz..<(6*hz) {
                if i>=0 && i<5*hz && i%(hz/30)==0 {
                    pet.scroll(i<2*hz ? 12 : -12,horizontal:i%7==1 ? 14 : 2,enabled:true)
                }
                pet.step(dt,mouse:mouse,bounds:b,options:o)
                let p=pet.pose, paw=p.wheelPaw
                if i>=0 { turn += abs(wrap(p.yaw-last)) }
                last=p.yaw
                precondition(p.tuck==0 && !paw.direction.horizontal)
                if paw.slope<0.98 || paw.reach<0.92 || paw.weight<0.95 { continue }
                let a=paw.side>0 ? 0 : 1
                let rig=Rig(p,options:o)
                let head=project3D(rig.worldPt(rig.head)), tip=rig.projectedTailTip()
                let toe=rig.projectedToe(a), support=rig.projectedToe(1-a)
                let span=(toe.y-support.y)*paw.direction.sign
                longest=max(longest,span)
                // Scratch in front of the nose, with two distinct tracks.
                precondition(toe.x*support.x<0 && abs(toe.x+support.x)<0.18 && span>0.65)
                precondition((0.28...0.54).contains(abs(toe.x)) && (0.28...0.54).contains(abs(support.x)))
                precondition((support.y-head.y)*paw.direction.sign>0.76)
                switch paw.direction {
                case .up:
                    precondition(cos(p.yaw) < -0.96 && toe.y>head.y+0.94 && head.y>tip.y+2.4)
                    up.insert(a)
                case .down:
                    precondition(cos(p.yaw) > 0.96 && toe.y<head.y-1.25 && tip.y>head.y+2.3)
                    down.insert(a)
                default: preconditionFailure("off-axis wobble changed the gesture")
                }
            }
            expect(up.count==2 && down.count==2 && longest>0.99 && pet.pose.wheelPaw.focus==0 && turn<2.9*Float.pi,
                   "climb away, turn once, reach straight ahead beyond the ears or chin @\(hz)")
        }
        // A turn back from the slope must finish on both front paws. Sample
        // between the final step and the normal sitting transition.
        for hz in [30,60,120] {
            let dt=1/Float(hz), end=hz*26/10
            var settled=true
            for axis in [WheelDirection.up, .down, .left, .right] {
                var pet=Motion(companionSeed:4)
                var strokes=0, side:Float=0
                var rear=[V2](), minHip:Float=0, maxHip:Float=0
                for i in -hz..<(end+hz*8/5) {
                    if i>=0 && i<end && i%(hz/30)==0 {
                        pet.scroll(axis.horizontal ? 0 : 12*axis.sign,
                                   horizontal:axis.horizontal ? 12*axis.sign : 0,enabled:true)
                    }
                    pet.step(dt,mouse:mouse,bounds:b,options:o)
                    let p=pet.pose, w=p.wheelPaw
                    if w.weight>0.78 && w.side != side {
                        precondition(w.direction==axis)
                        strokes+=1
                        side=w.side
                    }
                    if !axis.horizontal && w.slope>0.999 && abs(sin(p.yaw))<0.008 {
                        let rig=Rig(p,options:o)
                        if rear.isEmpty { rear=[rig.projectedToe(2),rig.projectedToe(3)] }
                        minHip=min(minHip,rig.hip.x)
                        maxHip=max(maxHip,rig.hip.x)
                        for k in 0...1 {
                            precondition(simd_distance(rig.projectedToe(k+2),rear[k])<0.03)
                            let limb=rig.limbs[k]
                            let root=Limb.start(limb.socket,on:rig.chest)
                            let line=project3D(rig.worldPt(limb.ankle))-project3D(rig.worldPt(root))
                            precondition(abs(line.x)<0.16*abs(line.y))
                            precondition(simd_distance(limb.bend,(root+limb.ankle)*0.5)<0.075)
                        }
                    }
                    if i>=end+hz*4/3 {
                        settled = settled && w.focus==0 && p.feet.count==4 &&
                            p.feet.prefix(2).allSatisfy { $0.lift<0.1 }
                    }
                }
                precondition((5...9).contains(strokes))
                if !axis.horizontal {
                    expect(maxHip-minHip>0.21,"straight forelegs, fixed hind paws and hip sway \(axis) @\(hz)")
                }
            }
            expect(settled,"finish the return pivot on both paws in all four directions @\(hz)")
        }
        // Hold the same body pose and wave time. The little double flick
        // should affect the tip only and scale with the chosen tail length.
        func tailFlick(_ elapsed: Float, short: Bool) -> [V4] {
            let paw=WheelPaw(direction:.up,focus:1,phase:0.6,elapsed:elapsed)
            var points=[V4](repeating:.zero,count:13)
            paw.trail(&points,from:.zero,short:short,long:false,time:7)
            return points
        }
        let still=tailFlick(0.47,short:false)
        let flick=tailFlick(0.74,short:false), returnFlick=tailFlick(0.95,short:false)
        let tiny=tailFlick(0.74,short:true)[12].x-tailFlick(0.95,short:true)[12].x
        expect(flick.prefix(6)==returnFlick.prefix(6) && flick[12].x>still[12].x && returnFlick[12].x<still[12].x &&
               tiny>0.06 && tiny<(flick[12].x-returnFlick[12].x)*0.5,
               "a light double flick reaches only the tip and respects bobtails")
        for continuing in [false,true] {
            var runner=Motion(companionSeed:4)
            var pointing:Float=1, peak:Float=0, runningFrames=0
            for i in -100..<210 {
                let pt=V2(i<10 ? 360 : 1290,430)
                if i>=0 && i<(continuing ? 147 : 20) && i%2==0 {
                    runner.scroll(6,enabled:true)
                }
                runner.step(1/60,mouse:pt,bounds:b,options:o)
                if i>36 && simd_distance(pt,runner.center)>7*o.unit {
                    pointing=min(pointing,sin(runner.pose.yaw))
                    runningFrames += 1
                    precondition(runner.pose.wheelPaw.focus==0)
                }
                if i>65 { peak=max(peak,runner.pose.wheelPaw.weight) }
            }
            expect(runningFrames>5 && pointing>0.9 && (continuing ? peak>0.95 : peak==0),
                   continuing ? "face the chase before resuming active scroll" : "no stale stroke after a long chase")
        }
        var w=WheelPlay(seed:4)
        w.receive(0,horizontal:-1,now:0)
        _=w.advance(at:0,waiting:false,yaw:-1.35)
        w.receive(0,horizontal:1,now:0.26)
        let pull=w.paws(at:0.264,available:1)
        let back=w.paws(at:0.37,available:1)
        _=w.advance(at:0.51,waiting:false,yaw:1.35)
        expect(w.heading(at:0.51) == WheelDirection.left.heading && w.paws(at:0.51,available:1).weight==0,
               "finish the previous stroke before turning")
        _=w.advance(at:0.72,waiting:false,yaw:1.35)
        let start=w.paws(at:0.948,available:1)
        let push=w.paws(at:1.083,available:1)
        expect(pull.side == -push.side && pull.reach-back.reach>0.5 && push.reach-start.reach>0.36,
               "reversing switches direction only on the next paw")
        w.cancel(at:1.09)
        expect(w.paws(at:1.24,available:1).weight==0,"click takes over without a queued stroke")
        var pet=Motion(companionSeed:4)
        pet.place(at:mouse,o)
        pet.button(0,down:true,at:mouse)
        pet.drag(to:mouse+V2(40,0))
        pet.scroll(-1,enabled:true)
        pet.button(0,down:false,at:mouse)
        for _ in 0..<48 {
            pet.step(1/60,mouse:mouse,bounds:b,options:o)
            precondition(pet.pose.wheelPaw.weight==0 && pet.pose.tuck==0)
        }
        pet.scroll(.nan,enabled:true)
        pet.scroll(-1,enabled:false)
        pet.step(1/60,mouse:mouse,bounds:b,options:o)
        expect(pet.pose.wheelPaw.focus==0 && pet.pose.roll==0,"ignore drag, disabled and invalid scroll input")
    }

    static func main() throws {
        var o=Options()
        var m=Motion()
        var mouse=V2(600,400)
        let bounds=V4(0,0,1512,982)
        let dt:Float=1/60
        func tick(_ n:Int=1) {
            for _ in 0..<n { m.step(dt,mouse:mouse,bounds:bounds,options:o) }
        }
        tick(60)
        expect(abs(simd_distance(m.center,mouse)/o.unit-2.07)<0.16,"initial spacing")
        let start=m.center
        mouse.x+=650
        tick(4)
        expect(m.center.x>start.x && m.center.x < mouse.x - 30,"accelerate into pursuit")
        tick(9)
        expect(m.pose.run>0.7 && m.pose.walk>0.7,"break into a run")
        expect(m.pose.tailLag.map(abs).max()! > 0.15,"tail trails a turn")
        tick(110)
        expect(m.pose.dazed==0 && m.pose.walk < 0.01,"no dizzy on one-way fling, settle")
        let xBefore=m.center.x
        for _ in 0..<150 { mouse.x-=1; tick() }
        expect(m.center.x < xBefore-15 && sin(m.pose.yaw) < -0.84,"pursue a slow reversal without walking backwards")
        tick(65)
        let base=m.center
        for _ in 0..<180 { mouse.x+=0.045; tick() }
        expect(simd_distance(m.center,base)<14,"ignore subpixel jitter")
        for n in 0...2 {
            m.button(n,down:true,at:mouse)
            m.button(n,down:false,at:mouse)
            tick(9)
            let p=m.pose
            expect((p.left>0.85)==(n != 1) && (p.right>0.85)==(n != 0) && (p.hop>0.5)==(n==2),"tap \(n)")
            tick(24)
            expect(m.pose.left==0 && m.pose.right==0,"release \(n)")
        }
        m.button(0,down:true,at:mouse)
        mouse+=V2(41,31)
        tick(17)
        expect(m.pose.grip > 0.94,"drag to grip")
        m.button(0,down:false,at:mouse)
        tick(29)
        expect(m.pose.grip < 0.01,"release grip")
        m.scroll(-10,enabled:false); tick(17)
        expect(m.pose.tuck==0 && m.pose.wheelPaw.weight==0,"disabled scroll")
        m.scroll(-10,enabled:true); tick(17)
        expect(m.pose.tuck>0.9 && m.pose.roll < -1,"negative roll tucks")
        tick(32)
        m.scroll(10,enabled:true); tick(17)
        expect(m.pose.tuck>0.9 && m.pose.roll>1,"positive roll tucks")
        tick(39)
        for i in 0..<7 { mouse.x += (i%2==0 ? -90 : 90); tick(3) }
        tick(53)
        expect(m.pose.dazed>0.9 && m.pose.fall>0.9,"repeated shake and fall")
        tick(145)
        expect(m.pose.fall==0 && m.pose.dazed==0,"return upright")
        tick(160)
        expect(m.pose.sit>0.93 && m.pose.sleep<0.01,"idle to sit")
        tick(2500)
        expect(m.pose.sleep>0.99 && m.fps <= 12,"lie down and reduce refresh")
        mouse.x+=25; tick(14)
        expect(m.pose.stretch>0.5 && m.pose.sleep<0.28 && m.fps>=60,"wake and stretch")
        tick(62)
        let leftScreen=V4(-1680,-118,0,932)
        mouse=V2(-1622,-91)
        m.place(at:mouse,o)
        for _ in 0..<240 { m.step(dt,mouse:mouse,bounds:leftScreen,options:o) }
        expect(m.center.x < -1500 && m.center.y > -118 && m.center.x > -1680,"display with negative origin")
        for size:Float in [56,98,184] {
            o.size=size
            for at in [V2(0,0),V2(1511,0),V2(0,981),V2(1511,981)] {
                mouse=at
                tick(180)
                if m.center.x < 1.8*o.unit || m.center.x>1512-1.8*o.unit ||
                   m.center.y < 1.5*o.unit || m.center.y>982-1.5*o.unit { fatalError("edge") }
            }
        }
        expect(true,"display corners at three sizes")
        var maxSpan:Float=0
        for i in 0..<2000 {
            let x=Float(i)
            mouse=V2(755+610*sin(x*0.031),469+361*cos(x*0.042))
            if i%57==0 { m.scroll(-5,enabled:true) }
            if i%66==0 { m.button(2,down:true,at:mouse); m.button(2,down:false,at:mouse) }
            tick()
            let r=Rig(m.pose)
            for v in r.uniforms(o,pixels:312) {
                if !v.x.isFinite || !v.y.isFinite || !v.z.isFinite || !v.w.isFinite { fatalError("non-finite joint") }
            }
            for v in r.tail {
                let q=r.transform*(V3(v.x,v.y,v.z)-V3(0,1.18,0))+r.root+V3(0,1.18,0)
                let y=(q.y-1.18)*0.9271839-q.z*0.3746066
                maxSpan=max(maxSpan,max(abs(q.x),abs(y))+v.w+0.125+0.05)
            }
        }
        print("max tail half-span",maxSpan)
        expect(maxSpan < canvasSpan * 0.5,"finite joints, tail within canvas in combined actions")
        try testLocomotion()
        testContacts()
        testWakePose()
        try testGinkgo()
        testWheel()
        try testContracts()
        testLiveCompanion()
        testNextMotion()
        try testReminders()
        try testAgentBridge()
        try testRecipes()
        try testPhotoCoats()
        testPersonality()
        try testActivities()
        testTogether()
        testPursuit()
        try testCompany()
        testPettingApproach()
        testTeasing()
        testPettingApproach(live:true)
        testTeasing(live:true)
        testExcursions()
        try testGaitAndLessons()
        testFinds()
        testQuietRest()
        testDeliberateHover()
        testYarnChases()
        testBarCare()
        testDailyLife()
        testCarePreviews()
        testModeMix()
        testPrivateFocus()
        testAutomaticBarTrips()
        testSurfaces()
        testLanding()
        testRimPlay()
        testRepose()
        testHover()
        testBubbleModes()
        testToy()
        testCloseCircles()
        testPaws()
        let json=try JSONEncoder().encode(o)
        let decoded=try JSONDecoder().decode(Options.self,from:json)
        expect(decoded==o,"preference round trip")
        print("Passed \(passed) checks")
    }
}
