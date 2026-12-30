import Foundation
import simd

// An outing may end in a short sit. Only a deliberate nap gets the kneading,
// lying down and wake-up sequence. Use a separate stream from the toy bag.
struct RoamSleep {
    private var random: ActivityRandom
    private var awakeSince: Float = 0
    private var availableAt: Float = .infinity
    private(set) var started: Float?
    private(set) var duration: Float = 0
    private var period: Float = 0
    static let settling: Float = 4.8

    init(seed: UInt64) { random = ActivityRandom(seed:seed ^ 0x3afe15cd) }

    mutating func reset(at now: Float, first: Bool = false) {
        started = nil
        awakeSince = now
        availableAt = now + (first ? random.next(35,70) : random.next(75,135))
    }

    mutating func plan(at now: Float, delay: Float) {
        // Count unprompted exploration towards longer idle preferences, so
        // even the five-minute setting never requires sitting still for 5 min.
        guard started == nil, now >= availableAt, now + Self.settling >= awakeSince + delay else { return }
        started = now
        let draw = random.next(0,1)
        if draw < 0.70 { duration = random.next(20,45) }
        else if draw < 0.95 { duration = random.next(60,180) }
        else { duration = random.next(180,300) }
        period = random.next(38,57)
    }

    func age(at now: Float) -> Float? { started.map { now - $0 - Self.settling } }

    func side(at now: Float, longHair: Bool) -> Float {
        guard let age = age(at:now) else { return 0 }
        let turn = window(max(0,age).truncatingRemainder(dividingBy:period),
                          12,13.8,period-8,period-6)
        return longHair ? smooth(0.16,1.32,age)*(1-turn) : turn
    }
}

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
            return random.next(0,1) < 0.24 ? min(36,sleep+random.next(8,18)) : random.next(3.9,10)
        case .quiet: return random.next(84,163)
        case .follow: return random.next(145,204)
        }
    }

    mutating func found(_ mode: Company, at time: Float) {
        if mode == .roam { findAt = time + random.next(25,46) }
        if mode == .quiet { findAt = time + random.next(511,618) }
        visitAt = max(visitAt,time + 12)
    }

    mutating func resume(after pause: Float) {
        visitAt += pause
        findAt += pause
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
    mutating func spot(from here: V2, mouse: V2, low: V2, high: V2, unit: Float,
                       rolling: Bool = false) -> V2 {
        // The farthest of ten samples tends to be on the rim. Reserve
        // some open ground for short chases when there is room to run.
        let interior = rolling && high.x-low.x > 18*unit && random.next(0,1) < 0.68
        let inset = interior ? (high-low)*V2(0.24,0.15) : .zero
        let span = high-low-inset*2
        var target = here, best: Float = -1
        for _ in 0..<10 {
            let candidate = low + inset + span * V2(random.next(0,1),random.next(0,1))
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

// Quiet cats choose a bed once, not on every pointer sample. Use a separate
// generator so changing beds cannot reroll meals, games or the next visit.
struct QuietRest {
    private var random: ActivityRandom
    private var bed: V2?
    private var chosenAt: Float = 0
    private var crowded: Float = 0
    private var change = false

    init(seed: UInt64) { random = ActivityRandom(seed:seed ^ 0x4d696b616e) }

    mutating func reset() {
        bed = nil
        crowded = 0
        change = false
    }

    mutating func afterOuting(at time: Float) {
        if time-chosenAt >= 54 { change = true }
    }

    mutating func spot(_ dt: Float, at time: Float, center: V2, mouse: V2,
                       low: V2, high: V2, unit u: Float) -> V2 {
        if let bed {
            let settled = simd_distance(bed,center) < 0.18*u
            let occupied = simd_distance(center,mouse) < 2.35*u
            crowded = settled && occupied ? crowded+dt : 0
            let valid = simd_clamp(bed,low,high) == bed && bed.y-low.y < 1.25*u
            if valid && !change && (crowded < 1.75 || time-chosenAt < 9) { return bed }
        }
        let width = high.x-low.x
        let y = low.y + min((high.y-low.y)*0.23,random.next(0.31,1.13)*u)
        let previous = bed
        var best = low, bestScore: Float = -1
        for _ in 0..<8 {
            // Most beds are in the outer quarters. The middle of the
            // bottom edge is also available when it is clear.
            let roll = random.next(0,1)
            let x = roll < 0.41 ? random.next(0.03,0.25) :
                    roll < 0.82 ? random.next(0.75,0.97) : random.next(0.28,0.72)
            let candidate = V2(low.x+width*x,y)
            let clear = sat(simd_distance(candidate,mouse)/(5*u))
            let fresh = previous.map { sat(abs($0.x-candidate.x)/max(1,width*0.32)) } ?? 1
            let score = 2*clear + fresh
            if score > bestScore { bestScore=score; best=candidate }
            if score == 3 { break }
        }
        chosenAt = time
        crowded = 0
        change = false
        bed = best
        return best
    }
}
