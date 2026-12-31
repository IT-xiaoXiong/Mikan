import Foundation

// An explicit, focused test in Settings. It never touches Motion, companion
// timers, app preferences, or the cross-application typing observer.
final class KeyboardPractice {
    private(set) var active = false
    private var pad = TinyKeyboard()
    private var previous: Float?

    func setActive(_ enabled: Bool) {
        active = enabled
        previous = nil
        pad = TinyKeyboard()
        if enabled { pad.advance(0,reveal:1) }
    }

    func press(_ key: UInt8, shifted: Bool) {
        guard active, key == KeyLayout.space || KeyLayout.key(key) != nil else { return }
        pad.tap(key,shifted:shifted)
    }

    func sample(_ now: Float) -> Pose {
        var pose = Pose()
        guard active else { return pose }
        pad.advance(max(0,now-(previous ?? now)),reveal:1)
        previous = now
        pose.time = now
        pose.sit = 1
        pose.yaw = -0.05
        pose.activity.keyboard = pad
        return pose
    }
}

// The preview and the movie use synthetic paw beats. They never sample input.
struct ActivityPreview {
    private var art = ActivityPose()
    private var last: Float = 0
    private var beat = 0
    private static let taps: [Float] = [0.76,1.04,1.28,1.55,1.80,2.49,2.78,3.02,3.33,3.62,4.02]

    mutating func sample(_ action: Pastime, time: Float, bubbles: Bubbles = .letters,
                         tail: ResolvedAppearance? = nil) -> Pose {
        let duration: Float
        switch action {
        case .meal,.drink: duration = action.duration+0.8
        case .keyboard: duration = 6.43
        case .yarn: duration = 9.38
        case .perch: duration = 10.8
        default: duration = min(7.4,max(3.4,action.duration+0.80))
        }
        let lead: Float = action == .perch ? 1.06 : 0
        let elapsed = time.truncatingRemainder(dividingBy:duration+lead)
        let t = max(0,elapsed-lead)
        if t < last { beat = 0; art = ActivityPose(); last = 0 }
        let weight = window(t,0,0.24,duration-0.79,duration-0.26)
        art.play(action,age:t,dt:t-last,weight:weight,side:1)
        if action == .yarn && t >= 4.29 {
            art.startledByYarn(t-4.29,weight:weight,side:1)
        }
        if action == .keyboard && beat < Self.taps.count && t >= Self.taps[beat] {
            let letters: [UInt8] = [13,9,11,1,14,13,5,15,23,KeyLayout.space,KeyLayout.enter]
            art.keyboard.tap(bubbles == .letters ? letters[beat] : 0,shifted:bubbles == .letters && beat == 0,
                             showBubble:bubbles != .off)
            beat += 1
        }
        last = t
        var pose = Pose()
        pose.time = time
        pose.activity = art
        pose.stagePosture(action,time:t,side:1)
        if action == .tail, let tail { pose.pursueTail(tail,time:t,side:1,weight:weight) }
        if action == .perch {
            pose.sit = art.performance.perch
            pose.yaw = -lerp(0.32,PlayMotion.rimHeading(t),smooth(0.02,lead,elapsed))
            pose.walk = window(elapsed,0,0.22,0.82,lead)+window(t,1.53,2.19,4.22,4.87)
            pose.phase = elapsed*1.61
        }
        return pose
    }
}

extension Pose {
    // Timed skits keep their whole-turn budget. A bobtail only checks both
    // shoulders, even when the script has room for a complete turn.
    mutating func pursueTail(_ cat: ResolvedAppearance, time t: Float, side: Float,
                             weight: Float, scriptedTurns: Float? = nil) {
        cat.chasingTail(&activity,t:t,weight:weight)
        let turns = min(scriptedTurns ?? 2,cat.chaseTurns)
        yaw = -Pastime.tail.startingHeading*side
        if scriptedTurns == nil || cat.shortTail {
            yaw += cat.tailTurn(t,side:side)
        } else {
            yaw -= side*turns*tau*smooth(0.44,3.34,t)
        }
        look = weight*cat.tailLook(t,side:side)
        walk = activity.performance.spin
        phase = t*2.5*(cat.shortTail ? 0.52 : turns/2)
    }

    // 预览和栏上表演使用相同的坐姿、朝向和追尾转身曲线。
    mutating func stagePosture(_ action: Pastime, time t: Float, side: Float, tailTurns: Float = 2) {
        sit = action.standing ? 0 : 1
        yaw = -action.startingHeading
        if action == .beg || action == .box || action == .pray || action == .hiss { yaw = -0.22 }
        if action == .belly || action == .chase || action == .yarn { yaw = -1.12 }
        if action == .edge { yaw = -0.24 }
        if action == .lounge { activity.performance.perch = 1 }
        yaw *= side
        tailSide = side
        if action == .tail {
            yaw -= side*tailTurns*tau*smooth(0.44,3.34,t)
            walk = activity.performance.spin
            phase = t*2.5*(tailTurns/2)
        }
    }
}
