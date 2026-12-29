import Foundation
import simd

struct ActivityRandom {
    var seed: UInt64
    mutating func next(_ a: Float, _ b: Float) -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return lerp(a,b,Float(seed >> 40) / 16777216)
    }

    // 保留候选顺序和随机数消耗。中性权重为 1，同一种子仍取原来的下标。
    mutating func pick<T>(_ choices: [T], weight: (T) -> Float) -> T {
        let weights = choices.map(weight)
        var draw = next(0,weights.reduce(0,+))
        for (choice,w) in zip(choices,weights) {
            if draw < w { return choice }
            draw -= w
        }
        return choices[choices.count-1]
    }
}

enum Pastime: CaseIterable {
    case aside, nap, wander, keyboard, wash, loaf, nuzzle, hunt, puff
}

struct Excursion {
    var goal: V2
    var heading: Float
    var pace: Float = 0
    var rest: Float = 0
    var look: Float = 0
    var backing = false
}

// The cat can borrow the locomotion system without turning a pretend mouse
// into motion events. Only a settled, unoccupied follower may start a trip.
struct Companion {
    private enum Stage { case notice, travel, sniff, turn, play, finish, stay, home }
    private var stage = Stage.notice
    private var age: Float = 0
    private var random: ActivityRandom
    private var nextGame: Float
    private var nextTrick: Float = 0
    private var nextPuff: Float = 0
    private var lastGame: Pastime?
    private var lastTrick: Pastime?
    private var energy: Float = 0.67
    private var lastKey: Float = -99
    private var previousKey: Float = -99
    private static let moveDelay: Float = 0.64
    private var blockedFor: Float = 0
    private var boardTime: Float = 0
    private var typing = false
    private var working = false
    private var workPoint: V2?
    private var startMouse = V2.zero
    private var destination = V2.zero
    private var trailEnd: V2?
    private(set) var invited = false
    private var walkBack = false
    private var fromSeat = false
    private var keptSeat = false
    private var side: Float = 1
    private var finalYaw: Float = 0
    private var playAge: Float = 0
    private var attendedUntil: Float = 0
    private var recalled = false
    private(set) var action: Pastime?
    private(set) var art = ActivityPose()
    private(set) var opacity: Float = 1
    private(set) var ignoreWheelUntil: Float = 0
    var busy: Bool { action != nil }
    var wantsKeys: Bool { action == .keyboard && stage == .play && art.keyboard.reveal > 0.84 }
    var resting: Bool { stage == .stay && busy }

    init(seed: UInt64) {
        random = ActivityRandom(seed:seed)
        nextGame = 0
        nextGame = random.next(48,94)
    }

    // 在原有的空闲出游时机二选一，打字、邀请和已经开始的动作优先。
    mutating func wantsTopVisit(now: Float, idle: Float) -> Bool {
        !busy && !invited && !typing && now-lastKey > 2.7 && idle > 3.4 && now >= nextGame &&
            random.next(0,1) < 0.5
    }

    private mutating func pick(_ choices: [Pastime], excluding last: Pastime?, affection: Float = 0.5) -> Pastime {
        let pool = choices.filter { $0 != last }
        return random.pick(pool) { game in
            game == .nuzzle ? 1 + (affection-0.5)*(affection > 0.5 ? 6 : 1.8) : 1
        }
    }

    mutating func key(at now: Float, caret: V2?, glyph: UInt8 = 0, shifted: Bool = false) {
        // Sliding window over the last three beats, without storing keys.
        if now - previousKey <= 1.24 { typing = true }
        previousKey = lastKey
        workPoint = caret
        lastKey = now
        if wantsKeys { art.keyboard.tap(glyph,shifted:shifted) }
    }

    mutating func endInput() {
        workPoint = nil
        previousKey = -99
        blockedFor = 0
        typing = false
        lastKey = -99
    }

    mutating func hideLetters() { art.keyboard.anonymize() }

    mutating func pointerRequest(at now: Float) {
        if resting && now - lastKey > 2.7 { recall() }
    }

    mutating func invite(_ yes: Bool) { invited = yes }

    mutating func recall() {
        if busy { recalled = true }
    }

    mutating func relocate(at now: Float) {
        let pending = invited
        self = Companion(seed:random.seed)
        invited = pending
        nextGame += now
    }

    private mutating func enter(_ next: Stage) {
        stage = next
        age = 0
    }

    // Keep the chosen spot stable across wraps and composition windows.
    // Prefer the open side above the current line, then the opposite corner.
    private func shelter(_ point: V2, from center: V2, low: V2, high: V2, unit: Float) -> V2 {
        // Leave a little room for the next few letters. When the cat is
        // already clear, don't make her cross the document to sit closer.
        let here = simd_clamp(center,low,high)
        let gap = abs(here - point) / unit
        if gap.x >= 4.7 || gap.y >= 3.4 { return here }
        var winner = here
        var score: Float = -.infinity
        for x: Float in [-1,1] {
            for y: Float in [1,-1] {
                let spot = simd_clamp(point + V2(5.7*x,4.12*y)*unit,low,high)
                let diff = abs(spot - point) / unit
                let safety = min(diff.x,4.7) + 2.1*min(diff.y,3.4)
                let rank = safety - 0.21*simd_distance(spot,center)/unit + 0.32*y
                if rank > score { winner = spot; score = rank }
            }
        }
        return winner
    }

    private mutating func begin(_ choice: Pastime, at now: Float, center: V2, mouse: V2,
                        low: V2, high: V2, unit: Float, forTyping: Bool, yaw: Float, seated: Bool) {
        let movingBoard = action == .keyboard && stage == .finish && choice == .keyboard
        if !movingBoard { boardTime = 0 }
        blockedFor = 0
        action = choice
        working = forTyping
        startMouse = mouse
        side = center.x > mouse.x ? 1 : -1
        destination = center
        trailEnd = nil
        if forTyping {
            let focus = workPoint ?? mouse
            destination = shelter(focus,from:center,low:low,high:high,unit:unit)
            if choice == .wander {
                let dir: Float = destination.x >= focus.x ? 1 : -1
                destination = simd_clamp(destination + V2(dir * random.next(3.2,6.5),0)*unit,low,high)
            }
        } else if choice == .wander {
            var dir: Float = random.next(0,1) < 0.5 ? 1 : -1
            if (dir > 0 ? high.x-center.x : center.x-low.x) < unit * 12 { dir = -dir }
            let up: Float = high.y-center.y < 4*unit ? -1 : center.y-low.y < 4*unit ? 1 : random.next(0,1) < 0.5 ? -1 : 1
            // Break up a quiet walk with a stop to sniff, then veer toward
            // the open side. A typing detour never takes this longer route.
            destination = simd_clamp(center + V2(dir*random.next(4.3,7.2),up*random.next(0.7,1.8))*unit,low,high)
            let end = simd_clamp(destination + V2(dir*random.next(3.4,7.2),-up*random.next(1.5,3.6))*unit,low,high)
            if simd_distance(end,destination) > unit*2 { trailEnd = end }
        } else if choice == .nuzzle {
            destination = simd_clamp(mouse + V2(side*0.74,0.62)*unit,low,high)
        }
        if choice != .nuzzle && choice != .wash && choice != .hunt && choice != .loaf {
            side = destination.x >= mouse.x ? 1 : -1
        }
        finalYaw = -side * (choice == .keyboard ? 0.05 : choice == .puff ? 1.13 : choice == .nuzzle ? 0.46 : 0.57)
        if choice == .puff { nextPuff = now + 780 }
        // A small retreat keeps the eyes on the toy, avoiding two 180° spins.
        let path = destination - center
        let floor = V2(path.x,-path.y/floorProjection)
        let opposite = simd_dot(floor,V2(sin(yaw),cos(yaw))) < -0.65*simd_length(floor)
        walkBack = forTyping && choice != .wander && opposite && simd_length(path)<7.7*unit
        fromSeat = seated && !forTyping && (choice == .wash || choice == .loaf || choice == .hunt)
        keptSeat = false
        playAge = 0
        recalled = false
        enter(fromSeat ? .play : .notice)
        if movingBoard { return }
        if forTyping {
            if choice == .keyboard { invited = false }
            if now >= nextTrick || choice == .keyboard {
                lastTrick = choice
                nextTrick = now + random.next(65,115)
            }
        } else {
            lastGame = choice
            nextGame = now + random.next(145,290)
        }
    }

    mutating func guide(_ dt: Float, now: Float, mouse: V2, center: V2, yaw: Float,
                        bounds: V4, options o: Options, idle: Float, safe: Bool,
                        sleeping: Bool, waking: Bool) -> Excursion? {
        let u = o.unit
        let pad = simd_min(V2(o.isLongHair ? 2.96 : 2.4, 2.83)*u,
                           V2(bounds.z-bounds.x,bounds.w-bounds.y)*0.45)
        let lo = V2(bounds.x,bounds.y) + pad
        let hi = V2(bounds.z,bounds.w) - pad
        energy = sat(energy + dt * (sleeping ? 0.004 : busy ? -0.018 : -0.0007))
        if now-lastKey > 2.7 || !o.habits.typing || !o.habits.independent {
            // Keep the time of the last beat for the longer rest timer.
            typing = false
            previousKey = -99
            workPoint = nil
        }
        let focus = workPoint ?? startMouse
        let offset = abs(center - (busy ? focus : workPoint ?? mouse))/u
        let obscures = typing && offset.y < 2.58 && offset.x < 4.0
        // Dim immediately, but let a brief line wrap pass. Only repeated
        // input near a settled cat warrants packing up and walking again.
        if stage == .play || stage == .stay {
            blockedFor = obscures && now-lastKey < 0.54 ? blockedFor + dt : 0
        }
        let targetOpacity: Float = obscures ? 0.18 : 1
        opacity += (targetOpacity-opacity)*damp(obscures ? 18 : 5,dt)

        if !o.habits.independent || !o.habits.typing { invited = false }
        // After typing, the pointer may never move again. A resting companion
        // gets the same chance to explore as a cat sleeping beside the mouse.
        let longRest = resting && !recalled && age > 48 && now-lastKey > 48 && !waking
        if ((!busy && safe) || longRest) && o.habits.independent {
            var chosen: Pastime?
            if typing && (invited || now >= attendedUntil) {
                if invited { chosen = .keyboard }
                else if now >= nextTrick {
                    let modes: [Pastime] = [.keyboard,.keyboard,.aside,.nap,.wander]
                    chosen = pick(modes,excluding:lastTrick)
                } else { chosen = .aside }
            } else if !typing && idle > 3.4 && now >= nextGame {
                var choices: [Pastime] = [.wash,.loaf,.nuzzle,.wander,.hunt]
                choices += energy > 0.5 ? [.wander,.hunt] : [.wash,.loaf]
                if now > nextPuff { choices.append(.puff) }
                chosen = sleeping && lastGame != nil && lastGame != .wander
                    ? .wander : pick(choices,excluding:lastGame,affection:o.resolvedPersonality.affection)
            }
            if let chosen {
                begin(chosen,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u,forTyping:typing,yaw:yaw,seated:idle > 2.6 && !sleeping)
            }
        }
        guard let kind = action else { return nil }
        if !o.habits.independent || (working && !o.habits.typing) { recalled = true }
        if recalled && stage != .home && stage != .finish {
            enter(stage == .play ? .finish : .home)
        }
        if !waking { age += dt }
        var guide = Excursion(goal:center,heading:yaw)
        var amount: Float = 0
        func walk(to end: V2, rate: Float, backwards: Bool = false) -> Excursion {
            let d = end-center
            let length = simd_length(d)/u
            let travel = atan2(d.x,-d.y/floorProjection)
            let face = length < 0.08 ? yaw : backwards ? wrap(travel + .pi) : travel
            let aligned = 1 - smooth(0.39,1.38,abs(wrap(face-yaw)))
            let speed = min(rate,length*5.6) * smooth(0.025,0.33,age) * aligned
            return Excursion(goal:end,heading:face,pace:speed,backing:backwards)
        }
        switch stage {
        case .notice:
            guide.look = (destination.x >= center.x ? 1 : -1) * 0.38 * smooth(0,0.2,age)
            if !waking && age > 0.32 { enter(.travel) }
        case .travel:
            destination = simd_clamp(destination,lo,hi)
            let rate: Float = walkBack ? 2.43 : kind == .wander ? 2.54 : 3.95
            guide = walk(to:destination,rate:rate,backwards:walkBack)
            if simd_distance(destination,center) < u*0.082 || age > 9 {
                enter(trailEnd == nil ? .turn : .sniff)
            }
        case .sniff:
            if let end = trailEnd {
                let d = end-center
                let turn = wrap(atan2(d.x,-d.y/floorProjection)-yaw)
                guide.look = min(0.5,max(-0.5,turn))*smooth(1.12,1.56,age)
                if age > 1.65 {
                    destination = end
                    trailEnd = nil
                    enter(.travel)
                }
            } else { enter(.turn) }
        case .turn:
            guide.heading = finalYaw
            if abs(wrap(yaw-finalYaw)) < 0.065 && age > 0.24 { enter(.play) }
        case .play:
            // Get weight onto the haunches before lifting either forepaw.
            let settle: Float = fromSeat || kind == .nuzzle || kind == .puff ? 0 : 0.45
            playAge = max(0,age-settle)
            guide.heading = finalYaw
            guide.rest = (fromSeat ? 2.92 : 1.82) + age
            amount = smooth(0,0.24,playAge)
            let duration: Float
            switch kind {
            case .puff: duration = 4.55
            case .wash: duration = 4.46
            case .loaf: duration = 9.0
            case .hunt: duration = 3.25
            case .nuzzle: duration = 2.29
            case .wander: duration = 2.05
            case .keyboard:
                // Two remembered beats if the user pauses while the cat
                // walks over. These imitate rhythm with no input characters.
                if now-lastKey > 1.0 && ((playAge >= 0.83 && playAge-dt < 0.83) ||
                                        (playAge >= 1.21 && playAge-dt < 1.21)) { art.keyboard.tap() }
                if playAge > 0 { boardTime += dt }
                duration = now-lastKey > 2.2 ? 3.0 : 48
                if blockedFor > Self.moveDelay && playAge > 0.75 && boardTime < 46 {
                    enter(.finish)
                }
            case .nap: duration = 0.45
            case .aside: duration = 2.1
            }
            if kind == .nuzzle || kind == .puff { guide.rest = 0 }
            if kind == .loaf { guide.rest = min(3,guide.rest) }
            if kind == .keyboard { guide.rest = min(3,guide.rest) }
            if playAge >= duration || (kind == .keyboard && boardTime >= 48) {
                blockedFor = 0
                enter(.finish)
            }
        case .finish:
            amount = 1 - smooth(0,0.40,age)
            if playAge > 0 && kind != .nuzzle && kind != .puff { guide.rest = 2.9 }
            if age >= 0.42 {
                if working && !recalled {
                    if kind == .keyboard && blockedFor > Self.moveDelay && typing && now-lastKey < 0.8 {
                        // Re-evaluate the most recent caret after closing the
                        // keyboard. Keep this session's plan and time budget.
                        begin(.keyboard,at:now,center:center,mouse:mouse,low:lo,high:hi,
                              unit:u,forTyping:true,yaw:yaw,seated:false)
                    } else {
                        startMouse = mouse
                        blockedFor = 0
                        enter(.stay)
                    }
                } else {
                    keptSeat = !recalled && !working && (kind == .wash || kind == .hunt || kind == .loaf)
                    enter(.home)
                }
            }
        case .stay:
            guide.rest = kind == .nap ? o.sleepDelay-1.69+age : 2.9+age
            let asked = simd_distance(mouse,startMouse) > max(15,u*0.93) && now-lastKey > 0.98
            if asked || recalled {
                enter(.home)
            } else if typing && (invited || now >= nextTrick || blockedFor > Self.moveDelay && age > 2) {
                let choice: Pastime = invited ? .keyboard : now >= nextTrick
                    ? pick([.keyboard,.keyboard,.aside,.wander,.nap],excluding:lastTrick) : .aside
                begin(choice,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u,forTyping:true,yaw:yaw,seated:false)
            }
        case .home:
            let home: Float = (bounds.z - mouse.x) / u < 2.76 ? 0.67 : -0.67
            let offset = V2(-sin(home)*1.66,1.17+0.68*cos(home))
            let end = simd_clamp(mouse + offset*u,V2(lo.x,bounds.y + min(2.24*u,(bounds.w-bounds.y)*0.45)),hi)
            let d = simd_distance(center,end)/u
            let retreat = kind == .nuzzle && d < 2.4 && simd_distance(mouse,startMouse) < 0.45*u
            guide = walk(to:end,rate:retreat ? 1.92 : min(15,3.2+d*0.69),backwards:retreat)
            if d < 0.10 {
                guide.heading = home
                guide.pace = 0
                if keptSeat { guide.rest = 2.92 }
            } else { keptSeat = false }
            if !waking && ((d < 0.10 && abs(wrap(yaw-home)) < 0.09) || age > 4.2) {
                action = nil
                working = false
                recalled = false
                attendedUntil = now + 3
                ignoreWheelUntil = now + 0.4
                nextGame = max(nextGame, now+45)
            }
        }
        art.play(kind,age:playAge,dt:dt,weight:amount,side:side)
        art.sniff = stage == .sniff ? window(age,0.12,0.52,0.96,1.38)
            * (0.91 + 0.09 * cos(18 * age)) : 0
        return guide
    }
}
