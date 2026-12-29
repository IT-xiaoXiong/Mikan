import Foundation
import simd

extension Checks {
    static func testLanding() {
        let screen=V4(0,0,1512,982), o=Options(size:84,coatIndex:5)
        for gesture in [Pastime.pray,.beg] {
            var demo=ActivityPreview(), anchors=[Int:V2](), samples=0
            for f in 0...222 {
                let pose=demo.sample(gesture,time:Float(f)/60)
                if pose.activity.performance.beg<1 { continue }
                let rig=Rig(pose,coat:o.coat)
                for i in 2...3 {
                    let toe=rig.projectedToe(i)
                    if let previous=anchors[i] { precondition(simd_distance(previous,toe)<0.001) }
                    anchors[i]=toe
                    precondition(toe.y < -1.01 && toe.y > -1.14)
                }
                samples+=1
            }
            expect(samples>70,"both hind paws stay grounded while the shoulders sway in \(gesture)")
        }
        for hz in [30,60,120] {
            let dt=1/Float(hz)
            for sign: Float in [-1,1] {
                let mouse=V2(756-sign*220,430)
                var cat=Motion(companionSeed:14)
                cat.context.editor=V4(85,505,1427,582)
                for _ in 0..<4*hz { cat.step(dt,mouse:mouse,bounds:screen,options:o) }
                cat.play(.perch)
                var raised=false, jump=false, tuck=false, landed=false, side=false
                var anchors=[V2?](repeating:nil,count:2), drift: Float=0, samples=0
                for _ in 0..<9*hz {
                    let previous=cat.center
                    cat.step(dt,mouse:mouse,bounds:screen,options:o)
                    let p=cat.pose, act=p.activity.performance
                    if act.haunch>0.97 {
                        let rig=Rig(p,coat:o.coat)
                        precondition(cos(p.yaw) < -0.96 && rig.hip.y-rig.chest.y>0.5)
                        raised=true
                    }
                    if act.leap>0.24 && !landed {
                        let d=cat.center-previous
                        precondition(raised && cos(p.yaw) < -0.96 && d.y>0 && d.x*sign>0)
                        jump=true
                    }
                    if act.gatherLegs>0.93 { tuck=jump }
                    if act.frontPlant==1 {
                        let rig=Rig(p,coat:o.coat)
                        for i in 0...1 {
                            let toe=cat.center+rig.projectedToe(i)*o.unit
                            if let anchor=anchors[i] { drift=max(drift,simd_distance(anchor,toe)) }
                            else { anchors[i]=toe }
                        }
                        samples+=1
                    }
                    if act.rearImpact>0.95 {
                        precondition(tuck && samples>=5 && cos(p.yaw) < -0.96)
                        landed=true
                    }
                    if landed && cat.velocity.x*sign>o.unit && sin(p.yaw)*sign>0.94 {
                        side=true
                        break
                    }
                }
                expect(side && drift<0.08,"back view, lifted hips, front paws fixed before rear landing and turn @\(hz) / \(sign)")
            }
        }
    }

    static func testRimPlay() {
        let screen=V4(0,0,1512,982), start=V2(686,475), o=Options(size:84,coatIndex:5)
        let surface=DesktopContext(window:V4(125,60,1100,740))
        let line: Float=740+1.28*o.unit
        func tick(_ cat: inout Motion) { cat.step(1/60,mouse:start,bounds:screen,options:o) }
        var picks=[Pastime:UInt64]()
        for seed in UInt64(0)..<200 {
            var companion=Companion(seed:seed)
            companion.request(.perch)
            _=companion.guide(1/60,now:4,mouse:start,center:start,yaw:0.3,bounds:screen,options:o,
                idle:4,safe:true,sleeping:false,waking:false,context:surface)
            if let kind=companion.ledgeActivity, picks[kind]==nil { picks[kind]=seed }
        }
        expect(Set(picks.keys)==Set(WindowVisit.games) && picks.count==21,
               "every stationary game can be picked on the rim")
        testRolls(napSeed:picks[.nap]!,bellySeed:picks[.belly]!)
        func visitor(_ kind: Pastime) -> Motion {
            var cat=Motion(companionSeed:picks[kind])
            cat.context=surface
            for _ in 0..<240 { tick(&cat) }
            cat.play(.perch)
            tick(&cat)
            precondition(cat.ledgeActivity==kind)
            return cat
        }
        for kind in WindowVisit.games {
            var cat=visitor(kind)
            let origin=cat.center
            var seen=false, seated=false, wash=false, call=0, hiss=0
            var up=false, waves=0, bows=0, bowed=false, woke=false
            for _ in 0..<1800 {
                tick(&cat)
                let pose=cat.pose, a=pose.activity, p=a.performance
                if !cat.independent { break }
                if p.content>0.92 && p.perch>0.95 { seated=true }
                if cat.cue == .yowl { call+=1 }
                if cat.cue == .hiss { hiss+=1 }
                cat.cue=nil
                guard seated else { continue }
                let acting: Bool
                switch kind {
                case .nap:
                    acting=pose.sleep>0.97 && pose.sprawl>0.97
                    if seen && pose.stretch>0.91 { woke=true }
                case .wash:
                    wash = wash || (a.lick>0.93 && pose.sit>0.94)
                    acting=wash && a.wipe>0.92
                case .pray:
                    if p.reach.x>0.88 && !up { waves+=1 }
                    if p.bow>0.88 && !bowed { bows+=1 }
                    up=p.reach.x>0.88
                    bowed=p.bow>0.88
                    precondition(p.reach.x==p.reach.y)
                    acting=waves==3 && bows==3 && p.prayer>0.94
                case .belly: acting=p.rollHip>0.93 && p.kick.x>0.89
                case .puff: acting=a.chew>0.9 && call==1
                case .hiss: acting=p.hiss>0.94 && hiss==1
                case .aside: acting=p.content>0.9
                case .loaf: acting=a.loaf>0.9
                case .lounge: acting=p.repose.lounge>0.94 && p.perch>0.94 && pose.sleep==0
                case .nuzzle: acting=a.rub>0.9
                case .hunt: acting=a.bat>0.9
                case .caress: acting=p.pet>0.9
                case .knead: acting=p.paws.y>0.9
                case .beg: acting=p.reach.y>0.9
                case .shake: acting=p.shiver>0.8
                case .scratch: acting=p.itch>0.8
                case .blep: acting=p.tongue>0.9
                case .sneeze: acting=p.sneeze>0.8
                case .yawn: acting=p.yawnGap>0.88
                case .birdWatch: acting=cat.worldActor?.kind == .bird && a.chew>0.8
                case .flutter: acting=cat.worldActor?.kind == .butterfly && p.sneeze>0.8
                default: preconditionFailure("moving games must dismount first")
                }
                if acting && !seen {
                    precondition(abs(cat.center.y-line)<0.5)
                    seen=true
                }
            }
            expect(seen && (kind != .nap || woke) && !cat.independent &&
                   simd_distance(origin,cat.center)<0.15*o.unit && hiss+call<=1,
                   "complete a random \(kind) on the rim and return")
        }
        var cat=visitor(.pray)
        var requested=false, switched=false
        for _ in 0..<1400 {
            tick(&cat)
            let p=cat.pose.activity.performance
            if requested {
                precondition(abs(cat.center.y-line)<0.5 && p.leap==0)
                if p.kick.y>0.9 { switched=true; break }
            } else if p.prayer>0.92 {
                cat.play(.belly)
                requested=true
            }
        }
        expect(switched,"asking for another compatible gesture keeps all paws on the same ledge")
        cat=visitor(.nap)
        var stretching=false, asked=false, praying=false
        for _ in 0..<1500 {
            tick(&cat)
            if asked {
                precondition(abs(cat.center.y-line)<0.5)
                if cat.pose.stretch>0.91 {
                    precondition(cat.pose.sprawl<0.05)
                    stretching=true
                }
                if cat.pose.activity.performance.prayer>0.92 { praying=true; break }
            } else if cat.pose.sprawl>0.92 {
                asked=true
                cat.play(.pray)
            }
        }
        expect(stretching && praying,"roll upright and stretch before starting a new request on the rim")
    }

    static func testHover() {
        let area=V4(0,0,1512,982), center=V2(712,443), dt: Float=1/60
        var choices=Set<PointerSpace.Reaction>()
        for seed in UInt64(0)..<32 {
            var space=PointerSpace(seed)
            func hover(_ time: Float, dx: Float=0, enabled: Bool=true, role: PointerRole = .hand) {
                space.observe(dt,time:time,cursor:center+V2(dx,0),center:center,bounds:area,
                              unit:24,role:role,react:enabled)
            }
            for f in 0...30 { hover(Float(f)*dt,enabled:false) }
            for f in 31...65 { hover(Float(f)*dt,role:.text) }
            precondition(space.reaction==nil)
            for f in 66...94 { hover(Float(f)*dt,dx:24) }
            let first=space.reaction!
            choices.insert(first)
            for f in 95...181 { hover(Float(f)*dt) }
            precondition(space.reaction==first)
            for f in 840...875 { hover(Float(f)*dt,dx:24) }
            precondition(space.reaction != first && space.reaction != nil)
        }
        expect(choices==Set(PointerSpace.Reaction.allCases),"four distinct glances, disabled during text editing, no rapid repeats")
        var seen=Set<Int>()
        for seed in UInt64(0)..<32 {
            var cat=Motion(companionSeed:seed)
            let o=Options(size:84,coatIndex:5)
            for _ in 0..<200 { cat.step(dt,mouse:center,bounds:area,options:o) }
            cat.context.pointer = .hand
            let hot=cat.center
            for _ in 0..<210 {
                cat.step(dt,mouse:hot,bounds:area,options:o)
                let p=cat.pose
                precondition(!cat.independent && p.activity.puff==0 && p.dazed==0)
                guard p.interest>0.66 && p.opacity>0.95 && p.sit>0.6 else { continue }
                if abs(p.tilt-1)>0.8 { seen.insert(0) }
                if p.peekOffset.y>0.05 { seen.insert(1) }
                if p.slowBlink>0.62 { seen.insert(2) }
                if p.peekOffset.y < -0.05 { seen.insert(3) }
            }
        }
        expect(seen.count==4,"all glances remain visible after a real step aside, without interrupting work")
        for size: Float in [56,84,184] {
            for coat in Coat.allCases {
                let o=Options(size:size,coatIndex:coat.rawValue)
                var cat=Motion(companionSeed:11)
                for _ in 0..<196 { cat.step(dt,mouse:center,bounds:area,options:o) }
                let hot=cat.center+V2(0.1,0.28)*o.unit
                for frame in 0..<216 {
                    if frame==3 { cat.button(0,down:true,at:hot) }
                    if frame==7 { cat.button(0,down:false,at:hot) }
                    cat.step(dt,mouse:hot,bounds:area,options:o)
                    let circle=cat.pose.clearance
                    precondition(simd_distance(cat.center+V2(circle.x,circle.y)*o.unit,hot)<0.015)
                    precondition(circle.z*o.unit>=15.99 && circle.w>circle.z && !cat.independent)
                }
                precondition(simd_distance(cat.center,hot)>3.6*o.unit && cat.pose.opacity==1)
            }
            expect(true,"all cats reserve the first hover, press and release, then step away at \(size) pt")
        }
        var teasing=Curiosity(), last=center
        var surprises=[Pastime]()
        for i in 0...24*60 {
            let t=Float(i)/60
            let phase=t.truncatingRemainder(dividingBy:10)
            let point=center+V2(phase<1 ? -2.3*cos(phase*tau) : 2.3,0.23)*24
            if let p=teasing.observe(mouse:point,previous:last,center:center,unit:24,time:t,
                                     dt:dt,enabled:true,asleep:false) { surprises.append(p) }
            last=point
        }
        expect(surprises==[.puff,.hiss],"repeated deliberate fly-bys get one yowl and one warning before cooling down")
    }
}
