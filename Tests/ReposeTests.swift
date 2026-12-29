import Foundation
import simd

extension Checks {
    static func testRepose() {
        let screen = V4(0,0,1512,982)
        let o = Options(size:84)
        for hz in [30,60,120] {
            let step = 1/Float(hz)
            var pet = Motion(companionSeed:1)
            let pointer = V2(1400,490)
            var low: Float?
            for i in 0..<(10*hz) {
                pet.step(step,mouse:i < 2*hz ? V2(100,490) : pointer,bounds:screen,options:o)
                let pose = pet.pose
                if pose.activity.performance.repose.ease > 0.99 {
                    low = Rig(pose).head.y
                    break
                }
            }
            let here = pet.center, facing = pet.pose.yaw
            for _ in 0..<(hz/2) { pet.step(step,mouse:here,bounds:screen,options:o) }
            expect(low != nil && pet.pastime == .sploot && pet.pose.sleep == 0 &&
                   abs(wrap(facing-pet.pose.yaw)) < 0.04 && simd_distance(pet.center,here) < 0.1 &&
                   Rig(pet.pose).head.y > (low ?? 0)+0.20,
                   "after a run, look up without turning or waking @\(hz)")
            for _ in 0..<hz { pet.step(step,mouse:V2(420,490),bounds:screen,options:o) }
            expect(!pet.pose.activity.performance.repose.active && pet.center.x < here.x-30,
                   "fold both hind paws in and follow a departing pointer @\(hz)")

            var pause = RunBreak(seed:1)
            var firings = 0
            for i in 0..<(6*hz) {
                let t = Float(i)*step
                let running = t<0.3 || (1...2).contains(t) || (3...5).contains(t)
                if pause.update(step,now:t,running:running,stopped:!running) {
                    firings += 1
                    precondition(t>2.3 && t<2.5)
                }
            }
            expect(firings==1,"a short walk cannot trigger a rest and a second run respects cooldown @\(hz)")
        }

        let wide = DesktopContext(window:V4(105,90,1100,610))
        let narrow = DesktopContext(window:V4(444,90,444+6.3*o.unit,610))
        let field = DesktopContext(editor:V4(105,475,1100,540))
        for (id,context) in [wide,narrow,field,DesktopContext()].enumerated() {
            var pet = Motion(companionSeed:93)
            pet.context = context
            pet.play(.lounge)
            var seen = false
            for _ in 0..<900 {
                pet.step(1/60,mouse:V2(412,448),bounds:screen,options:o)
                let a = pet.pose.activity.performance
                if a.repose.lounge > 0.96 {
                    seen = (id==0 ? a.perch>0.97 && pet.ledgeActivity == .lounge : a.perch==0 && pet.pastime == .lounge)
                    break
                }
            }
            expect(seen,"only a long window rim can carry a hanging tail, otherwise stay on the floor \(id)")
        }

        var yarn = ActivityPreview(), jumped = false, landed = false, tucked = false
        for f in 0...558 {
            let p = yarn.sample(.yarn,time:Float(f)/60)
            let a = p.activity.performance
            if a.startle>0.88 { jumped = true }
            if jumped && a.land>0.9 { landed = true }
            if a.repose.tuck>0 {
                precondition(landed && a.leap==0 && !p.activity.calling)
                if a.repose.tuck>0.93 && a.repose.listen>0.7 { tucked = true }
            }
        }
        expect(tucked && !yarn.sample(.yarn,time:9.34).activity.performance.repose.active,
               "the yarn scare lands and calls before the ears and tail fold, then releases")

        var poses = 0
        for coat in Coat.allCases {
            for action in [Pastime.sploot,.lounge,.tailTuck,.puff] {
                var art = ActivityPreview()
                let t: Float = action == .puff ? 3.33 : 1.85
                let pose = art.sample(action,time:t)
                let r = Rig(pose,coat:coat)
                poses += 1
                precondition(pose.sleep == 0 && r.blink < 0.65)
                precondition(r.limbs.allSatisfy { (0.14...0.20).contains($0.toe.y) && $0.bend.y > 0.20 })
                if action == .sploot {
                    precondition(r.head.y < 0.95 && r.chest.y < 0.57 && r.hip.y < 0.58)
                    precondition(r.limbs.suffix(2).allSatisfy { $0.toe.z < -1.5 && $0.footDir.z < -0.9 })
                } else if action == .lounge {
                    precondition(r.chest.y-r.hip.y > 0.25 && r.limbs[2].toe.x>1.0 && r.limbs[3].toe.x>0.5)
                }
            }
        }
        expect(poses == 4*Coat.allCases.count,"all coats rest awake on four pads, with distinct extended and side-saddle poses")
        testRestTails()
        testBarRecovery()
    }

    // The plume can clear the floor in world space and still dip below
    // a narrow bar in projection when it swings toward the viewer.
    private static func testBarRecovery() {
        let bounds = V4(0,0,1512,982)
        for height: Float in [25,32] {
            let bottom = bounds.w-height
            let zone = PerchZones(barMinY:bottom,barMaxY:bounds.w,barHeight:height,notch:nil,
                                  leftZone:V4(0,bottom,980,bounds.w),trayZone:V4(980,bottom,1512,bounds.w))
            for coat in [Coat.apricot,.ginkgo,.roll,.opal] {
                var o = Options(size:184,coatIndex:coat.rawValue)
                o.top.scope = .topOnly
                var cat = Motion()
                cat.triggerTop(.topPuff)
                var margin: Float = height, samples = 0
                for _ in 0..<264 {
                    cat.step(1/60,mouse:V2(350,320),bounds:bounds,options:o,perch:zone)
                    guard cat.pose.activity.performance.repose.tuck>0 else { continue }
                    let unit = (cat.effectiveSize/3.55*canvasSpan).rounded()/canvasSpan
                    for style in TailStyle.allCases {
                        o.coatTail = style
                        let r = Rig(cat.pose,options:o)
                        for joint in r.tail {
                            let q = project3D(r.worldPt(V3(joint.x,joint.y,joint.z)))
                            let y = cat.center.y+q.y*unit
                            margin = min(margin,min(y-bottom,bounds.w-y) - (joint.w+0.125)*unit)
                        }
                    }
                    samples += 1
                }
                expect(samples>100 && margin>=0,"\(coat) all tail tips and outlines inside \(height)pt bar after startle")
            }
        }
    }

    private static func testRestTails() {
        for coat in [Coat.apricot,.ginkgo,.roll] {
            var covered = 0
            for style in TailStyle.allCases {
                let short = style == .short || (style == .original && coat.traits.bobtail)
                for side: Float in [-1,1] {
                    for (action,rail) in [(Pastime.sploot,false),(.lounge,true),(.lounge,false),(.tailTuck,false),(.puff,false)] {
                        var previous: V2?
                        var maxStep: Float = 0, gap: Float = 9, space: Float = 9
                        for f in 0...Int(action.duration*60) {
                            let t = Float(f)/60
                            var p = Pose()
                            p.time = t
                            p.activity.play(action,age:t,dt:1/60,weight:1,side:side)
                            p.stagePosture(action,time:t,side:side)
                            if !rail { p.activity.performance.perch = 0 }
                            let a = p.activity.performance.repose
                            guard a.active else { continue }
                            let r = Rig(p,coat:coat,tailStyle:style)
                            let tip = r.projectedTailTip()
                            if let last = previous { maxStep = max(maxStep,simd_distance(tip,last)) }
                            previous = tip
                            var length: Float = 0
                            for i in 1...12 {
                                let b = r.tail[i], prev = r.tail[i-1]
                                let at = V3(b.x,b.y,b.z)
                                length += simd_distance(at,V3(prev.x,prev.y,prev.z))
                                let q = project3D(r.worldPt(at))
                                space = min(space,canvasSpan/2-max(abs(q.x),abs(q.y))-b.w)
                                if !rail { precondition(b.y>=b.w-0.01) }
                                if i>=5 {
                                    for leg in r.limbs { gap = min(gap,simd_distance(at,leg.toe)-b.w-0.17) }
                                }
                            }
                            if max(a.stretch,a.flank,a.tuck)==1 {
                                precondition(short ? (0.59...0.74).contains(length) : (2.1...3.31).contains(length))
                                if rail && !short { precondition(tip.y < -1.45) }
                            }
                        }
                        if previous != nil { covered += 1 }
                        precondition(maxStep < 0.36 && gap>0 && space>0.13,
                                     "\(action) \(coat) \(style) \(side) rail \(rail): step \(maxStep), toe \(gap), margin \(space)")
                    }
                }
            }
            expect(covered == 10*TailStyle.allCases.count,"\(coat) tail length, toe clearance, ground and tip continuity on both sides")
        }
    }
}
