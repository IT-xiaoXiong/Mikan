import Foundation
import simd

// A performance describes *joint* targets, never an affine transform of a
// rendered animal. All channels return to neutral, including when recalled.
struct PlayMotion {
    var repose = Repose()
    var pet: Float = 0
    var chin: Float = 0
    var knead: Float = 0
    var paws = V2.zero
    var belly: Float = 0
    var rollChest: Float = 0
    var rollHip: Float = 0
    var rock: Float = 0
    var embrace: Float = 0
    var touchOffset = V2.zero
    var tailTap: Float = 0
    var sulk: Float = 0
    var swish = V2.zero // seconds since braking, strength
    var wrists = V2.zero
    var kick = V2.zero
    var beg: Float = 0
    var reach = V2.zero
    var counter: Float = 0
    var crouch: Float = 0
    var prowl: Float = 0  // Low moving shoulders, without suppressing planted steps.
    var flatten: Float = 0  // Chest between the elbows when watching prey.
    var dart: Float = 0
    var catchBird: Float = 0
    var regret: Float = 0
    var wiggle: Float = 0
    var haunch: Float = 0
    var coil: Float = 0
    var gatherLegs: Float = 0
    var frontPlant: Float = 0
    var rearImpact: Float = 0
    var landingOffset = V2.zero
    var prayer: Float = 0
    var bow: Float = 0
    var hiss: Float = 0
    var turnOver: Float = 0
    var leap: Float = 0
    var verticalJump = false
    var startle: Float = 0
    var pullPaws = V2.zero
    var launch: Float = 0
    var land: Float = 0
    var alert: Float = 0
    var external = false
    var ball = V4.zero
    var bat: Float = 0
    var box: Float = 0
    var hide: Float = 0
    var peek: Float = 0
    var perch: Float = 0
    var shiver: Float = 0
    var shake: Float = 0
    // Signed support shift, then two progressively softer flicks per ankle.
    var brace: Float = 0
    var rearLift = V2.zero
    var flick: Float = 0
    var hipShift: Float { rearLift.y - rearLift.x }

    mutating func shakeSand(_ time: Float, weight: Float) {
        let second = time >= 0.98
        let t = second ? time-0.98 : time
        let lift = weight*window(t,0.08,0.31,0.66,0.92)
        rearLift = second ? V2(0,lift) : V2(lift,0)
        let first = window(t,0.26,0.34,0.37,0.47)
        let last = window(t,0.47,0.54,0.56,0.70)
        flick = lift*(first+0.72*last)
        content = 0.53*lift
    }

    var scratch: Float = 0
    var itch: Float = 0
    var spin: Float = 0
    // Time within a particular pursuit. The ordinary gait may change its
    // camera-facing side during a turn, but a chase owns one anatomical side.
    var pursuit: Float?
    var ending: TailFinish?
    var cup: Float = 0       // muzzle (+), tucked between forepaws (-)
    var tongue: Float = 0
    var yawnGap: Float = 0
    var sneeze: Float = 0
    var inhale: Float = 0
    var content: Float = 0
    var focused: Float = 0

    // 只在越过动作阈值时发声，两个场地沿用相同的优先级。
    func cue(after previous: PlayMotion) -> Cue? {
        if leap > 0.07 && previous.leap <= 0.07 { return .hop }
        if bat > 0.92 && previous.bat <= 0.92 { return .toy }
        if previous.pet < 0.52 && pet >= 0.52 ||
            previous.knead < 0.49 && knead >= 0.49 && pet == 0 { return .purr }
        if previous.hiss < 0.30 && hiss >= 0.30 { return .hiss }
        if previous.yawnGap < 0.46 && yawnGap >= 0.46 { return .yawn }
        if previous.shake < 0.44 && shake >= 0.44 { return .rustle }
        if previous.sneeze < 0.55 && sneeze >= 0.55 { return .sneeze }
        return nil
    }

    // Outward and forward offsets on the floor. The contact planner and
    // the inverse projection must agree even for an oblique approach.
    func stalkPad(front: Bool) -> V2 {
        let spread = front ? V2(0.275,0.97) : V2(0.128,-0.265)
        return spread*prowl
    }

    static func jumpProgress(_ t: Float) -> Float {
        // Keep horizontal momentum through take-off and brake on contact.
        let u = sat((t-0.77)/0.58)
        return 0.64*u + 0.36*smooth(0,1,u)
    }
    static func yarnTravel(_ t: Float) -> Float {
        // Follow the first bat after a short reaction beat so the whole
        // ball, including its white outline, stays within the draw surface.
        1.62*smooth(1.27,2.31,t) + 0.58*smooth(3.12,3.65,t)
    }
    static let rise: Float = 2.36, reachAcross: Float = 0.57
    static var up: Float { atan2(reachAcross,-rise/floorProjection) }
    static func rimTravel(_ t: Float) -> Float { smooth(2.30,4.25,t) }
    static func rimHeading(_ t: Float, takeoff: Float = up) -> Float {
        // Remain back-to-camera until the rear paws have taken the weight.
        let turn = lerp(takeoff,.pi/2,smooth(1.53,2.22,t))
        return lerp(turn,0.32,smooth(4.16,4.80,t))
    }
    init() {}
    init(_ action: Pastime, _ t: Float, _ w: Float, _ side: Float) {
        self.init()
        guard w > 0 else { return }
        switch action {
        case .sploot,.lounge,.tailTuck,.puff:
            repose = Repose(action,time:t,weight:w)
        case .caress:
            pet = w*window(t,0,0.37,2.99,3.58)
            chin = pet*(0.76+0.24*sin(4.35*t-1.1))
            content = pet*window(t,0.18,0.55,2.74,3.22)
            knead = w*window(t,1.12,1.79,2.82,3.58)
        case .knead:
            knead = w*window(t,0.04,0.67,3.55,4.24)
            content = knead*(0.65 + 0.26*cos(t*3.3))
        case .belly:
            // Lower the chest onto a supporting paw, then let the hips
            // follow. On the way up the hind feet land before the push.
            belly = w*window(t,0.04,0.78,4.56,5.17)
            rollChest = belly*window(t,0.21,1.15,4.12,4.82)
            rollHip = belly*window(t,0.49,1.49,3.92,4.55)
            // The high foot stretches, the other answers, then a pause
            // before one lazy reach. The forepaws have a slower rhythm.
            kick.x = rollHip*(window(t,1.39,1.64,1.72,2.04)+0.62*window(t,2.88,3.22,3.41,3.86))
            kick.y = rollHip*(window(t,1.83,2.06,2.11,2.44)+0.27*window(t,3.37,3.54,3.58,3.83))
            wrists.x = rollChest*(window(t,0.97,1.35,1.43,1.88)+0.66*window(t,2.72,3.04,3.19,3.74))
            wrists.y = rollChest*window(t,1.77,2.24,2.51,2.96)
            rock = rollChest*(window(t,0.81,1.23,1.29,1.76) - 0.73*window(t,1.79,2.27,2.44,2.92)
                   + 0.54*window(t,2.95,3.36,3.48,3.97))
            content = belly*(0.75*window(t,0.41,0.67,0.83,1.14) + window(t,2.06,2.39,2.72,3.04)
                    + 0.59*window(t,3.47,3.76,3.93,4.26))
        case .beg:
            beg = w*window(t,0.18,0.76,2.10,2.73)
            crouch = w*0.3*window(t,0,0.16,0.19,0.39)
            counter = beg*sin(t*5.38)*0.082
            reach.x = beg*(window(t,0.72,0.97,1.06,1.32)+0.38*window(t,1.52,1.80,1.91,2.15))
            reach.y = beg*window(t,1.16,1.45,1.58,1.97)
            alert = w*window(t,0,0.25,2.08,2.73)
        case .pray:
            // Three uneven, two-paw bows. The head follows the wrists.
            beg = w*window(t,0.18,0.76,2.94,3.57)
            prayer = beg
            crouch = w*0.28*window(t,0,0.16,0.19,0.39)
            let lift = window(t,0.56,0.90,0.98,1.24)
                     + window(t,1.27,1.51,1.58,1.83)
                     + window(t,1.92,2.28,2.48,2.79)
            reach = V2(repeating:lift*beg)
            bow = beg*(window(t,1.02,1.29,1.34,1.53) + window(t,1.61,1.87,1.94,2.21)
                     + window(t,2.53,2.84,2.92,3.26))
            alert = w*window(t,0,0.28,2.83,3.52)
            counter = 0.042*beg*sin(5.1*t)
        case .chase,.perch:
            alert = w*window(t,0,0.29,1.65,2.33)
            crouch = w*window(t,0.02,0.33,0.68,0.87)
            wiggle = crouch*sin(22*t)*window(t,0.17,0.32,0.65,0.74)
            let progress = Self.jumpProgress(t)
            leap = w*4*progress*(1-progress)
            launch = w*window(t,0.68,0.95,1.14,1.39)
            land = w*window(t,1.21,1.37,1.42,1.71)
            if action == .perch {
                haunch = w*window(t,0.045,0.30,0.52,0.70)
                coil = w*window(t,0.49,0.681,0.704,0.835)
                wiggle = haunch*sin(23*t-2.5)
                gatherLegs = w*window(t,0.91,1.107,1.222,1.388)
                frontPlant = w*window(t,1.01,1.157,1.39,1.544)
                rearImpact = w*window(t,1.30,1.407,1.45,1.66)
                land = w*window(t,1.118,1.257,1.323,1.583)
                perch = w*smooth(4.77,5.47,t)
                content = perch*window(t,5.43,5.72,5.84,6.18)
            }
            if action == .chase { tongue = w*window(t,1.77,1.88,1.98,2.18) }
        case .yarn:
            // Rotate with the distance rolled, retaining the direction of
            // spin on the bounce. The ball and the desktop share one clock.
            let first = 1-pow(1-sat((t-0.89)/1.28),2)
            let second = 1-pow(1-sat((t-2.92)/0.78),2)
            let bounce = smooth(3.64,4.38,t)
            let travelled = 1.52*first + 1.24*second - 1.32*bounce
            let x = 1.65 + travelled - Self.yarnTravel(t)
            let y = -0.953 + 0.33*abs(sin(first*Float.pi*2))*(1-first)
                + 0.23*sin(second*Float.pi) + 0.17*sin(bounce*Float.pi)
            ball = V4(-side*x,y,side*travelled/0.37,w*window(t,0.04,0.47,5.08,5.73))
            bat = w*(window(t,0.44,0.84,0.92,1.24)+window(t,2.57,2.88,2.97,3.22))
            alert = w*window(t,0,0.16,4.83,5.55)
            crouch = w*(0.54*window(t,0.12,0.5,0.63,0.91)+0.53*window(t,3.92,4.19,4.36,4.95))
        case .box:
            box = w*window(t,0,0.48,5.76,6.39)
            hide = box*(0.57*window(t,0.55,1.06,1.46,1.84)+window(t,2.03,2.65,3.63,4.13))
            peek = box*window(t,3.63,4.12,5.01,5.66)
            alert = box*window(t,3.62,3.92,5.24,5.70)
        case .edge:
            peek = w*window(t,0.08,0.87,3.82,4.64)
            alert = peek
        case .shake:
            shake = w*window(t,0.12,0.37,1.15,1.71)
            shiver = shake*sin(t*31.5)
        case .scratch:
            scratch = w*window(t,0.1,0.64,2.34,2.89)
            itch = scratch*sin(t*26.5)*window(t,0.59,0.85,2.12,2.4)
            content = scratch
        case .tail:
            spin = w*window(t,0.31,0.94,2.76,3.65)
            alert = w*window(t,0,0.31,2.8,3.5)
        case .blep:
            tongue = w*window(t,0.54,0.82,2.21,2.43)
        case .hiss:
            alert = w*window(t,0,0.22,1.42,2.10)
            hiss = w*window(t,0.39,0.57,1.06,1.38)
            inhale = w*window(t,0,0.27,0.31,0.52)
            crouch = alert*0.38
            shiver = hiss*0.18*sin(t*34)
            content = w*window(t,1.58,1.76,1.85,2.13)
        case .yawn: yawn(t,weight:w)
        case .sneeze:
            inhale = w*window(t,0.08,0.55,0.61,0.74)
            sneeze = w*window(t,0.61,0.73,0.79,1.11)
        case .hunt: alert = w*window(t,0,0.52,1.92,2.84)
        case .wash: tongue = w*(window(t,0.72,0.85,0.94,1.09)+window(t,1.22,1.33,1.39,1.55))
        default: break
        }
        if knead > 0 {
            let cycle = 0.5 + 0.5*sin(t*7.42)
            paws = V2(smooth(0.24,0.91,cycle),smooth(0.24,0.91,1-cycle))*knead
        }
        focused = max(alert,bat,peek)
    }
}
