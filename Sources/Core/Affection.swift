import Foundation
import simd

// One sample of the ordinary arrow in model units. A pause or a jump across
// the desktop can never be mistaken for a stroke. No clicks are consumed.
struct Brush {
    let local: V2
    let step: V2
    let speed: Float
    let allowed: Bool
    let canSweep: Bool

    init(_ mouse: V2, from previous: V2, center: V2, unit: Float, dt: Float, enabled: Bool) {
        local = (mouse-center)/unit
        step = (mouse-previous)/unit
        let length = simd_length(step)
        speed = length/dt
        allowed = enabled && speed <= 22 && length < 0.52
        // Flicking a toy is quicker than stroking fur. Both recognizers
        // reject disabled input and jumps across windows or displays.
        canSweep = enabled && speed <= 46 && length < 1.15
    }

    var gentle: Bool { allowed && (speed < 5.7 || simd_length(step) < 0.075) }
}

// Approach quietly, brush the back, then leave the existing nap clock alone.
// At 12 Hz Motion substeps the segment before it reaches this recognizer.
struct SleepStroke {
    private var length: Float = 0
    private var last: Float = -10
    private var response: Float = -30
    private var side: Float = 1
    private(set) var cradled = false
    func responding(_ time: Float) -> Bool { time-response < 2.32 || (cradled && time-last < 0.42) }

    mutating func update(_ brush: Brush, asleep: Bool, time: Float) -> Bool {
        if !asleep || !brush.gentle || simd_length(brush.local) > (cradled ? 3.28 : 3.03) {
            cradled = false
            length = 0
            return false
        }
        let step = simd_length(brush.step)
        // The pointer may already rest at the bedside. Wait for a real nudge.
        if step > 0.001 { cradled = true }
        if time-last > 0.32 { length = 0 }
        let offset = brush.local-V2(0,-0.48)
        guard abs(offset.x)<1.49, abs(offset.y)<0.89, step>0.001, time-response>11 else { return false }
        length += step
        last = time
        guard length > 0.57 else { return false }
        side = offset.x >= 0 ? 1 : -1
        response = time
        length = 0
        return true
    }

    func apply(_ p: inout Pose) {
        let t = p.time-response
        guard t >= 0, t < 2.30 else { return }
        let w = smooth(0.59,0.99,p.sleep)
        let flick = window(t,0,0.09,0.12,0.34)-0.41*window(t,0.19,0.27,0.32,0.48)
        p.touchedEar = V2(side,w*flick)
        p.dream += 0.73*w*window(t,0.23,0.45,0.52,1.11)
        p.squash += 0.033*w*window(t,0.12,0.65,0.76,2.22)
        p.happy = max(p.happy,w*window(t,0.20,0.48,1.23,2.24))
    }
}

// A continuation is local to the current pose. The normal head-stroke
// recognizer stays on cooldown, including in independent play.
struct Affection {
    private var sawCheek = false
    private var descent: Float = 0
    private var retreat: Float = 0
    private var last: Float = -2
    private var sweep: Float = 0
    private var direction = V2.zero
    private var turn = false
    private var touchAt: Float = -2
    private var grabAt: Float?
    private var heldAt = V2.zero
    private var previous: PlayMotion?
    private(set) var enjoying = false
    private(set) var finished = false
    var holding: Bool { grabAt != nil }

    mutating func stroke(_ b: Brush, t: Float, yaw: Float, pose: PlayMotion) -> Bool {
        guard b.gentle, t > 0, t < 3.12, abs(b.local.x) < 1.53 else {
            sawCheek = false
            descent = 0
            return false
        }
        if t-last > 0.50 { descent = 0; sawCheek = false }
        if simd_length(b.step) < 0.001 { return false }
        last = t
        let cheek = sin(yaw)*0.59
        if b.local.y > 0.27 && b.local.y < 1.33 && abs(b.local.x-cheek)<0.82 {
            sawCheek = true
        }
        guard sawCheek, b.local.y > -0.94 else { return false }
        let alongBack = -sin(yaw)*b.step.x
        descent = max(0,descent-b.step.y+0.28*alongBack)
        enjoying = descent > 0.21
        if t > 0.44 && descent > 0.69 && b.local.y < 0.16 {
            previous = pose
            return true
        }
        return false
    }

    mutating func tummy(_ b: Brush, t: Float, nature: Temperament) -> Bool {
        guard b.allowed, t>1.25, t<3.69, abs(b.local.x)<0.97,
              abs(b.local.y+0.36)<0.83 else {
            turn = false
            sweep = 0
            return false
        }
        if t-last > 0.40 { sweep = 0; turn = false; direction = .zero }
        let stride = simd_length(b.step)
        guard stride>0.001, b.speed < 10 else { return false }
        last = t
        if let grabAt {
            if t-grabAt > 0.59 { retreat += stride }
            if retreat > (nature == .reserved || nature == .shy ? 0.50 : 1.06) { finished = true }
            return false
        }
        let axis = b.step/stride
        if sweep < 0.024 { direction = axis }
        if simd_dot(axis,direction) < -0.36 && sweep > 0.28 {
            turn = true
            direction = axis
            sweep = 0
        }
        sweep += max(0,simd_dot(b.step,direction))
        if sweep>0.14 && touchAt<0 { touchAt = t }
        let needed: Float = nature == .playful ? 0.17 : nature == .sleepy ? 0.41 : 0.28
        guard turn && sweep>needed && t<3.24 else { return false }
        heldAt = b.local
        grabAt = t
        return true
    }

    func animate(_ a: inout PlayMotion, t: Float, weight: Float) {
        if let previous, t < 0.58 {
            let linger = (1-smooth(0,0.50,t))*weight
            a.chin = previous.chin*linger
            a.pet = previous.pet*linger
            a.content = max(a.content,previous.content*linger)
            a.knead = previous.knead*linger
            a.paws = previous.paws*linger
        }
        let tickle = weight*window(t-touchAt,0,0.12,0.19,0.55)
        a.rock += tickle*0.18
        a.content = max(a.content,tickle*0.87)
        guard let grabAt else { return }
        let age = t-grabAt
        let hug = weight*window(age,0,0.13,0.72,1.04)
        // Close the forepaws first. Three asymmetric heel pushes, each
        // returning to flexion before the other leg reaches full extension.
        let left = window(age,0.09,0.22,0.25,0.39)+0.84*window(age,0.46,0.60,0.64,0.79)
        let right = window(age,0.27,0.40,0.43,0.56)+0.65*window(age,0.66,0.77,0.78,0.96)
        a.embrace = hug
        a.touchOffset = simd_clamp(heldAt+V2(0,0.36),V2(repeating:-0.5),V2(repeating:0.5))
        a.wrists += (V2(0.91,0.98)-a.wrists)*hug
        a.kick += (V2(left,right)-a.kick)*hug
        a.rock = lerp(a.rock,0.55*(right-left),hug)
        a.content *= 1-0.73*hug
        a.focused = max(a.focused,hug)
        if finished { a.tailTap = weight*window(age,0.68,0.85,1.34,1.70) }
    }
}
