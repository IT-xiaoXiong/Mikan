import Foundation
import simd

extension Checks {
    private static func checkTail(_ r: Rig, _ coat: Coat, hanging: Bool) {
        let short = coat.traits.tailLength<0.5
        let start = r.tail[0]
        precondition(r.hip.z-start.z>0.24 && abs(start.x-r.hip.x)<0.01)
        var length: Float = 0
        let rear = project3D(r.worldPt(r.hip))
        for i in 1...12 {
            let a=r.tail[i-1], b=r.tail[i]
            let p=V3(b.x,b.y,b.z)
            length+=simd_distance(V3(a.x,a.y,a.z),p)
            let projected=project3D(r.worldPt(p))
            precondition(max(abs(projected.x),abs(projected.y))+b.w+0.15 < canvasSpan/2)
            if hanging && !short && i>=6 {
                // In either view the tail must hang on the rump side,
                // never cut diagonally across the stomach.
                precondition((projected.x-rear.x)*r.pose.tailSide>0.58)
            } else if !hanging {
                precondition(b.y>=b.w-0.01)
            }
            if !short && i>=6 {
                for foot in r.limbs.suffix(2) {
                    precondition(simd_distance(p,foot.toe)>b.w+0.17)
                }
            }
        }
        precondition(short ? (0.60...0.78).contains(length) : (2.12...2.76).contains(length))
        if hanging && !short { precondition(r.projectedTailTip().y < -1.46) }
    }

    static func testRolls(napSeed: UInt64, bellySeed: UInt64) {
        // Exercise the settings timeline independently of the live simulator.
        for coat in Coat.allCases {
            var preview=ActivityPreview()
            var shoulder=false, first=false, second=false, rest=false, supported=false
            for i in 0...156 {
                let p=preview.sample(.belly,time:Float(i)/30)
                let a=p.activity.performance, r=Rig(p,coat:coat)
                if a.rollChest>0.57 && a.rollHip<0.36 { shoulder=true }
                if a.rollChest>0.27 && a.rollHip<0.03 && i>120 {
                    supported = supported || r.limbs[1].toe.y<0.24
                }
                guard a.rollHip>0.99 else { continue }
                checkTail(r,coat,hanging:false)
                precondition(simd_distance(r.projectedToe(2),r.projectedToe(3))>0.30)
                precondition(simd_distance(r.projectedToe(0),r.projectedToe(1))>0.33)
                if a.kick.x>0.95 { first = shoulder && a.kick.y<0.1 }
                if a.kick.y>0.95 { second = first && a.kick.x<0.1 }
                if second && a.content>0.96 && a.kick.x+a.kick.y<0.04 { rest=true }
            }
            expect(first && second && rest && supported,"stagger shoulders, alternate feet, pause and push up · \(coat.name)")
        }
        for coat in Coat.allCases where coat.longHair {
            for s: Float in [-1,1] {
                var pose=Pose()
                pose.sleep=1
                pose.tailSide=s
                pose.yaw = -s*1.22
                for i in 0...60 {
                    pose.time=Float(i)/60
                    pose.sprawl=smooth(0,1,pose.time)
                    let r=Rig(pose,coat:coat)
                    var length: Float=0
                    for j in 1...12 {
                        let a=r.tail[j-1], b=r.tail[j]
                        length+=simd_distance(V3(a.x,a.y,a.z),V3(b.x,b.y,b.z))
                    }
                    precondition(length>2.30 && length<2.80)
                    if i==60 { checkTail(r,coat,hanging:false) }
                }
            }
            expect(true,"sleeping plume unfolds around the hind foot on either side · \(coat.name)")
        }
        let screen=V4(0,0,1512,982)
        for hz in [30,60,120] {
            let dt=1/Float(hz)
            for s: Float in [-1,1] {
                let mouse=V2(675+s*286,475)
                let coat: Coat = hz==30 ? .roll : hz==60 ? .sesame : .ginkgo
                let o=Options(size:84,coatIndex:coat.rawValue)
                var cat=Motion(companionSeed:napSeed)
                cat.context.window=V4(125,60,1100,740)
                func tick() { cat.step(dt,mouse:mouse,bounds:screen,options:o) }
                for _ in 0..<4*hz { tick() }
                cat.play(.perch)
                var asked=false, awake=false, answered=false
                var previous: Rig?
                for _ in 0..<25*hz {
                    tick()
                    let p=cat.pose, a=p.activity.performance
                    guard a.perch>0.95 else { continue }
                    let r=Rig(p,coat:coat)
                    if let old=previous, asked {
                        precondition(simd_distance(old.projectedTailTip(),r.projectedTailTip())<dt*12)
                        for i in 0..<4 {
                            precondition(simd_distance(old.projectedToe(i),r.projectedToe(i))<dt*16)
                        }
                    }
                    previous=r
                    if !asked && p.sprawl>0.98 {
                        checkTail(r,coat,hanging:true)
                        cat.play(.belly)
                        asked=true
                    }
                    if p.stretch>0.90 { awake=true }
                    if awake { precondition(p.sprawl<0.02) }
                    if a.rollHip>0.99 {
                        checkTail(r,coat,hanging:true)
                        if a.kick.y>0.93 { answered=true; break }
                    }
                }
                expect(asked && awake && answered,"wake on the rim without replaying the nap, then roll @\(hz) / \(s)")
            }
        }
        for size: Float in [56,84,184] {
            let mouse=V2(840,440), o=Options(size:size,coatIndex:Coat.ginkgo.rawValue)
            var cat=Motion(companionSeed:bellySeed)
            for _ in 0..<240 { cat.step(1/60,mouse:mouse,bounds:screen,options:o) }
            cat.play(.belly)
            var anchor: V2?, frames=0
            for _ in 0..<840 {
                cat.step(1/60,mouse:mouse,bounds:screen,options:o)
                let p=cat.pose
                guard p.activity.performance.rollHip>0.98 else { continue }
                if let anchor { precondition(simd_distance(cat.center,anchor)<0.1) }
                else { anchor=cat.center }
                let rig=Rig(p,coat:o.coat), c=p.clearance
                let face=project3D(rig.worldPt(rig.head))
                precondition(simd_distance(V2(face.x,face.y),V2(c.x,c.y))>c.w+0.85)
                frames+=1
            }
            expect(frames>130,"leave space for the face, then roll in place at \(Int(size)) pt")
        }
    }
}
