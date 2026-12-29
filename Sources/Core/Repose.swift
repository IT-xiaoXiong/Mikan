import Foundation

extension Pastime {
    // Width of the silhouette depends on the view. Use a three-quarter
    // profile for the hind paws and turn the face towards the viewer.
    var startingHeading: Float {
        switch self {
        case .sploot: return 1.06
        case .lounge: return 1.18
        case .tailTuck: return 0.80
        case .keyboard: return 0.05
        case .puff: return 1.13
        case .nuzzle: return 0.46
        default: return 0.57
        }
    }
}

// Preserve the separate clocks for the chest, hindquarters and eyes. A
// recall multiplies all of them by the same release envelope.
struct Repose {
    var sploot: Float = 0
    var stretch: Float = 0
    var lounge: Float = 0
    var flank: Float = 0
    var tuck: Float = 0
    var listen: Float = 0
    var glance: Float = 0
    var lift: Float = 0
    var ease: Float = 0
    var active: Bool { max(sploot,stretch,lounge,flank,tuck,listen) > 0 }

    init() {}

    init(_ action: Pastime, time t: Float, weight w: Float) {
        switch action {
        case .sploot:
            // Forearms catch the weight, then the hind feet slide out
            // behind. On rising, draw them back before lifting the chest.
            sploot = w*window(t,0.06,0.71,5.61,6.30)
            stretch = w*window(t,0.34,1.14,5.19,6.01)
            ease = sploot*window(t,0.52,1.38,4.93,5.65)
            glance = window(t,2.55,2.87,3.18,3.78)
            lookUp(0)
        case .lounge:
            flank = w*window(t,0.08,0.83,5.68,6.49)
            lounge = w*window(t,0.28,1.09,5.33,6.23)
            ease = lounge*window(t,1.13,1.87,4.79,5.48)
            glance = window(t,1.94,2.38,2.99,3.71)
        case .puff,.tailTuck:
            // Wait until both calls have finished. The tail comes in
            // before the wary glance, the ears unfold before the tip.
            let age = action == .puff ? (t-2.39)*1.49 : t
            tuck = w*(action == .puff ? window(t,2.35,3.23,3.69,4.52) : window(t,0.09,0.78,2.18,3.12))
            listen = w*window(age,0.02,0.43,1.76,2.64)
            glance = window(age,0.53,0.98,1.28,1.94)
        default: break
        }
    }

    mutating func lookUp(_ proximity: Float) {
        lift = max(0.36*glance,proximity)*sploot
    }
}

// A single draw per sustained run, independent of the frame rate and the
// random stream responsible for toys and typing. Pausing during a walk,
// waking up, or dragging the cat never counts as a run.
struct RunBreak {
    private var random: ActivityRandom
    private var effort: Float = 0
    private var lastRun: Float = -.infinity
    private var available: Float = 0

    init(seed: UInt64) { random = ActivityRandom(seed:seed ^ 0x5330bbd1) }

    mutating func cancel() { effort = 0 }

    mutating func update(_ dt: Float, now: Float, running: Bool, stopped: Bool) -> Bool {
        if now < available { cancel(); return false }
        if now-lastRun > (running ? 0.23 : 1.85) { cancel() }
        if running {
            effort += dt
            lastRun = now
        }
        guard stopped && now-lastRun >= 0.32 && effort >= 0.65 else { return false }
        cancel()
        guard random.next(0,1)<0.34 else { return false }
        available = now+58
        return true
    }
}
