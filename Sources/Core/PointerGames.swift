import Foundation
import simd

// Deliberate movement only. Timers use real hand travel, never the motion
// of the sleeping body or a single large pointer sample after a pause.
struct TailTouches {
    private var stroke: Float = 0
    private var lastMotion: Float = -10
    private var away: Float = 0
    private var armed = true
    private var firstAt: Float = -10
    private var turnedAt: Float = -10
    private var pinnedAt: Float = -10
    private var chase = false
    private var released = false
    private var next: Float = 0
    private(set) var count = 0

    func holding(_ now: Float) -> Bool {
        stroke > 0 || now-firstAt < 0.81 || now-turnedAt < 4.34 && !chase || now-pinnedAt < 1.54
    }

    mutating func observe(_ b: Brush, tip: V2?, now: Float, short: Bool, playful: Bool) -> Bool {
        if chase && !released && now-pinnedAt >= 1.15 {
            released = true
            return true
        }
        if count > 0 && now-max(firstAt,turnedAt) > 3.2 {
            if count == 2 { next = max(next,turnedAt+4.34) }
            count = 0
        }
        if now-lastMotion > 0.15 { stroke = 0 }
        guard let tip, b.allowed else { stroke = 0; return false }
        let length = simd_length(b.step)
        let gap = simd_distance(tip,b.local)
        let radius: Float = short ? 0.38 : 0.31
        if !armed {
            away += length
            if gap > radius+0.17 && away > 0.36 { armed = true }
            return false
        }
        if gap > radius || now < next { stroke = 0; return false }
        guard (0.65...8.7).contains(b.speed) else { return false }
        stroke += length
        lastMotion = now
        guard stroke >= 0.14 else { return false }
        stroke = 0
        away = 0
        armed = false
        count += 1
        next = now+0.49
        switch count {
        case 1:
            firstAt = now
            chase = false
            released = false
        case 2: turnedAt = now; next = now+1.16
        default:
            count = 0
            pinnedAt = now
            next = now+8
            chase = !short && playful
            released = false
        }
        return false
    }

    func apply(_ now: Float, short: Bool, pose p: inout Pose) {
        let s = p.tailSide
        let first = window(now-firstAt,0,0.16,0.34,0.78)
        let returning = now-pinnedAt
        let cross = window(now-turnedAt,0,1.13,3.21,4.34)*(chase ? 1-smooth(0,1.14,returning) : 1)
        let pin = chase ? 0 : window(returning,0,0.45,0.94,1.52)
        let glance = max(first,window(now-turnedAt,0.05,0.32,0.71,1.28),pin)
        guard max(glance,cross) > 0 else { return }
        p.expression.guardTail = V3(first,cross,short ? 0 : pin)
        p.expression.ear += (s > 0 ? V2(0.43,0.10) : V2(0.10,0.43))*glance
        p.expression.head += s*glance*(short ? 0.94 : 0.73)*(1-1.63*cross)
        p.expression.eye.x += s*glance*(0.6-cross)
        p.expression.nod += 0.12*pin
        if short { p.activity.sniff = max(p.activity.sniff,pin) }
    }
}

struct MirrorGame {
    enum Move { case sway, nod, orbit }
    private var travel = V2.zero
    private var turns = V2.zero
    private var arc: Float = 0
    private var beginning: Float = -10
    private var last: Float = -10
    private var start: Float = -10
    private var sampled: Float = -10
    private var offer = V2.zero
    private var side: Float = 1
    private var next: Float = 0
    private(set) var move: Move?
    var circling: Bool { abs(arc) > 1.24 }

    private mutating func clear() {
        travel = .zero
        turns = .zero
        arc = 0
        beginning = -10
    }
    func holding(_ now: Float) -> Bool {
        // A slow, straight approach must keep the usual backing gait.
        // Reserve a pose only when the hand is actually curving or turning.
        let intent = abs(arc) > 0.09 || max(turns.x,turns.y) > 0
        return move != nil || (intent && now-last < 0.32 && now-beginning < 2.9)
    }
    mutating func observe(_ b: Brush, now: Float) {
        defer {
            // One reversal invites another without committing to a trick.
            // Ease the ear and eyes back out if the hand leaves instead.
            let interest = max(smooth(0.65,1.82,abs(arc)),min(1,max(turns.x,turns.y)))
            let lift = interest*(1-smooth(0.07,0.27,now-last))
            let target = V2(min(0.32,max(-0.32,travel.x)),1)*lift
            offer += (target-offer)*damp(16,max(0,now-sampled))
            sampled = now
        }
        if now-start >= 1.83 { move = nil }
        guard now >= next else { return }
        let d = b.local, r = simd_length(d)
        // Keep the forehead, low pounce lane and overhead hover available.
        let ring = (1.54...3.14).contains(r)
        guard b.allowed && ring else { clear(); return }
        if now-last > 0.28 || now-beginning > 2.89 { clear() }
        guard (0.64...9.7).contains(b.speed) else { return }
        if beginning < 0 { beginning = now }
        last = now
        let prev = d-b.step
        let angle = atan2(prev.x*d.y-prev.y*d.x,simd_dot(prev,d))
        if angle*arc < 0 && abs(angle)>0.014 { arc = 0 }
        arc += angle
        for i in 0...1 {
            if abs(b.step[i]) < 0.65*abs(b.step[1-i]) { continue }
            if b.step[i]*travel[i] < 0 {
                if abs(travel[i]) >= 0.61 && abs(travel[1-i]) < 0.46 { turns[i] += 1 }
                else if abs(travel[i]) > 0.11 { turns[i] = 0 }
                travel[i] = 0
            }
            travel[i] += b.step[i]
        }
        guard now-beginning > 0.43 else { return }
        if abs(arc) > 5.32 {
            move = .orbit
            side = arc > 0 ? 1 : -1
        } else if turns.x >= 2 && abs(travel.x) > 0.32 && d.y > 1.32 {
            move = .sway
            side = travel.x > 0 ? 1 : -1
        } else if turns.y >= 2 && abs(travel.y) > 0.32 && abs(d.x) > 1.44 {
            move = .nod
            side = d.x > 0 ? 1 : -1
        }
        if move != nil { start = now; next = now+7; clear() }
    }
    func apply(_ now: Float, pose p: inout Pose) {
        p.expression.eye.x += offer.x
        p.expression.ear.y += 0.25*offer.y
        p.expression.nod -= 0.084*offer.y
        guard let move else { return }
        let t = now-start
        let w = window(t,0,0.22,1.41,1.81)
        let angle = t*7.62
        let swing = w*sin(angle)
        p.expression.ear.x += 0.26*window(t,0,0.11,0.18,0.35)
        switch move {
        case .sway:
            p.expression.eye.x += side*swing*0.59
            p.expression.head += side*w*0.42*sin(angle-0.48)
            p.expression.paw = side*w
            p.expression.reach = w*(0.30+0.23*sin(angle-0.9))
        case .nod:
            p.expression.nod += 0.28*swing
            p.expression.paw = side*w
            p.expression.press = 0.72*w*(0.5+0.5*sin(angle-0.49))
        case .orbit:
            let a = 4.49*t
            p.expression.head += 0.46*side*w*cos(a)
            p.expression.nod -= 0.23*w*sin(a)
            p.expression.paw = side*w
            p.expression.reach = w*(0.28+0.25*cos(a))
            p.expression.press = w*(0.46-0.42*sin(a))
        }
    }
}

struct PointerGames {
    private var settledUntil: Float = -10
    private var nextPause: Float = -10
    private(set) var tail = TailTouches()
    private(set) var mirror = MirrorGame()
    private(set) var watching = false
    private(set) var responding = false

    mutating func observe(_ b: Brush, now: Float, enabled: Bool, pose: Pose, options o: Options,
                          tip: (Pose,Options) -> V2) -> Bool {
        guard enabled, pose.walk < 0.24, pose.sleep < 0.05, pose.sit > 0.55 || pose.activity.loaf > 0.88 else {
            self = PointerGames()
            return false
        }
        let near = simd_length(b.local) < (tail.count > 0 || tail.holding(now) ? 3.68 : 3.22)
        // Give the hand a moment to reach the outer ring or tip. The
        // approach itself never qualifies as a stroke, even after a warp.
        if near && now > nextPause && b.speed > 1.2 {
            settledUntil = now+0.22
            nextPause = now+1.34
        }
        let low = b.local.y < -0.32 || abs(b.local.x-pose.foreheadX) > 1.02
        let canTouch = near && low && b.allowed && b.speed > 0.01 && mirror.move == nil && !mirror.circling
        let short = o.resolvedAppearance.shortTail
        let lively = o.nature == .playful || o.nature == .curious
        let third = tail.observe(b,tip:canTouch ? tip(pose,o) : nil,now:now,short:short,
                                 playful:lively && pose.activity.loaf < 0.01)
        let guarding = tail.holding(now) || tail.count > 0
        if guarding { mirror = MirrorGame() }
        else { mirror.observe(b,now:now) }
        responding = guarding || mirror.move != nil
        watching = near && (now < settledUntil || guarding || mirror.holding(now))
        return third && near
    }

    func apply(_ now: Float, pose p: inout Pose, options: Options) {
        tail.apply(now,short:options.resolvedAppearance.shortTail,pose:&p)
        mirror.apply(now,pose:&p)
    }
}
