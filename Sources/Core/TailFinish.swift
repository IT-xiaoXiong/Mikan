import Foundation

// The host projects a single rig for both pointer contact and interrupted
// tail poses. No rendering dependency or screen coordinates in the core.
struct TailSample {
    let point: V2
    let links: [V4]
}

// A tail choice can change in place without changing the saved cat ID.
// Transient poses and contacts belong to the shape that created them.
struct TailIdentity: Equatable {
    let cat: String
    let style: TailStyle

    init(_ appearance: ResolvedAppearance) {
        cat = appearance.identityKey
        style = appearance.shortTail ? .short : appearance.tailStyle
    }
}

struct TailRelease {
    static let duration: Float = 0.66
    let links: [V4]
    let yaw: Float
    var age: Float
}

// A desktop encore only. Preview, shelf and script clocks always retain the
// original pursuit duration. No extra action IDs or persisted options.
enum TailFinish: Int, CaseIterable {
    case nibble, dizzy, groom, tickle, hug, check

    var duration: Float {
        switch self {
        case .nibble: return 2.24
        case .dizzy: return 1.94
        case .groom: return 2.10
        case .tickle: return 2.38
        case .hug: return 3.92
        case .check: return 1.98
        }
    }

    func perform(_ art: inout ActivityPose, age t: Float, weight w: Float) {
        guard t >= 0, t <= duration else { return }
        let settle = w*window(t,0,0.35,duration-0.41,duration)
        art.performance.ending = self
        switch self {
        case .nibble:
            art.performance.cup = w*window(t,0,0.84,1.47,2.21)
            art.chew = w*(window(t,0.76,0.90,1.02,1.15)+window(t,1.17,1.28,1.34,1.46))
            art.performance.focused = settle
            art.performance.content = w*window(t,1.28,1.52,1.87,2.21)
        case .dizzy:
            let wobble = settle*sin(8.4*t)*exp(-0.85*t)
            art.performance.shiver = 1.9*wobble
            art.performance.counter = -0.17*wobble
            art.performance.content = 0.84*settle
            art.performance.tongue = w*window(t,0.61,0.80,1.29,1.71)
        case .groom:
            art.performance.alert = w*window(t,0,0.12,0.31,0.58)
            art.wash = w*window(t,0.32,0.79,1.61,2.09)
            art.lick = w*(window(t,0.75,0.91,1,1.19)+window(t,1.14,1.29,1.36,1.56))
            art.wipe = w*window(t,1.42,1.63,1.73,1.98)
            art.performance.tongue = art.lick
        case .tickle:
            art.performance.cup = w*window(t,0,0.74,0.94,1.62)
            art.performance.inhale = w*window(t,0.82,1.27,1.34,1.47)
            art.performance.sneeze = w*window(t,1.34,1.47,1.55,1.94)
            art.performance.shiver = 0.36*art.performance.sneeze*sin(28*t)
            art.performance.tongue = w*window(t,1.88,2.01,2.11,2.25)
        case .hug:
            art.loaf = w*window(t,0,0.98,3.22,3.91)
            art.performance.cup = -w*window(t,0.18,1.12,3,3.83)
            art.performance.content = w*window(t,0.76,1.46,3.12,3.81)
        case .check:
            art.performance.peek = settle
            art.sniff = w*window(t,0.11,0.41,0.54,0.81)
            art.performance.brace = w*window(t,0.48,0.81,1.19,1.52)
            art.performance.tongue = w*window(t,1.31,1.54,1.61,1.84)
        }
    }
}

struct TailRepertoire {
    private var random: ActivityRandom
    private var previous: [String:TailFinish] = [:]
    private(set) var selected: TailFinish = .dizzy
    private var owner: String?

    func matches(_ cat: ResolvedAppearance) -> Bool {
        owner == cat.identityKey && cat.shortTail == (selected == .check)
    }

    init(seed: UInt64) { random = ActivityRandom(seed:seed ^ 0xba817cad) }

    mutating func begin(_ cat: ResolvedAppearance, nature: Temperament) {
        owner = cat.identityKey
        guard !cat.shortTail else { selected = .check; return }
        let preferred: TailFinish
        switch nature {
        case .playful: preferred = .nibble
        case .sleepy,.close: preferred = .hug
        case .reserved: preferred = .groom
        case .curious: preferred = .tickle
        case .shy: preferred = .dizzy
        }
        let last = previous[cat.identityKey]
        let choices = TailFinish.allCases.filter { $0 != .check && $0 != last }
        selected = random.pick(choices) { $0 == preferred ? 3 : 1 }
        previous[cat.identityKey] = selected
    }
}
