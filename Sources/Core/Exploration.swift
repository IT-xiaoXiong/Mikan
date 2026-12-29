import Foundation
import simd

// A plan is sampled once per decision. Neither the display refresh rate nor
// the number of pointer events should change how often an outing happens.
struct Exploration {
    private var random: ActivityRandom
    private var remaining: [Pastime] = []
    private var previous: Pastime?
    private(set) var visitAt: Float = .infinity
    private(set) var findAt: Float = .infinity
    private(set) var trips = 0
    private var lastSprint: Bool?
    private var repeats = 0

    init(seed: UInt64) {
        random = ActivityRandom(seed:seed ^ 0xa84d663c273b15e7)
    }

    mutating func setMode(_ mode: Company, at time: Float) -> Float {
        trips = 0
        visitAt = time + visitDelay(mode)
        switch mode {
        case .follow:
            findAt = .infinity // share the less frequent idle-play slot
            return time + random.next(48,94)
        case .roam:
            findAt = time + random.next(15,27)
            return time + random.next(5.5,10)
        case .quiet:
            findAt = time + random.next(216,306)
            return time + random.next(59,104)
        }
    }

    private mutating func visitDelay(_ mode: Company) -> Float {
        switch mode {
        case .roam: return random.next(37,74)
        case .quiet: return random.next(190,340)
        case .follow: return .infinity
        }
    }

    mutating func visiting(_ mode: Company, at time: Float, manual: Bool) -> Float {
        let end = time + (manual ? 16 : mode == .quiet ? random.next(5,8) : random.next(8,15))
        visitAt = end + visitDelay(mode)
        findAt = max(findAt,end + 4)
        return end
    }

    mutating func rest(_ mode: Company, sleep: Float, afterTrip: Bool) -> Float {
        if afterTrip { trips += 1 }
        switch mode {
        case .roam:
            // A few long breaks give the cat a chance to fall asleep.
            return random.next(0,1) < 0.24 ? min(31,sleep+random.next(4,13)) : random.next(3.9,10)
        case .quiet: return random.next(84,163)
        case .follow: return random.next(145,204)
        }
    }

    mutating func found(_ mode: Company, at time: Float) {
        if mode == .roam { findAt = time + random.next(25,46) }
        if mode == .quiet { findAt = time + random.next(511,618) }
        visitAt = max(visitAt,time + 12)
    }

    // Draw without replacement so water, meals and quieter activities also
    // get a turn. Never present the same object across a bag boundary.
    mutating func find() -> Pastime {
        if remaining.isEmpty { remaining = Pastime.finds }
        var index = Int(random.next(0,Float(remaining.count)))
        if remaining[index] == previous && remaining.count > 1 { index = (index+1)%remaining.count }
        let item = remaining.remove(at:index)
        previous = item
        return item
    }

    // Compare in normalized display space so an ultrawide screen still
    // gets vertical routes. Do not bias every destination toward the rim.
    mutating func spot(from here: V2, mouse: V2, low: V2, high: V2, unit: Float) -> V2 {
        let span = high-low
        var target = here, best: Float = -1
        for _ in 0..<10 {
            let candidate = low + span * V2(random.next(0,1),random.next(0,1))
            let d = (candidate-here)/V2(max(1,span.x),max(1,span.y))
            let score = min(simd_length(d),0.55) + min(simd_distance(mouse,candidate)/unit,6)*0.1
            if score > best { target = candidate; best = score }
            if score >= 1.14 { break }
        }
        return target
    }

    struct Route {
        let sniff, goal: V2
        let pace: Float
    }

    mutating func route(from here: V2, mouse: V2, low: V2, high: V2, unit: Float) -> Route {
        let end = spot(from:here,mouse:mouse,low:low,high:high,unit:unit)
        let distance = simd_distance(end,here)
        let dir = (end-here)/max(distance,1)
        let bend = V2(-dir.y,dir.x)*random.next(-2.8,2.8)
        let ahead = min(distance*0.38,unit*random.next(4.8,8))
        let pause = simd_clamp(here + dir*ahead + bend*unit,low,high)
        var sprint = random.next(0,1) < 0.60
        if repeats >= 2, let lastSprint { sprint = !lastSprint }
        repeats = sprint == lastSprint ? repeats+1 : 1
        lastSprint = sprint
        let pace = sprint ? random.next(14.5,23.4) : random.next(3.4,5.1)
        return Route(sniff:pause,goal:end,pace:pace)
    }
}
