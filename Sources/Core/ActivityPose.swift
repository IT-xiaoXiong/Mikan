import Foundation
import simd

// Only short-lived rendering state. Zero is a decorative bubble, 1...26 are A...Z.
struct KeyBubble {
    var age: Float
    let side: Float
    private(set) var glyph: UInt8
    private var cleared = false
    let drift: Float
    let origin: V2
    let lane: Float
    static let lifetime: Float = 1.72
    static let capacity = 5

    init(side: Float, glyph: UInt8, drift: Float, origin: V2, lane: Float) {
        age = -TinyKeyboard.contact
        self.side = side
        self.glyph = glyph
        self.drift = drift
        self.origin = origin
        self.lane = lane
    }

    mutating func clearLetter() {
        guard glyph != 0 else { return }
        glyph = 0
        cleared = true
    }

    var packed: V4 {
        let t = sat(age / Self.lifetime)
        let launch = 1 - pow(1 - t, 5)
        let swing = 0.15 * sin(t * 8.2 + drift) * sin(.pi * t)
        let x = lerp(origin.x,side * (1.72 + lane + swing),launch)
        let y = lerp(origin.y,2.59,0.91 * t + 0.09 * t * t)
        // An empty soap film keeps floating when the input context changes.
        // Zero remains reserved for an intentionally anonymous heart.
        return V4(x, y, t, cleared ? -1 : Float(glyph))
    }
}

struct TinyKeyboard {
    var reveal: Float = 0
    private(set) var ages = V2(repeating: 10)
    private(set) var bubbles = [KeyBubble]()
    private var start = KeyLayout.home
    private(set) var targets = KeyLayout.home
    private var keyed = [false,false]
    private var retreat = V2.zero
    private(set) var gaze = V2.zero
    private var side = 1
    private var beat = 0
    private var drift: Float = 0
    static let contact: Float = 0.104
    // A second letter on the same side may arrive before the first paw
    // touches down. Finish that contact first, then take the newest target.
    private var nextStrike: (id: UInt8, shifted: Bool)?

    var lift: V2 {
        func height(_ t: Float) -> Float {
            window(t,0,0.055,0.058,Self.contact) + 0.27 * window(t,0.14,0.20,0.21,0.29)
        }
        return V2(height(ages.x), height(ages.y))
    }

    var press: V2 {
        func depth(_ t: Float) -> Float { window(t,0.073,Self.contact,0.145,0.218) }
        return V2(depth(ages.x), depth(ages.y))
    }

    // Keys spring back faster than the warm reflection fades, so the
    // contact is still readable as the wrist comes back up.
    var light: V2 {
        func glow(_ t: Float) -> Float { window(t,0.084,Self.contact,0.196,0.338) }
        return V2(glow(ages.x),glow(ages.y))
    }

    // A second strike can interrupt the return arc. Start at the actual
    // location of the paw, even when the next key is on the same side.
    func paw(_ i: Int) -> V2 {
        let t = ages[i]
        let home = KeyLayout.screen(KeyLayout.home[i]) + V2(0,0.665)
        if retreat[i] > 0 { return home + (start[i]-home) * smooth(0,0.16,retreat[i]) }
        let hit = KeyLayout.screen(targets[i]) + V2(0,0.235)
        let approach = smooth(0,Self.contact,t)
        // Reach across first, then drop the wrist. Even the far number row
        // should show a lift before the downstroke.
        let drop = approach * (0.32 + 0.68 * approach)
        let reach = start[i] + (hit - start[i]) * V2(approach,drop)
        let release = smooth(0.158,0.34,t)
        let up = lift[i]
        let travel = min(1,abs(hit.x-start[i].x))
        let swing = (i == 0 ? 1 : -1)*(0.063+0.075*travel)
        return reach + (home - reach)*release + V2(swing*up,(0.31+0.067*travel)*up)
    }

    private mutating func strike(_ i: Int, at center: V2, keyed: Bool = true) {
        start[i] = paw(i)
        retreat[i] = 0
        self.keyed[i] = keyed
        targets[i] = center
        ages[i] = 0
    }

    mutating func tap(_ id: UInt8 = 0, shifted: Bool = false, showBubble: Bool = true) {
        let key = KeyLayout.key(id)
        let i = key?.paw ?? (1-side)
        guard reveal > 0.84 else { return }
        if ages[i] < 0.12 {
            if showBubble && (1...26).contains(id) { nextStrike = (id,shifted) }
            return
        }
        if let nextStrike, KeyLayout.key(nextStrike.id)?.paw == i { self.nextStrike = nil }
        side = i
        let keyed = key != nil || id == KeyLayout.space
        let landing = id == KeyLayout.space ? KeyLayout.bar : key?.center ?? KeyLayout.anonymousTarget(i,beat:beat)
        if !keyed { beat &+= 1 }
        strike(i,at:landing,keyed:keyed)
        if shifted, key != nil, ages[1-i] >= 0.12,
           let shift = KeyLayout.key(i == 0 ? KeyLayout.rightShift : KeyLayout.leftShift) {
            strike(1-i,at:shift.center)
        }
        // Non-letter keys depress and light up, without exposing a digit
        // or punctuation mark. Anonymous beats and spaces retain the heart.
        guard showBubble, id <= KeyLayout.space else { return }
        drift = (drift + 1.39).truncatingRemainder(dividingBy: 3.65)
        // A burst of IME confirmations or fallback beats must not crowd
        // the next real letter off screen. Never evict a visible letter.
        if bubbles.count == KeyBubble.capacity {
            guard (1...26).contains(id), let slot = bubbles.firstIndex(where: { $0.glyph == 0 }) else { return }
            bubbles.remove(at:slot)
        }
        let direction: Float = i == 0 ? 1 : -1
        var lane: Float = -0.20
        if let other = bubbles.last(where: { $0.side == direction }), other.age < 0.34 {
            lane = other.lane < 0 ? 0.37 : -0.20
        }
        bubbles.append(KeyBubble(side:direction, glyph:key == nil ? 0 : id,
                                 drift:drift, origin:KeyLayout.screen(targets[i]), lane:lane))
    }

    mutating func advance(_ dt: Float, reveal amount: Float) {
        reveal = amount
        ages += V2(repeating: dt)
        // Follow the main key, including when the other paw holds Shift.
        let interest: Float = 1-smooth(0.11,0.32,ages[side])
        gaze += (targets[side]*interest - gaze)*damp(17,dt)
        for i in 0...1 {
            if retreat[i] > 0 {
                retreat[i] = max(0,retreat[i]-dt)
                if retreat[i] == 0 { start[i] = KeyLayout.home[i] }
            }
            if ages[i] >= 0.34 && ages[i] - dt < 0.34 {
                targets[i] = KeyLayout.home[i]
                start[i] = KeyLayout.home[i]
                keyed[i] = false
            }
        }
        for i in bubbles.indices { bubbles[i].age += dt }
        bubbles.removeAll { $0.age >= KeyBubble.lifetime }
        if reveal < 0.001 { bubbles.removeAll(keepingCapacity:true) }
        if let next = nextStrike, let key = KeyLayout.key(next.id) {
            if reveal <= 0.84 || ages[key.paw] > 0.22 { nextStrike = nil }
            else if ages[key.paw] >= 0.12 {
                nextStrike = nil
                tap(next.id,shifted:next.shifted)
            }
        }
    }

    mutating func clearBubbles() {
        anonymize()
        bubbles.removeAll(keepingCapacity:true)
    }

    mutating func anonymize() {
        nextStrike = nil
        for i in bubbles.indices { bubbles[i].clearLetter() }
        // Strip the exact key and highlight immediately. Retract from the
        // visible wrist position without cancelling anonymous strokes.
        for i in 0...1 where keyed[i] {
            start[i] = paw(i)
            targets[i] = KeyLayout.home[i]
            ages[i] = 10
            keyed[i] = false
            retreat[i] = 0.16
        }
    }
}

// The code, gaze and tap ripple share a clock, independent of real input.
struct WorkPanel {
    static let bottom: Float = -1.82
    var reveal: Float = 0
    var phase: Float = 0 // Tap index and progress drive the scrolling display over sixteen taps.
    var focus = V2.zero
    private var target = V2.zero

    struct Taps {
        private var random: ActivityRandom
        private var start: Float = 0
        private var duration: Float = 0
        private var index = -1
        private var previous = V2(0,-1.09)
        private var target = V2(0,-1.09)

        init(seed: UInt64 = 0) { random = ActivityRandom(seed:seed) }

        // Draw once per tap, never per frame. Alternate paws and occasionally
        // reach out to the margins, leaving enough room for the other wrist.
        mutating func frame(at age: Float) -> WorkPanel {
            let elapsed = max(0,age-0.28)
            while elapsed >= start+duration {
                index += 1
                start += duration
                // Start with a quick pair. Leave a little breathing space at the end of the run.
                let beat = index % 6
                duration = random.next(0.45,0.525) + (beat < 2 ? 0 : (beat == 5 ? 0.19 : 0.03))
                previous = target
                let side: Float = index.isMultiple(of:2) ? 1 : -1
                let x = side * random.next(index % 3 == 1 ? 0.99 : 0.16,1.20)
                let row = floor(random.next(0,3))-1
                target = V2(x,-1.09 + 0.245*row + 0.048*x*x)
            }
            let t = sat((elapsed-start)/duration)
            let look = previous + (target-previous)*smooth(0,0.43,t)
            return WorkPanel(reveal:smooth(0,0.47,age),phase:Float(index % 16)+t,
                             focus:look,target:target)
        }
    }

    func paw(_ index: Int) -> V2 {
        let sign: Float = index == 0 ? 1 : -1
        let rest = V2(sign*0.49,-0.52 + 0.021*sin(phase*Float.pi + sign))
        // Lift the next paw as this one releases. The wrist stays continuous
        // across the handoff and the pad is planted from 46% through 55%.
        let t = phase - floor(phase)
        let ready = V2(sign*0.042,0.095)
        guard sign*target.x > 0 else { return rest + ready*smooth(0.59,0.98,t) }
        let start = rest + ready*(1-smooth(0.46,0.78,t))
        let reach = window(t,0,0.46,0.55,1)
        let touch = target + V2(-sign*0.03,0.17)
        return start + (touch-start)*reach
    }
}

// Weights for the wrists, neck, eyelids and spine. These run on the simulation
// clock so the desktop, settings previews and offline renderer share timing.
struct ActivityPose {
    var workingMask = 0
    var performance = PlayMotion()
    var keyboard = TinyKeyboard()
    var workPanel = WorkPanel()
    var workmates: WorkmateScene?
    var wash: Float = 0
    var lick: Float = 0
    var wipe: Float = 0
    var loaf: Float = 0
    var rub: Float = 0
    var peek: Float = 0
    var bat: Float = 0
    var side: Float = 1
    var watch: Float = 0
    var sniff: Float = 0
    var puff: Float = 0
    var spring: Float = 0
    var call: Float = 0
    var chew: Float = 0
    var calling = false

    mutating func eat(_ t: Float) {
        let beat = t.truncatingRemainder(dividingBy:0.7)
        sniff = t < 4.2 ? window(beat,0,0.16,0.26,0.43) : 0
        chew = t < 4.2 ? window(beat,0.33,0.41,0.48,0.61) : 0
        lick = window(t,4.2,4.34,4.46,4.63)
    }

    mutating func drink(_ t: Float, weight: Float) {
        let dip = weight*window(t,0.12,0.52,3.94,4.25)
        let lap = (t-0.39).truncatingRemainder(dividingBy:0.32)
        let taste = window(lap,0,0.10,0.14,0.26)*dip
        lick = 0.37*taste + weight*window(t,4.18,4.36,4.45,4.70)
        sniff = 0.75*dip + 0.18*taste
        performance.tongue = taste
    }

    // The rebound is unexpected. A very short compression replaces the
    // wind-up of a hunting jump. Preserve the toy in the settings preview.
    mutating func startledByYarn(_ age: Float, weight w: Float, side s: Float) {
        let ball = performance.ball
        let approach = performance.crouch
        let watching = performance.alert
        play(.puff,age:max(0,age-0.21),dt:0,weight:w,side:s)
        spring = 0
        let t = sat((age-0.065)/0.478)
        let arc = w*4*t*(1-t)
        performance.ball = ball
        performance.startle = arc
        performance.leap = arc
        // Keep the takeoff vertical. The forward launch used for hunting
        // would swing all four feet apart in the first two frames.
        performance.verticalJump = true
        performance.crouch = lerp(approach,w*0.62,smooth(0,0.048,age))*(1-smooth(0.062,0.134,age))
        // Forepaws lift first and unfold first for a soft landing.
        performance.pullPaws = V2(window(age,0.052,0.165,0.346,0.505),
                                  window(age,0.103,0.224,0.394,0.544))*w
        performance.land = w*window(age,0.477,0.565,0.592,0.785)
        performance.focused = w*window(age,0,0.038,0.76,1.17)
        performance.alert = lerp(watching,0.75*performance.focused,smooth(0,0.082,age))
        puff = max(puff,0.82*w*window(age,0.19,0.39,0.70,1.08))
    }

    mutating func play(_ action: Pastime, age t: Float, dt: Float, weight w: Float, side s: Float) {
        performance = PlayMotion(action,t,w,s)
        side = s
        let grooming = action == .wash ? w : 0
        wash = grooming * window(t,0.12,0.66,3.66,4.20)
        lick = grooming * (window(t,0.64,0.85,0.94,1.11) + window(t,1.14,1.31,1.39,1.58)
                         + window(t,2.45,2.63,2.73,2.88))
        wipe = grooming * (window(t,1.60,1.95,2.00,2.43) + window(t,2.88,3.22,3.30,3.77))
        loaf = action == .loaf ? w * smooth(0.2,1.37,t) : 0
        rub = action == .nuzzle ? w * window(t,0.34,1.04,1.36,2.13) : 0
        peek = action == .hunt ? w * window(t,0.06,0.71,2.37,3.04) : 0
        bat = action == .hunt ? w * window(t,1.04,1.37,1.56,2.17) : 0
        watch = w * (action == .wander || action == .aside ? window(t,0,0.54,1.14,1.92) : 0)
        // The back rises before the bottlebrush tail. Two uneven calls
        // give way to a small silent jaw chatter as the fur settles.
        let startled: Float = action == .puff ? w : 0
        puff = startled * window(t,0.13,0.53,2.12,3.94) + 0.39*performance.hiss
        spring = startled * window(t,0.33,0.51,0.57,0.81)
        call = startled * (window(t,0.86,1.01,1.32,1.62) + 0.89*window(t,1.70,1.84,2.01,2.31))
        calling = startled > 0.5 && t >= 0.86 && t < 2.31
        chew = startled * (window(t,2.41,2.51,2.56,2.64) + window(t,2.68,2.77,2.82,2.91)
                         + 0.80*window(t,3.04,3.12,3.16,3.27) + 0.58*window(t,3.32,3.43,3.45,3.56))
        if Wildlife.supports(action) {
            Wildlife(kind:action,age:t,weight:w,side:-s).animate(&self)
        }
        let reveal = action == .keyboard ? w * smooth(0.06,0.63,t) : 0
        keyboard.advance(dt, reveal:reveal)
    }
}
