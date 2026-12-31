import Foundation
import simd

enum Lure: Int, CaseIterable {
    case laser = 1, feather, treat
    var name: String {
        switch self {
        case .laser: return "激光点"
        case .feather: return "羽毛棒"
        case .treat: return "举起小鱼干"
        }
    }
}

// Walk using the real gait, then commit a single pounce to a fixed landing
// spot. A moving pointer can fool a kitten in mid-air, never steer it.
struct PlayWand {
    let kind: Lure
    private enum Stage { case follow, pounce, reach, sniff, tug }
    private var stage = Stage.follow
    private var clock: Float = 0
    private var age: Float = 0
    private var next: Float = 0
    private var pause: Float = 0
    private var previous: V2?
    private var tip = V2.zero
    private var tether = V2.zero
    private var from = V2.zero, to = V2.zero
    private var direction: Float = 0
    private var side: Float = 1
    private var pressure: Float = 0
    private var swipe: Float = 0
    private var release: Float?
    var tugging: Bool { stage == .tug && !finishing }
    private var closing: Float = 0
    private var withdrawn: Float = 0
    private(set) var actor: WorldActor?
    private(set) var fired = false
    private(set) var finishing = false
    private(set) var finished = false

    init(_ kind: Lure) { self.kind = kind }
    // A fresh menu choice can precede placement or the end of a jump.
    var pending: Lure? { clock == 0 && !finishing ? kind : nil }
    mutating func end(immediate: Bool = false) {
        finishing = true
        if immediate { actor = nil }
    }

    private func muzzle(_ center: V2, _ yaw: Float, _ u: Float) -> V2 {
        center+V2(1.43*sin(yaw),0.04-0.51*cos(yaw))*u
    }

    mutating func step(_ dt: Float, pointer: V2, center: V2, yaw: Float, unit u: Float,
                       low: V2, high: V2, screen: V4, waking: Bool, nature: Temperament, live: Bool = false,
                       art: inout ActivityPose) -> Excursion {
        fired = false
        clock += dt
        if previous == nil { tether = pointer; tip = pointer }
        if let previous, simd_distance(previous,pointer)>max(0.11*u,3) {
            self.previous = pointer
            pause = 0
        } else {
            if previous == nil { previous = pointer }
            pause += dt
        }
        // A feather trails the handle. The laser always remains precise.
        let offset = V2(0.24,-0.39)*u
        let point = pointer + offset
        tether += (point-tether)*damp(24,dt)
        tip += (tether-tip)*damp(14,dt)
        let target = kind == .laser ? point : tip+V2(0.079*sin(6*clock),0.14*cos(5*clock))*u
        if pause > 9.0 || pointer.x<screen.x || pointer.y<screen.y ||
           pointer.x>screen.z || pointer.y>screen.w { end() }
        let airborne = stage == .pounce && age >= 0.67 && age < 1.72
        if finishing {
            withdrawn += dt
            if !airborne { closing += dt }
        }
        let visible = smooth(0,0.31,clock)*(1-smooth(0,0.32,closing))
        let margin = V2(repeating:(kind == .laser ? 0.26 : 0.74)*u)
        let goal = simd_clamp(target,V2(screen.x,screen.y)+margin,V2(screen.z,screen.w)-margin)
        let shape: WorldActorKind = kind == .laser ? .laser : kind == .feather ? .feather : .fish
        let swing = min(0.78,max(-0.78,(point.x-tip.x)/(3*u)))
        let phase = kind == .feather ? 0.46*sin(clock*5.64)+swing : clock
        if !finishing {
            actor = WorldActor(kind:shape,position:goal,facing:goal.x>center.x ? 1 : -1,
                               reveal:visible,progress:0,phase:phase,
                               scale:u*(kind == .treat ? 0.78 : 1))
        } else {
            // Fade where it was released, even if the cursor changes screens.
            actor?.opacity = 1-smooth(0,0.20,withdrawn)
            if withdrawn >= 0.20 { actor=nil }
        }
        if closing>0.34 { finished = true; actor=nil }
        var guide = Excursion(goal:center,heading:yaw)
        if waking { art = ActivityPose(); return guide }
        // A cancelled crouch unfolds on the ground. Once the push-off
        // starts, finish the original arc and settle before a new action.
        if !finishing || airborne { age += dt }
        let delta = (goal-center)/u
        let distance = simd_length(delta)
        let above = delta.y > 0.54 && abs(delta.x)<2.20
        let heading = above ? min(0.81,max(-0.81,delta.x*0.43)) :
            atan2(delta.x,-delta.y/floorProjection)
        let error = abs(wrap(heading-yaw))
        let runs = distance > (kind == .treat ? 2.6 : 4.1)
        if stage == .follow && clock>next && !finishing {
            let easy = kind == .treat || (kind == .feather && above)
            if above && (easy || distance < 2.36) && abs(yaw)<1.01 && age > 0.48 {
                stage = .reach
            } else if kind == .treat && distance<=2.56 && age>0.48 {
                stage = .sniff
            } else if !runs && !above && kind != .treat &&
                      distance>1.42 && error<0.56 && age>0.34 {
                stage = .pounce
                fired = true
                from = center
                let length = min(3.34,max(0.36,distance-1.05))
                to = simd_clamp(from+delta*(length*u/distance),low,high)
            }
            if stage != .follow {
                age = 0
                direction = yaw
                side = delta.x>0 ? -1 : 1
            }
        }
        guide.look = min(0.43,max(-0.43,wrap(heading-yaw)))*visible
        let weight = visible
        var complete = false
        switch stage {
        case .follow:
            art = ActivityPose()
            guide.heading = !finishing && (distance>1.13 || above) ? heading : yaw
            let offset = delta/max(0.1,distance)
            let reach: Float = kind == .treat ? 1.77 : 2.10
            guide.goal = simd_clamp(goal-offset*u*reach,low,high)
            let aligned = 1-smooth(0.36,1.34,error)
            guide.pace = runs && !finishing ? min(kind == .treat ? 7 : 21,3.3*(distance-reach))*aligned*weight : 0
            let ready = window(age,0,0.21,1.6,2.2)*weight
            art.performance.alert = ready
            art.performance.focused = ready
            if !runs && kind != .treat && !above {
                art.performance.crouch = ready*0.24
                art.performance.wiggle = 0.24*ready*sin(clock*13)
                art.performance.bat = 0.70*window(age,0.15,0.38,0.47,0.69)*weight
                art.side = delta.x>0 ? -1 : 1
            }
        case .pounce:
            guide.heading = direction
            guide.goal = from+(to-from)*PlayMotion.jumpProgress(age)
            guide.pace = 12
            art.play(.chase,age:age,dt:dt,weight:weight,side:side)
            let missed = simd_distance(goal,to)>u*1.86
            if missed {
                art.sniff = 0.44*weight*window(age,1.49,1.71,1.82,2.19)
                guide.look *= window(age,1.38,1.66,1.84,2.21)
            }
            if live && !finishing && kind == .feather && age >= 1.86 && !missed &&
               simd_distance(center,to) < 0.53*u && simd_distance(goal,muzzle(center,yaw,u)) < 1.18*u {
                // Commit to the feather only once the forepaws bear weight.
                stage = .tug
                direction = yaw
                age = 0
                pressure = 0
                release = nil
            } else { complete = age>2.31 }
        case .tug:
            guide.heading = direction
            let bite = muzzle(center,direction,u)
            let pull = (goal-bite)/u
            let strain = simd_length(pull)
            let effort = smooth(0.24,2.47,strain)
            pressure += (effort-pressure)*damp(12,dt)
            if release == nil && (age > (nature == .playful ? 2.65 : 1.86) || (age>0.29 && strain>3.6)) {
                release = age
            }
            let loose = smooth(0,0.32,age-(release ?? age))
            let hold = smooth(0,0.22,age)*(1-loose)*weight
            let shake = sin(15*age)*pressure
            let touch = bite + (pull/max(1,strain)*0.19 + V2(0.06*shake,-0.24*pressure))*u
            if !finishing {
                actor?.position = goal+(touch-goal)*hold
                actor?.phase = min(1.24,max(-1.24,phase*(1-hold)+hold*(pull.x*0.52+0.21*shake)))
            }
            // Pull back through the shoulders, with the feet on the floor.
            art = ActivityPose()
            art.side = side
            art.performance.crouch = hold*(0.24+0.41*pressure)
            art.performance.focused = hold
            art.performance.wiggle = hold*shake*0.18
            art.chew = hold*(0.32+0.18*cos(9*age))
            guide.look = min(0.34,max(-0.34,0.12*pull.x))*hold
            complete = loose >= 1
        case .reach:
            guide.heading = direction
            art.play(kind == .treat ? .pray : .beg,age:age,dt:dt,weight:weight,side:side)
            complete = age > (kind == .treat ? 3.73 : 2.81)
        case .sniff:
            guide.heading = direction
            art = ActivityPose()
            let sniff = weight*window(age,0.13,0.51,0.92,1.24)
            art.sniff = sniff*(0.71+0.08*sin(age*22))
            art.lick = weight*window(age,1.00,1.17,1.30,1.54)
            art.performance.content = art.lick
            complete = age>1.72
        }
        // The feather can cross the nose or trigger a pounce halfway
        // through a swat. Bring that paw back before lifting the other.
        if live && (art.performance.bat > 0 || swipe != 0) {
            let target = art.side*art.performance.bat
            let step = 5.2*dt
            swipe += min(step,max(-step,target-swipe))
            art.performance.bat = abs(swipe)
            if swipe != 0 {
                art.side = swipe > 0 ? 1 : -1
                art.performance.crouch = max(art.performance.crouch,0.34*abs(swipe))
            }
        }
        if complete {
            stage = .follow
            next = clock + (nature == .playful ? 0.65 : 1.26)
            age = 0
        }
        return guide
    }
}
