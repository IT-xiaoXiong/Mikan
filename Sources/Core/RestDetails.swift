import Foundation
import simd

// Render-only offsets. Never change sleep/wake, stance, the ledge anchor,
// ballistic time or the box hit area while the body settles.
struct RestDetails {
    var sink: Float = 0
    var hanging = V2.zero
    var slip: Float = 0
    var squeeze: Float = 0
    var shimmy: Float = 0
    var side: Float = 0
    var supine: Float = 0
    var dangling: Float = 0
    var toes = V2.zero
    var facePaw: Float = 0
    var slouch: Float = 0
    var shuffle: Float = 0
    var skid: Float = 0
    var shadow: Float = 0
    var highLeg: Float = 0

    // A new job or an explicit trick may own the next action while the
    // cat is still rolling out of bed. Finish folding these limbs first.
    func waking(at age: Float) -> RestDetails {
        let relax = 1-smooth(0,0.26,age)
        var pose = RestDetails()
        pose.supine = supine*relax
        pose.side = side*(1-smooth(0,0.32,age))
        pose.dangling = dangling*relax
        pose.facePaw = facePaw*relax
        pose.toes = toes*relax
        return pose
    }
}

struct RestCycle {
    private var ledge: Float = 0
    private var sleep: Float = 0
    private var period: Float = 49
    private var random: ActivityRandom

    init(seed: UInt64) { random = ActivityRandom(seed:seed ^ 0xf1aa0043) }

    mutating func reset() { ledge = 0; sleep = 0 }

    mutating func apply(_ dt: Float, pose p: Pose, expression e: inout Expression, loading: Float,
                        mayTurn: Bool, style: PerformanceProfile) {
        // An extra, slower exhale follows the original first five seconds.
        e.rest.sink = p.activity.loaf*smooth(3.9,11.18,loading)
        let rail = p.activity.performance.repose.lounge*p.activity.performance.perch
        ledge = rail > 0.015 ? ledge+dt : 0
        if ledge > 0 {
            let slip = rail*window(ledge,3.13,3.46,3.54,3.82)
            let recover = rail*window(ledge,3.51,3.81,4.05,4.79)
            let near = rail*smooth(0.17,1.67,ledge)
            let far = rail*smooth(1.29,2.92,ledge)
            e.rest.hanging = V2(near-0.39*recover,far-0.23*recover)
            e.rest.slip = slip
            e.drape = (near+far)*0.5+0.19*slip-0.38*recover
            e.nod += 0.10*slip-0.13*recover
            e.ear.x += 0.37*recover
        }

        if p.sleep <= 0.05 || !mayTurn { sleep = 0; return }
        if sleep == 0 { period = random.next(43,57) }
        sleep += dt
        let t = sleep.truncatingRemainder(dividingBy:period)
        let w = smooth(0.06,0.93,p.sleep)*(1-p.gather)
        // Arrive on one side first. Let both hips and shoulders roll back
        // down before the loose paw finally slips off the belly.
        // A shelf has room for a dreaming paw, not the full roll.
        if p.renderSize == 0 {
            e.rest.side = w*window(t,8.4,10.44,period-7.25,period-5.22)
            e.rest.supine = w*window(t,15.6,17.62,22.6,24.48)
            e.rest.dangling = w*window(t,24.05,26,period-8.55,period-6.45)
        }
        e.rest.facePaw = w*window(t,2.24,3.67,5.79,7.24)
        let flick = t.truncatingRemainder(dividingBy:11.77)
        e.ear.y += w*0.24*window(flick,1.6,1.77,1.84,2.12)
        e.tip += w*0.23*sin(12*flick)*window(flick,6.12,6.42,6.71,7.1)
        let dream = t.truncatingRemainder(dividingBy:8.57)
        let toes = w*(0.58+0.42*style.curiosity)*window(dream,3.20,3.52,3.92,4.32)
        e.rest.toes = V2(sin(dream*16),cos(dream*13))*toes
    }
}

// Only used during unoccupied time. A gesture or requested trick can always
// take ownership immediately without having to cancel another excursion.
enum IdleGesture: Int, CaseIterable {
    case sneeze, forget, stare, hesitate, sniff, slip, highLeg, shadow, slouch, settle

    func perform(_ t: Float, pose p: inout Pose, expression e: inout Expression) {
        switch self {
        case .sneeze:
            p.activity.performance.inhale = window(t,0,0.71,0.83,1.12)+0.51*window(t,1.27,1.53,1.68,1.99)
            p.slowBlink = max(p.slowBlink,window(t,1.53,1.87,2.21,2.6))
            p.activity.performance.tongue = window(t,2.12,2.23,2.29,2.46)
        case .forget:
            e.paw = window(t,0,0.46,1.98,2.61)
            e.head += 0.45*window(t,0.28,0.49,1.84,2.32)
            p.activity.performance.tongue = 0.69*window(t,0.18,0.28,2.54,2.93)
        case .stare:
            e.ear.y += 0.32*window(t,0,0.11,0.28,0.56)
            e.head -= 0.53*window(t,0.13,0.46,2.04,2.64)
            p.activity.performance.focused = window(t,0.16,0.30,2.22,2.48)
            p.activity.chew = window(t,0.61,0.84,1.81,2.12)*(0.23+0.21*sin(34*t))
        case .hesitate:
            p.activity.performance.crouch = 0.44*window(t,0,0.49,0.52,0.93)+0.30*window(t,0.98,1.23,1.42,1.73)
            p.activity.loaf = window(t,1.67,2.43,3,3.78)
        case .sniff:
            e.paw = -window(t,0.18,0.42,0.83,1.34)
            e.nod += 0.37*window(t,0.36,0.7,1.15,1.62)
            p.activity.sniff = window(t,1.09,1.4,2.26,2.48)*(0.56+0.31*cos(13*t))
        case .slip:
            e.rest.skid = window(t,0.29,0.55,0.72,1.14)
            e.nod += 0.24*e.rest.skid
            e.ear.x += 0.38*window(t,0.51,0.68,0.82,1.23)
            p.activity.wash = window(t,1.21,1.73,2.86,3.29)
            p.activity.lick = window(t,1.73,1.91,2.01,2.24)+window(t,2.3,2.44,2.55,2.79)
            p.activity.performance.tongue = p.activity.lick
        case .highLeg:
            e.rest.highLeg = window(t,0.08,0.64,2.74,3.44)
            e.head += p.tailSide*1.38*window(t,0.36,0.93,1.29,1.71)
            e.nod += 0.52*window(t,0.42,0.87,1.38,1.84)
            p.activity.performance.tongue = window(t,0.83,1.01,2.26,2.61)
            e.ear.x += 0.33*window(t,1.21,1.33,1.43,1.78)
        case .shadow:
            e.eye.y -= 0.58*window(t,0.01,0.13,0.56,0.91)
            e.rest.shadow = window(t,0.45,0.72,0.91,1.47)
            p.activity.puff = 0.55*window(t,0.40,0.68,1.19,2.21)
            p.activity.performance.alert = window(t,0.21,0.34,1.18,1.83)
            e.nod += 0.19*window(t,1.55,1.93,2.38,2.82)
        case .slouch:
            e.rest.slouch = window(t,0.06,0.91,2.77,3.68)
            e.nod += 0.29*e.rest.slouch
            p.slowBlink = max(p.slowBlink,0.84*window(t,1.42,1.94,2.36,2.84))
        case .settle:
            e.rest.shuffle = sin(t*5.36)*window(t,0.03,0.37,1.95,2.46)
            e.head += 0.41*e.rest.shuffle
            p.activity.loaf = window(t,1.94,2.67,3.16,3.78)
        }
    }
}
