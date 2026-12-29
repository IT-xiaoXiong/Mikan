import Foundation
import simd

// Give the hand a stationary target before the first stroke has qualified.
// Work in cat units. A steady pointer cannot renew the invitation and a
// passing cat cannot start it. A slow head-on push still uses the back steps.
struct PettingPause {
    private var anchor: V2?
    private var velocity = V2.zero
    private var approachUntil: Float = -1
    private var holdUntil: Float = -1
    private var lastContact: Float = -1
    private(set) var waiting = false

    mutating func update(cursor: V2, step: V2, time: Float, dt: Float,
                         forehead: Float, allowed: Bool, intentional: Bool) {
        let gap = simd_length(cursor)
        guard allowed, gap < 3.25 else { self = PettingPause(); return }
        // A one-point movement at 120 Hz can look like a sprint on a small
        // cat. Measure the approach across frames, including the empty ones.
        velocity += (step/dt-velocity)*damp(21,dt)
        let from = cursor-step
        let speed = simd_length(velocity)
        let inward = simd_dot(-velocity,from) > 0.68 * speed * simd_length(from)
        let moving = simd_length(step) > 0.002
        guard intentional || waiting else { return }
        if inward && speed > (time < approachUntil ? 1.12 : 1.82) && moving {
            approachUntil = time + 0.105
        }
        let head = abs(cursor.x-forehead) < 0.96 && (-0.16...1.38).contains(cursor.y)
        let body = abs(cursor.x) < 1.08 && (-0.86...0.76).contains(cursor.y)
        if head || body {
            if moving { lastContact = time }
            let stopped = (0.076...0.16).contains(time-lastContact)
            let stroking = moving && (!inward || time < approachUntil)
            if (stopped || stroking) && (anchor.map { simd_distance($0,cursor) > 0.10 } ?? true) {
                anchor = cursor
                holdUntil = time + 1.12
            }
        } else if gap > 1.72 {
            anchor = nil
            lastContact = -1
            holdUntil = -1
        }
        waiting = time < holdUntil || time < approachUntil
    }
}

// A small gesture vocabulary. Distances are in cat units, times in seconds.
// Observe against a stationary patch of desktop, otherwise a cat trying to
// follow the pointer moves the target for every subsequent stroke.
struct Curiosity {
    private var focus: V2?
    private var headX: Float = 0
    private var focusAt: Float = -100
    private var sawStroke: Float = -100
    private var direction: Float = 0
    private var length: Float = 0
    private var turns = 0
    private var overhead: Float = 0
    private var brushAt: Float = -100
    private var surpriseAt: Float = -100
    private var lastMove: Float = -100
    private var nextGame: Float = 0
    private var lastFright: Float = -100
    private var teaseAt: Float = -100
    private var teaseOrigin = V2.zero
    private(set) var watching = false
    private(set) var pause = PettingPause()
    private(set) var flinch: Float = 0
    private(set) var attention: Float = 0

    mutating func observe(mouse: V2, previous: V2, center: V2, unit: Float, time: Float,
                          dt: Float, enabled: Bool, asleep: Bool, forehead: Float = 0,
                          canPause: Bool = false, intentional: Bool = true) -> Pastime? {
        let step = (mouse-previous)/unit
        let distance = simd_length(step)
        let speed = distance/dt
        let cursor = (mouse-center)/unit
        let near = simd_length(cursor)
        pause.update(cursor:cursor,step:step,time:time,dt:dt,forehead:forehead,
                     allowed:enabled && !asleep && canPause,intentional:intentional)
        watching = false
        if !enabled || time < nextGame {
            focus = nil
            overhead = 0
            direction = 0; length = 0; turns = 0
            brushAt = -100; surpriseAt = -100; teaseAt = -100
            attention *= exp(-10*dt)
            flinch *= exp(-9*dt)
            return nil
        }
        if distance > 0.01 { lastMove = time }
        if !asleep && near < 1.92 && focus == nil {
            focus = center
            headX = forehead
            focusAt = time
        }
        let local = (mouse-(focus ?? center))/unit
        if time-focusAt > 3.5 || simd_length(local)>3.0 || asleep {
            focus = nil; direction = 0; turns = 0; length = 0
        }
        // The muzzle moves sideways by up to 0.85 units as the cat turns.
        // Pin the stroke to the forehead where the gesture began.
        let aligned = abs(local.x-headX)<0.90 || abs(local.x)<0.78
        let head = focus != nil && aligned && local.y > -0.18 && local.y < 1.47
        if head && (speed < 7.6 || distance < 0.07) && abs(step.x)>abs(step.y)*0.8 && abs(step.x)>0.001 {
            let side: Float = step.x > 0 ? 1 : -1
            if time-sawStroke > 0.43 { turns = 0; length = 0; direction = side }
            if side != direction {
                if length > 0.29 { turns += 1 }
                direction = side; length = 0
            }
            length += abs(step.x)
            sawStroke = time
            if turns >= 2 && length > 0.18 {
                nextGame = time+7
                return .caress
            }
        }
        // A single approach leaves the original slow backing gait untouched.
        if head && time-sawStroke < 0.28 && (turns > 0 || (length > 0.12 && speed > 1.32)) { watching = true }
        if !asleep && aligned && local.y > 1.28 && local.y < 2.86 &&
            (focus != nil || near<2.9) && speed < 0.52 &&
            (overhead > 0 || time-lastMove < 0.22) {
            overhead += dt
            watching = true
            if overhead > 0.69 { nextGame = time+12; return .beg }
        } else { overhead = 0 }
        // Two close fly-bys and a pause. Continuous shaking still belongs
        // to the dizzy/fall recognizer, and a long one-way jump is ignored.
        if !asleep && min(simd_length(local),simd_length(local-V2(headX,0))) < 1.18 && speed > 11.3 && distance < 3.4 && time-brushAt > 0.27 {
            if time-brushAt < 1.45 { surpriseAt = time }
            brushAt = time
        }
        if time-brushAt < 0.55 && near < 3.05 { watching = true }
        flinch = window(time-brushAt,0,0.072,0.13,0.56)
        if time-surpriseAt < 0.95 && time-lastMove > 0.25 {
            if time-lastFright > 35 {
                lastFright = time; nextGame = time+8
                return .puff
            }
            // A repeated, deliberate tease earns one softer warning during
            // the yowl cooldown. A hover or click never enters this branch.
            nextGame=lastFright+35
            return .hiss
        }
        // Tease with a small horizontal sweep low in front of the paws,
        // then pull away once. Do not chase a cursor crossing a whole screen.
        if !asleep && abs(local.x)<1.6 && local.y < -0.38 && local.y > -1.68 &&
            abs(step.x)>abs(step.y)*1.7 && speed > 1.2 && speed < 7.8 {
            if time-teaseAt > 0.47 { teaseOrigin = mouse }
            teaseAt = time
        }
        if time-teaseAt < 0.36 && near < 3.1 { watching = true }
        if time-teaseAt < 0.36 && speed > 10 && distance < 1.5 &&
            simd_distance(teaseOrigin,mouse)>unit*2.65 && near < 6 && near > 2.35 {
            nextGame = time+18
            teaseAt = -100
            return .chase
        }
        let interest: Float = watching || time-teaseAt < 0.37 ? 1 : (pause.waiting ? 0.65 : 0)
        attention += (interest-attention)*damp(10,dt)
        return nil
    }
}
