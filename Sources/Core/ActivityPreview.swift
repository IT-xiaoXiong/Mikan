import Foundation

// The preview and the movie use synthetic paw beats. They never sample input.
struct ActivityPreview {
    private var art = ActivityPose()
    private var last: Float = 0
    private var beat = 0
    private static let taps: [Float] = [0.76,1.04,1.28,1.55,1.80,2.49,2.78,3.02,3.33,3.62,4.02]

    mutating func sample(_ action: Pastime, time: Float) -> Pose {
        let duration: Float = action == .keyboard ? 6.43 : 5.20
        let t = time.truncatingRemainder(dividingBy:duration)
        if t < last { beat = 0; art = ActivityPose(); last = 0 }
        let weight = window(t,0,0.24,duration-0.79,duration-0.26)
        art.play(action,age:t,dt:t-last,weight:weight,side:1)
        if action == .keyboard && beat < Self.taps.count && t >= Self.taps[beat] {
            let letters: [UInt8] = [13,9,11,1,14,13,5,15,23,KeyLayout.space,KeyLayout.enter]
            art.keyboard.tap(letters[beat],shifted:beat == 0)
            beat += 1
        }
        last = t
        var pose = Pose()
        pose.time = time
        pose.sit = action == .nuzzle || action == .puff ? 0 : 1
        pose.yaw = action == .keyboard ? -0.05 : action == .puff ? -1.13 : -0.57
        pose.activity = art
        return pose
    }
}
