import Foundation

// Keep the scroll axes separate all the way from AppKit / RAWINPUT.
// Pick a dominant axis once so a diagonal trackpad gesture doesn't flicker.
enum WheelDirection {
    case up, down, left, right

    var horizontal: Bool { self == .left || self == .right }
    var sign: Float { self == .up || self == .right ? 1 : -1 }
    var heading: Float {
        switch self {
        case .up: return .pi
        case .down: return 0
        case .left: return -1.35
        case .right: return 1.35
        }
    }
}

// One pending beat is enough, regardless of the number of trackpad samples.
struct WheelPlay {
    private enum Kind { case roll, rake }
    private var random: ActivityRandom
    private var kind = Kind.rake
    private static let gestureGap: Float = 0.44
    private var lastInput: Float = -20
    private var queued = false
    private var pending = WheelDirection.down
    private var direction = WheelDirection.down
    private var side: Float = -1
    private var strokeAt: Float = -20
    private var leanAt: Float = -20
    private var releaseAt: Float = -20
    private var period: Float = 0.40
    private var nextPeriod: Float = 0.40
    private(set) var rollAt: Float = -20
    private(set) var rollSign: Float = 1

    init(seed: UInt64) {
        // Wheel gestures must not consume the next spontaneous activity.
        random = ActivityRandom(seed:seed &* 0x9E3779B97F4A7C15)
    }

    func returning(_ now: Float) -> Bool {
        releaseAt < 0 && rollAt < strokeAt && now-strokeAt < period+1.03
    }

    func busy(_ now: Float) -> Bool {
        queued || now-rollAt < 0.85 || heading(at:now) != nil || now-lastInput < 0.18
    }

    // Stay on the same supporting pair until the reaching paw is back.
    func heading(at now: Float) -> Float? {
        if releaseAt < 0 && now-strokeAt < period+0.21 { return direction.heading }
        return queued && kind == .rake ? pending.heading : nil
    }

    mutating func receive(_ dy: Float, horizontal dx: Float = 0, now: Float) {
        let gap = now-lastInput
        let fresh = gap > Self.gestureGap && now-rollAt >= 0.64 && !queued
        let horizontal = fresh || gap>0.19 ? abs(dx)>abs(dy) : pending.horizontal
        let delta = horizontal ? dx : dy
        guard abs(delta)>0.01 else { return }
        lastInput = now
        pending = horizontal ? (delta>0 ? .right : .left) : (delta>0 ? .up : .down)
        if fresh {
            kind = random.next(0,1)<0.28 ? .roll : .rake
            nextPeriod = 0.40
            queued = true
        } else if kind == .rake {
            // Use timing, independent of native wheel units.
            nextPeriod = lerp(0.302,0.40,smooth(0.014,0.19,gap))
            if now-strokeAt > 0.26*period { queued = true }
        }
    }

    // Run toward a departing pointer. Only a still-current gesture should
    // resume on arrival, without drawing a fresh action for every sample.
    mutating func yieldToPursuit(at now: Float) {
        if releaseAt < 0 { releaseAt = now }
        if now-lastInput > Self.gestureGap { queued = false }
    }

    mutating func cancel(at now: Float, immediate: Bool = false) {
        queued = false
        lastInput = -20
        if releaseAt < 0 { releaseAt = now }
        if immediate { rollAt = -20; strokeAt = -20 }
    }

    // Reuse the walking solver to face the slope. Don't rotate an extended arm.
    mutating func advance(at now: Float, waiting: Bool, yaw: Float) -> Bool {
        guard queued && !waiting && now-strokeAt >= period else { return false }
        let change = pending != direction || kind == .roll
        if change && releaseAt < 0 && now-strokeAt < period+0.21 { return false }
        if kind == .roll {
            queued = false
            rollAt = now
            rollSign = pending.sign
            return true
        }
        guard abs(wrap(pending.heading-yaw)) < 0.22 else { return false }
        let starting = change || releaseAt >= 0 || now-strokeAt > period+0.08
        if starting { leanAt = now }
        queued = false
        period = nextPeriod
        strokeAt = now + (starting ? 0.095 : 0)
        releaseAt = -20
        side = -side
        direction = pending
        return false
    }

    func paws(at now: Float, available: Float) -> WheelPaw {
        let age = now-strokeAt
        guard age >= -0.10 && age < period+0.21 && available > 0 else { return WheelPaw() }
        let u = age/period
        let release = releaseAt < 0 ? 1 : 1-smooth(0,0.14,now-releaseAt)
        let focus = smooth(0,0.165,now-leanAt)*(1-smooth(period,period+0.21,age))*available*release
        let weight = window(u,0,0.18,0.835,1)*available*release
        let reach = direction == .right ? window(u,0.18,0.68,0.75,0.99) : window(u,0.075,0.37,0.44,0.85)
        let raise = window(u,0.018,0.212,0.238,0.418)
        let curl = window(u,0.70,0.83,0.89,1)
        return WheelPaw(direction:direction,focus:focus,weight:weight,side:side,reach:reach,lift:raise,
                        plant:window(u,0.32,0.43,0.69,0.81),curl:curl,
                        phase:u,elapsed:now-leanAt)
    }
}

struct WheelPaw {
    var direction = WheelDirection.down
    var focus: Float = 0
    var weight: Float = 0
    var side: Float = 1
    var reach: Float = 0
    var lift: Float = 0
    var plant: Float = 0
    var curl: Float = 0
    var phase: Float = 0
    var elapsed: Float = 0
    var sway: Float { side*weight }
    var slope: Float { direction.horizontal ? 0 : focus }
    var incline: Float { -direction.sign*slope*0.57 }
    func amount(_ limb: Int) -> Float { limb == (side > 0 ? 0 : 1) ? weight : 0 }
}
