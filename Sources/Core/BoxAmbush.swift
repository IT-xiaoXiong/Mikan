import Foundation
import simd

// Extend only the time between landing and leaving. The ballistic part
// of either jump still runs on the original clock, including a recall.
struct BoxAmbush {
    static let pause: Float = 4.4
    static func effort(_ cat: ResolvedAppearance) -> Float {
        let a = cat.anatomy
        return sat(5.8*(a.width-0.97)+1.66*(1-a.legs)+0.22*a.mane)
    }
    static func clock(_ t: Float, top: Bool) -> Float {
        let a: Float = top ? 1.27 : 1.78
        let b: Float = top ? 2.35 : 3.72
        return t - pause*sat((t-a)/(b-a+pause))
    }

    private var time: Float = 0
    private var sinceStrike: Float = 10
    private var side: Float = 1
    private var sameSide = false
    private var look: Float = 0
    private var travel: Float = 0
    private var intent: Float = 0
    private var previous: V2?
    private(set) var strikes = 0
    private(set) var missed = false
    private(set) var sound = false
    private(set) var wobble: Float = 0

    mutating func advance(_ dt: Float, t: Float, cursor: V2, unit: Float, allowed: Bool, style: PerformanceProfile) {
        let step = cursor-(previous ?? cursor)
        previous = cursor
        time = t
        sound = false
        sinceStrike += dt
        let speed = simd_length(step)/dt
        let near = abs(cursor.y) < 1.21 && abs(cursor.x) < 2.54
        let watching = allowed && near && t >= 0 && t < 5.55
        let wanted = watching ? max(-1,min(1,cursor.x*0.75)) : (sameSide ? 0.53*side : 0)
        look += (wanted-look)*damp(watching ? 12 : 4,dt)
        // Reject a single warp, slow drift and motion of the *cat* underneath
        // a stationary pointer. One stroke can produce at most one contact.
        if watching && speed > 1.18 && speed < 28 && abs(step.x) > 0.65*abs(step.y) &&
            abs(step.x)*unit < max(15,0.57*unit) {
            if travel*step.x < 0 { travel = 0 }
            travel += step.x
            let incoming: Float = travel > 0 ? -1 : 1
            let learned = incoming == side && strikes > 0
            let threshold = (learned ? 0.17 : 0.32)+style.hesitation*0.15
            if abs(travel) >= threshold && abs(cursor.x) < (learned ? 2.05 : 1.69) &&
                sinceStrike > 1.07 && t < 4.71 {
                sameSide = learned
                side = incoming
                travel = 0
                intent = (learned ? 0.045 : 0.12)+style.hesitation*0.094
                sinceStrike = 0
                missed = false
                strikes += 1
            }
        } else { travel = 0 }
        let age = sinceStrike-intent
        if age >= 0.13 && age-dt < 0.13 {
            missed = !watching || abs(cursor.x-side*0.91) > 1.28
            sound = true
        }
        wobble = sin(31*age)*window(age,0.07,0.15,0.23,0.52)*(missed ? 0.032 : 0.07)
        if missed { wobble += 0.044*sin((age-0.75)*16)*window(age,0.74,0.81,0.91,1.09) }
    }

    func pose(_ p: inout Pose, weight: Float, cat: ResolvedAppearance, style: PerformanceProfile) {
        let w = weight*window(time,-0.12,0.17,5.13,5.54)
        guard w > 0 else { return }
        let age = sinceStrike-intent
        let wave = strikes == 0 ? window(time,0.29,0.66,0.89,1.41) : 0
        let paw = window(age,-intent,0.11,missed ? 0.61 : 0.22,missed ? 0.95 : 0.48)
        let reach = window(age,0,0.13,0.19,missed ? 0.82 : 0.41)
        let nap = strikes == 0 ? smooth(3.18,4.42,time)*(1-abs(look)) : 0
        let peek = window(time,0.01,0.39,1.11,1.57)+window(time,2.08,2.39,3.1,3.48)
        let alert = max(abs(look),wave,window(age,-intent,0.08,0.37,0.82))
        p.activity.performance.hide *= 1-w*max(0.73*peek,alert)
        p.activity.performance.focused = max(p.activity.performance.focused,alert*w)
        p.expression.paw = side*w*max(paw,0.81*wave)
        p.expression.reach = (reach+wave*0.5)*cat.anatomy.legs
        p.expression.eye.x = look*w*0.68
        p.expression.head = w*look*(0.20+0.17*style.curiosity)
        p.expression.nod = w*(0.19*nap+0.13*window(age,0.31,0.48,0.71,1.13))
        p.expression.tip = w*(0.32+0.34*style.followThrough)*sin(time*6.7)*(1-nap)
        p.expression.ear = V2(max(0,look),max(0,-look))*w*0.29
        p.slowBlink = max(p.slowBlink,nap*w)
        p.squash -= 0.84*max(0,cat.anatomy.width-1)*w
    }
}
