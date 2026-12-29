import Foundation

struct TailDynamics {
    var direction: [Float]
    var angularVelocity = [Float](repeating: 0, count: 12)
    var height = [Float](repeating: 0, count: 12)
    var liftVelocity = [Float](repeating: 0, count: 12)
    init(heading: Float = 0) { direction = Array(repeating: heading, count: 12) }
    mutating func advance(_ dt: Float, heading: Float, canter: Float, pose: inout Pose) {
        // The root follows the hips. The free end catches up a beat later,
        // including when the cat changes its mind partway through a roll.
        let act = pose.activity.performance
        let hip = max(pose.sprawl,act.rollHip) - 0.22*act.rock
        let rest = V3(pose.sit,act.perch,hip)
        pose.tailRest += (rest-pose.tailRest)*damp(8.5,dt)
        let count = max(1, Int(ceil(dt * 120)))
        let h = dt / Float(count)
        for _ in 0..<count {
            for i in direction.indices {
                let u = Float(i) / 11
                let frequency = 42 / (1 + 2.5 * u)
                let drag = lerp(0.92, 0.58, u)
                let error = wrap(heading - direction[i])
                angularVelocity[i] += (error * frequency - 2 * drag * angularVelocity[i]) * frequency * h
                direction[i] = wrap(direction[i] + angularVelocity[i] * h)
                let k = frequency * 1.12
                liftVelocity[i] += ((canter - height[i]) * k - 1.44 * liftVelocity[i]) * k * h
                height[i] += liftVelocity[i] * h
            }
        }
        for i in direction.indices {
            pose.tailLag[i] = max(-1.42, min(1.42, wrap(direction[i] - heading)))
            pose.tailDrop[i] = height[i]
        }
        pose.simulatedTail = true
    }
}
