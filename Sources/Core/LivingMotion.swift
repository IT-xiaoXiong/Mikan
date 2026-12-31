import Foundation
import simd

// The live performance is separate from catalog poses and recorded skits.
// Never feed these offsets back into the foot solver, turn planner or nap clock.
struct Expression {
    var ear = V2.zero
    var eye = V2.zero
    var peek: Float = 0        // signed, only the near eyelid opens
    var head: Float = 0
    var nod: Float = 0
    var chest: Float = 0
    var breath: Float = 0
    var melt: Float = 0
    var drape: Float = 0
    var lag: Float = 0
    var paw: Float = 0         // signed, holds a paw halfway through a step
    var reach: Float = 0
    var press: Float = 0
    var tip: Float = 0

    func raisedPaw(side: Float) -> V3 {
        V3(side*(0.53+reach*1.05),0.84+0.58*reach-0.41*press,1.07+0.4*reach)
    }
}

struct PerformanceProfile {
    let notice, curiosity, pace, hesitation, followThrough: Float
    init(_ nature: Temperament) {
        let values: (Float,Float,Float,Float,Float)
        switch nature {
        case .close:    values = (0.15,0.96,1.02,0.23,0.89)
        case .playful:  values = (0.18,1.00,1.27,0.13,1.00)
        case .shy:      values = (0.42,0.57,0.91,0.61,0.45)
        case .sleepy:   values = (0.62,0.38,0.70,0.74,0.26)
        case .curious:  values = (0.21,0.88,0.96,0.41,0.77)
        case .reserved: values = (0.73,0.42,0.83,0.55,0.32)
        }
        (notice,curiosity,pace,hesitation,followThrough) = values
    }
}

extension ResolvedAppearance {
    var shortTail: Bool { tailStyle == .short || (tailStyle == .original && anatomy.bobtail) }

    var chaseTurns: Float { shortTail ? 0 : (anatomy.width > 1.05 || anatomy.legs < 0.9 ? 1 : 2) }

    // A short-tailed cat looks behind the other shoulder, then checks again.
    // Keep the same duration as the original trick, including the exit.
    func tailTurn(_ t: Float, side: Float) -> Float {
        if shortTail {
            let look = window(t,0.26,0.94,1.24,1.84) - window(t,1.71,2.28,2.73,3.42)
            return -side*1.24*look
        }
        let spin = chaseTurns*tau*smooth(0.34,3.32,t)
        let skid = (tailStyle == .long ? 0.48 : 0.19)*window(t,2.84,3.23,3.32,3.72)
        return -side*(spin+skid)
    }

    func tailLook(_ t: Float, side: Float) -> Float {
        let check: Float = shortTail ? 1-2*smooth(1.55,1.93,t) : 1
        return -0.68*side*check*window(t,0,0.47,3.28,3.74)
    }

    func chasingTail(_ art: inout ActivityPose, t: Float, weight: Float) {
        art.performance.pursuit = t
        if shortTail {
            // Uncoil between the glances, rather than remaining bent towards
            // the first shoulder while looking over the second.
            art.performance.spin *= 0.36*(1-smooth(1.18,1.77,t))
            art.performance.peek = weight*window(t,2.55,2.89,3.37,3.73)
            art.sniff = weight*window(t,1.11,1.33,1.49,1.74)
        } else {
            art.performance.shiver = weight*window(t,3.12,3.28,3.43,3.76)*sin((t-3.12)*13)
            art.performance.content = weight*window(t,3.14,3.34,3.43,3.75)
        }
    }
}

private struct Attention {
    private var age: Float = 10
    private var target = V2.zero
    private var strength: Float = 0
    private var hearing: Float = 0
    private var eyes = V2.zero
    private var head: Float = 0
    private var chest: Float = 0

    mutating func apply(_ dt: Float, local: V2, motion: V2, signal: Bool, available: Bool,
                        sleeping: Bool, style: PerformanceProfile, offset e: inout Expression) {
        age += dt
        let distance = simd_length(local)
        let speed = simd_length(motion)/dt
        let stimulus = smooth(0.46,6.8,speed)*(1-smooth(3,8,distance))
        // A change of direction during the same sweep steers the eyes.
        // Do not restart the ear flick or extend a glance indefinitely.
        if signal || (available && stimulus > 0.1 && age > 1.35 && speed < 26) {
            age = 0
            target = local
            strength = signal ? 1 : stimulus
            hearing = local.x < 0 ? -1 : 1
        } else if age < 0.64 && speed > 0.38 && speed < 20 && distance < 6 {
            target += (local-target)*damp(12,dt)
        }
        guard available else {
            eyes = .zero
            head = 0
            chest = 0
            return
        }
        let flick = window(age,0,0.075,0.21,0.49)*(0.45+0.55*strength)
        if hearing > 0 { e.ear.x += 0.31*flick } else { e.ear.y += 0.31*flick }
        let attend = smooth(style.notice,style.notice+0.29,strength)
        if sleeping {
            e.peek = hearing*attend*window(age,0.17,0.41,0.75,1.21)*0.54
            return
        }
        let dir = target/max(1,simd_length(target))
        let glance = attend*window(age,0.052,0.123,0.59,1.02)
        eyes += (dir*glance-eyes)*damp(45,dt)
        let chase = style.curiosity*attend*dir.x
        head += (chase*window(age,0.145,0.36,0.70,1.13)-head)*damp(17,dt)
        chest += (chase*window(age,0.31,0.56,0.78,1.29)-chest)*damp(13,dt)
        e.eye = V2(eyes.x*0.67,eyes.y*0.38)
        e.head = head*0.41
        e.chest = chest*0.095
    }
}

// The midnight beat needs a real run of typing. It uses elapsed time only,
// never a key, a foreground app name, an audio stream or an extra timer.
struct NightTyping {
    private var continuous: Float = 0
    private var cooldown: Float = 0
    private var phase: Float = 10
    var resting: Bool { phase > 2.44 && phase < 6.86 }

    mutating func stop() {
        continuous = 0
        phase = 10
    }

    mutating func advance(_ dt: Float, now: Float, hour: Int, atBoard: Bool, active: Bool) {
        guard atBoard, hour == 23 || (0...4).contains(hour) else { stop(); return }
        continuous = active ? continuous+dt : 0
        if phase < 7.5 {
            phase += dt
        } else if continuous >= 16 && now >= cooldown {
            phase = 0
            cooldown = now+1200
            continuous = 0
        }
    }

    func express(_ p: inout Pose) {
        guard phase < 7.5 else { return }
        let t = phase
        let nod = window(t,0.09,0.92,1.02,1.25)
        let twitch = window(t,1.06,1.24,1.33,1.70)
        let close = window(t,2.52,3.18,5.75,6.67)
        let curl = window(t,3.01,3.83,5.74,6.52)
        p.expression.nod += 0.49*nod-0.13*twitch+0.27*curl
        p.expression.ear.x += 0.46*twitch
        p.slowBlink = max(p.slowBlink,nod,close)
        p.activity.keyboard.reveal *= 1-window(t,2.53,3.12,6.23,6.83)
        p.activity.loaf = curl
        p.activity.performance.yawnGap = 0.71*window(t,5.81,6.12,6.36,6.73)
    }
}

struct LivingMotion {
    private var attention = Attention()
    private var effort: Float = 0
    private var phase: Float = 0
    private var rest: Float = 0
    private var swing: Float = 0
    private var velocity: Float = 0
    private var wake: Float = 10
    private var wakeStyle = 0
    private var lastSleep: Float = 0
    private var random: ActivityRandom
    private var signal = false
    private var untilSignal: Float = 0
    private var nextQuirk: Float
    private var quirk = 0
    private var quirkAge: Float = 10
    private var identity = ""

    init(seed: UInt64) {
        random = ActivityRandom(seed:seed ^ 0xa5c19ef1)
        nextQuirk = random.next(37,83)
    }
    mutating func heardSomething() {
        if untilSignal <= 0 { signal = true; untilSignal = 2.8 }
    }

    mutating func advance(_ dt: Float, pose p: inout Pose, local: V2, step: V2, options o: Options,
                          idle: Bool, available: Bool, active: Pastime?, protected: Bool, time: Float) {
        let traits = o.resolvedAppearance
        if identity != traits.identityKey {
            if !identity.isEmpty { self = LivingMotion(seed:random.seed) }
            identity = traits.identityKey
        }
        untilSignal -= dt
        defer { signal = false }
        if protected {
            attention = Attention()
            quirkAge = 10
            return
        }
        let style = PerformanceProfile(o.nature)
        let movement = p.walk*p.run
        effort += (movement-effort)*damp(movement > effort ? 2.9 : 0.26,dt)
        phase = (phase + dt*(2.04+effort*3.23-0.53*p.sleep)).truncatingRemainder(dividingBy:tau)
        let sleeping = p.sleep > 0.81
        let precise = max(p.coverEyes,p.activity.keyboard.reveal,p.activity.workPanel.reveal,p.wheelPaw.focus,
                          p.grip,p.hop,p.dazed,p.left,p.right,p.tuck,p.activity.performance.leap) > 0.01
        let free = available && !precise
        var e = p.expression
        attention.apply(dt,local:local,motion:step,signal:signal,available:free && idle,
                        sleeping:sleeping,style:style,offset:&e)
        if signal && !idle && p.coverEyes == 0 { e.ear.y += 0.07 }
        if !precise {
            // Keep each breath continuous across a sprint, landing and recovery.
            let pant = sin(p.time*2.04+sin(p.time*0.88)*0.46)
            e.breath = effort*(0.045*sin(phase)-0.021*pant)+p.sleep*(sin(phase)-pant)*0.019
            let loading = max(p.activity.loaf,p.activity.performance.repose.sploot)
            rest = loading > 0.10 ? rest+dt : 0
            let settle = smooth(0.37,p.activity.loaf > 0 ? 4.9 : 1.43,rest)
            e.melt = loading*settle*min(1.14,traits.anatomy.width)
            e.drape = p.activity.performance.repose.lounge*p.activity.performance.perch
            let lock = max(p.activity.performance.hide,p.activity.performance.spin,p.sleep)
            let pull = (p.turn*0.23+p.brake*0.15)*(1-lock)
            velocity += dt*((pull-swing)*121 - velocity*(17-3.4*traits.anatomy.mane))
            swing += dt*velocity
            e.lag = (1-lock)*swing*(traits.shortTail ? 0.38 : traits.tailStyle == .long ? 1.22 : 1)
        }
        wake += dt
        if lastSleep > 0.7 && p.sleep <= 0.7 {
            wake = 0
            wakeStyle = Int(random.next(0,3))
        }
        lastSleep = p.sleep
        if !precise && wake < 1.72 && active == nil {
            if wakeStyle == 0 {
                e.ear.x += 0.26*window(wake,0,0.17,0.41,0.84)
                p.slowBlink = max(p.slowBlink,window(wake,0.52,0.72,0.83,1.1))
            } else if wakeStyle == 1 {
                e.nod += 0.18*window(wake,0,0.28,0.39,0.65)
                p.activity.performance.tongue = max(p.activity.performance.tongue,0.62*window(wake,0.56,0.73,1.12,1.55))
            } else {
                e.head += p.tailSide*0.31*window(wake,0.03,0.24,0.50,0.79)
                e.tip += 0.35*sin(9*wake)*window(wake,0,0.32,0.79,1.23)
            }
        }
        if free && idle && !sleeping && p.walk < 0.12 && p.sleep < 0.1 && o.habits.canPlay {
            if time >= nextQuirk {
                quirkAge = 0
                quirk = Int(random.next(0,5))
                nextQuirk = time+random.next(83,181)
            }
            quirkAge += dt
            if quirkAge < 3.8 { idleBeat(quirk,age:quirkAge,pose:&p,expression:&e) }
        } else { quirkAge = 10 }
        e.ear *= 1-0.63*traits.anatomy.fold
        p.expression = e
    }

    // Autonomous beats own no input and never replace a requested performance.
    private func idleBeat(_ index: Int, age t: Float, pose p: inout Pose, expression e: inout Expression) {
        switch index {
        case 0: // A sneeze that never arrives.
            p.activity.performance.inhale = window(t,0,0.71,0.83,1.12)+0.51*window(t,1.27,1.53,1.68,1.99)
            p.slowBlink = max(p.slowBlink,window(t,1.53,1.87,2.21,2.6))
            p.activity.performance.tongue = window(t,2.12,2.23,2.29,2.46)
        case 1: // One paw up, completely lost the thread of washing.
            e.paw = window(t,0,0.46,1.98,2.61)
            e.head += 0.45*window(t,0.28,0.49,1.84,2.32)
            p.activity.performance.tongue = 0.69*window(t,0.18,0.28,2.54,2.93)
        case 2:
            e.ear.y += 0.32*window(t,0,0.11,0.28,0.56)
            e.head -= 0.53*window(t,0.13,0.46,2.04,2.64)
            p.activity.performance.focused = window(t,0.16,0.30,2.22,2.48)
            p.activity.chew = window(t,0.61,0.84,1.81,2.12)*(0.23+0.21*sin(34*t))
        case 3: // Two false starts, then tuck the paws away.
            p.activity.performance.crouch = 0.44*window(t,0,0.49,0.52,0.93)+0.30*window(t,0.98,1.23,1.42,1.73)
            p.activity.loaf = window(t,1.67,2.43,3,3.78)
        default:
            e.paw = -window(t,0.18,0.42,0.83,1.34)
            e.nod += 0.37*window(t,0.36,0.7,1.15,1.62)
            p.activity.sniff = window(t,1.09,1.4,2.26,2.48)*(0.56+0.31*cos(13*t))
        }
    }
}
