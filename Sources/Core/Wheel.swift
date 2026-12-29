import Foundation

// A wheel detent and a trackpad gesture share a clock. Never buffer a stream
// of input events: one pending beat is enough to hand off to the other paw.
struct WheelPlay {
    private enum Kind { case roll, rake }
    private var random: ActivityRandom
    private var kind = Kind.rake
    private var lastInput: Float = -20
    private var queued = false
    private var nextSign: Float = 1
    private var sign: Float = 1
    private var side: Float = -1
    private var strokeAt: Float = -20
    private var leanAt: Float = -20
    private var releaseAt: Float = -20
    private var period: Float = 0.40
    private var nextPeriod: Float = 0.40
    private(set) var rollAt: Float = -20
    private(set) var rollSign: Float = 1

    init(seed: UInt64) {
        // A wheel gesture must not consume the next spontaneous activity.
        random = ActivityRandom(seed:seed &* 0x9E3779B97F4A7C15)
    }

    func busy(_ now: Float) -> Bool {
        queued || now-rollAt < 0.85 || now-strokeAt < period || now-lastInput < 0.18
    }

    mutating func receive(_ delta: Float, now: Float) {
        let gap = now-lastInput
        let fresh = gap > 0.44 && now-rollAt >= 0.64
        lastInput = now
        nextSign = delta > 0 ? 1 : -1
        if fresh {
            kind = random.next(0,1)<0.28 ? .roll : .rake
            nextPeriod = 0.40
            queued = true
        } else if kind == .rake {
            // Use the spacing between samples, independent of native delta units.
            nextPeriod = lerp(0.302,0.40,smooth(0.014,0.19,gap))
            if now-strokeAt > 0.26*period { queued = true }
        }
    }

    mutating func cancel(at now: Float, immediate: Bool = false) {
        queued = false
        lastInput = -20
        if releaseAt < strokeAt { releaseAt = now }
        if immediate { rollAt = -20; strokeAt = -20 }
    }

    // One complete somersault per gesture. Do not restart it on every tick.
    // A direction change is picked up between strokes, never halfway through a plant.
    mutating func advance(at now: Float, waiting: Bool) -> Bool {
        guard queued && !waiting && now-strokeAt >= period else { return false }
        queued = false
        if kind == .roll {
            rollAt = now
            rollSign = nextSign
            return true
        }
        if now-strokeAt > period + 0.08 { leanAt = now }
        period = nextPeriod
        strokeAt = now
        releaseAt = -20
        side = -side
        sign = nextSign
        return false
    }

    func paws(at now: Float, available: Float) -> WheelPaw {
        let age = now-strokeAt
        guard age >= 0 && age < period+0.16 && available > 0 else { return WheelPaw() }
        let u = age/period
        let release = releaseAt < strokeAt ? 1 : 1-smooth(0,0.105,now-releaseAt)
        // Keep looking down between beats, then follow the last wrist back up.
        let focus = smooth(0,0.135,now-leanAt)*(1-smooth(period,period+0.16,age))*available*release
        let weight = window(u,0,0.18,0.835,1)*available*release
        let pulling = sign < 0
        let reach = pulling ? window(u,0.075,0.37,0.44,0.85) : window(u,0.18,0.68,0.75,0.99)
        let raise = window(u,0.018,0.212,0.238,0.418)
        let curl = window(u,0.70,0.83,0.89,1)
        return WheelPaw(focus:focus,weight:weight,side:side,reach:reach,lift:raise,
                        plant:window(u,0.32,0.43,0.69,0.81),curl:curl)
    }
}

struct WheelPaw {
    var focus: Float = 0
    var weight: Float = 0
    var side: Float = 1
    var reach: Float = 0
    var lift: Float = 0
    var plant: Float = 0
    var curl: Float = 0
    var sway: Float { side*weight }
    func amount(_ limb: Int) -> Float { limb == (side > 0 ? 0 : 1) ? weight : 0 }
}
