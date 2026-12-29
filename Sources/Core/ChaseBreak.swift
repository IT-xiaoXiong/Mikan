import Foundation
import simd

// Accumulate effort only when both parties are moving. A single fling across
// a large display, an unattended pointer, or a drag is never a failed chase.
struct ChasePatience {
    private var effort: Float = 0
    private var travel: Float = 0
    private var still: Float = 0
    private var caught: Float = 0
    private var available: Float = 0
    private var coat = -1
    private var mode = Company.follow

    mutating func reset() {
        effort = 0
        travel = 0
        still = 0
        caught = 0
    }

    mutating func observe(_ dt: Float, now: Float, allowed: Bool, pointerMove: Float,
                          gap: Float, speed: Float, options o: Options) -> Bool {
        if coat != o.coatIndex || mode != o.habits.mode {
            reset()
            coat = o.coatIndex
            mode = o.habits.mode
        }
        guard allowed && now >= available else { reset(); return false }
        let moving = pointerMove > max(0.22,dt*o.unit*2.3)
        still = moving ? 0 : still+dt
        caught = gap < 4.65*o.unit ? caught+dt : 0
        guard still < 0.74 && caught < 0.27 else { reset(); return false }
        let running = speed > min(0.43*o.topSpeed,8.2*o.unit)
        if gap > 5.5*o.unit && running && still<0.26 {
            effort += dt
            // Count real pointer movement, capped to discount discontinuities.
            travel += min(pointerMove,dt*o.topSpeed*2)
        } else {
            effort = max(0,effort-0.57*dt)
        }
        let limit: Float
        switch o.nature {
        case .reserved: limit=4.9
        case .sleepy: limit=5.4
        case .shy: limit=5.9
        case .curious: limit=6.3
        case .close: limit=7.0
        case .playful: limit=7.7
        }
        guard effort >= limit, travel > o.topSpeed*limit*0.57, moving,
              gap > 6*o.unit, running else { return false }
        reset()
        available = now+155+limit*6
        return true
    }
}

// Preserve the original mode and all its timers. The only owner of motion
// during the break is this short performance on the ordinary four-paw gait.
struct ChaseBreak {
    enum Part { case protest, leave, relax }
    private(set) var part = Part.protest
    private var age: Float = 0
    private var fade: Float = 0
    private let stride: Float
    private let heading: Float
    private let side: Float
    private let target: V2
    private let coast: V2
    private let stopTime: Float
    private let startSpeed: Float
    private let seat: Float
    private let diversion: Pastime
    private let linger: Float
    private let area: V4
    private let coat: Int
    private let mode: Company
    private(set) var art = ActivityPose()
    private(set) var done = false
    private(set) var sigh = false
    private var returning = false

    init(center: V2, velocity: V2, yaw: Float, pointer: V2, bounds: V4, options o: Options,
         random: inout ActivityRandom) {
        let u = o.unit
        coat = o.coatIndex
        mode = o.habits.mode
        area = bounds
        stride = u
        heading = yaw
        startSpeed = simd_length(velocity)/u
        stopTime = min(0.22,max(0.105,startSpeed/136))
        let pad = simd_min(V2(repeating:3.02)*u,V2(bounds.z-bounds.x,bounds.w-bounds.y)*0.44)
        let low = V2(bounds.x,bounds.y)+pad, high = V2(bounds.z,bounds.w)-pad
        // The safe margin may be closer than a full stop. Never reverse the
        // runner at a display edge just to place it inside that margin.
        let stop = simd_clamp(center+velocity*(0.5*stopTime),simd_min(center,low),simd_max(center,high))
        coast = stop
        let away = stop-pointer
        let bearing = atan2(away.x,-away.y)
        let distance = random.next(8.7,13.2)
        let bias = random.next(-0.48,0.48)
        // Prefer the direction away from the pointer, but walk down an
        // open flank when a wall or a corner blocks the obvious way out.
        var best = stop, score = -Float.infinity
        for i in 0..<12 {
            let angle = bearing+bias+Float(i)*tau/12
            let candidate = simd_clamp(stop+V2(sin(angle),-cos(angle))*u*distance,low,high)
            let gain = simd_distance(candidate,pointer)-simd_length(away)
            let rank = gain*0.68 + simd_distance(candidate,stop) + 0.06*abs(candidate.x-stop.x)
            if rank>score { best=candidate; score=rank }
        }
        target = best
        side = best.x>=stop.x ? 1 : -1
        seat = side*random.next(0.48,0.88)
        let choices: [Pastime] = [.wash,.scratch,.yawn,.blep,.wash]
        diversion = choices[Int(random.next(0,Float(choices.count)))]
        linger = random.next(0.46,1.54)
    }

    mutating func end() { returning=true }

    mutating func advance(_ dt: Float, center: V2, yaw: Float, bounds: V4, options o: Options) -> Excursion {
        if area != bounds || stride != o.unit || o.coatIndex != coat || o.habits.mode != mode ||
           !o.habits.canPlay { end() }
        let previous = age
        age += dt
        if returning {
            fade += dt
            done = fade>=0.24
        }
        let weight = 1-smooth(0,0.24,fade)
        let t=age
        sigh = false
        art = ActivityPose()
        art.side = side
        var g = Excursion(goal:center,heading:yaw)
        switch part {
        case .protest:
            // Bleed off speed over the final bound before flattening the ears.
            let turn = smooth(stopTime+0.01,0.81,t)
            g.heading = heading+wrap(-0.38*side-heading)*turn
            if t<stopTime {
                g.goal = coast
                g.pace = startSpeed*(1-t/stopTime)*weight
            }
            let annoyed = weight*window(t,0.23,0.68,1.78,2.46)
            let breath = weight*window(t,0.62,0.91,0.98,1.32)
            let huff = weight*window(t,0.90,1.05,1.12,1.29)
            art.performance.sulk = annoyed
            art.performance.inhale = 0.68*breath
            art.performance.crouch = weight*0.23*window(t,0.12,0.27,0.32,0.65)
            art.performance.chin = 0.43*weight*window(t,1.33,1.70,1.84,2.26)
            art.performance.swish = V2(t,weight*side)
            art.sniff = huff*0.55
            g.look = side*(0.18*window(t,0.49,0.74,1.02,1.39)+0.58*smooth(1.37,1.86,t))*weight
            sigh = !returning && previous<0.92 && t>=0.92
            if t >= 2.09 && !returning { part = .leave; age = 0 }
        case .leave:
            let delta = target-center
            let distance = simd_length(delta)/stride
            let heading = atan2(delta.x,-delta.y/floorProjection)
            let turn = smooth(0.17,1.04,abs(wrap(heading-yaw)))
            g.heading = distance>0.12 ? heading : yaw
            g.look = side*weight*0.58*(1-smooth(0.06,0.58,t))
            g.goal = target
            g.pace = min(3.55,distance*4.9)*smooth(0.07,0.66,t)*(1-turn)*weight
            art.performance.sulk = weight*window(t+2.09,0.23,0.68,1.78,2.46)
            art.performance.swish = V2(t+2.09,weight*side)
            if (distance < 0.081 || t > 5.6) && !returning { part = .relax; age = 0 }
        case .relax:
            // Sit down, pointedly get on with grooming, then steal a glance.
            g.heading = seat
            g.rest = 2.76*weight*smooth(0.19,0.56,t)
            let beat = t-0.82
            let end = diversion.duration
            if beat>0 && beat<end {
                art.play(diversion,age:beat,dt:dt,weight:weight*window(beat,0,0.22,end-0.33,end),side:side)
            }
            let glance = window(beat-end,-0.08,0.35,linger,linger+0.40)
            g.look = -side*glance*weight*0.46
            art.watch = 0.62*glance*weight
            if beat>end+linger+0.40 { done=true }
        }
        if returning {
            g.heading=yaw+wrap(g.heading-yaw)*weight
            g.look *= weight
        }
        return g
    }
}
