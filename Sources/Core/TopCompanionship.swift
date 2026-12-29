import Foundation

// 只随模拟时钟变化，不写入偏好。为下一次场景选择提供动机。
struct PetDrives {
    var energy: Float = 0.78
    var fullness: Float = 0.72
    var playfulness: Float = 0.65

    mutating func advance(_ dt: Float, scene: TopScenario?, pose: Pose, personality: CatPersonality) {
        let playing = scene.map { TopScenario.games.contains($0) || $0 == .topHunt } ?? false
        let effort = max(pose.run,pose.hop,playing ? 0.72 : 0)
        energy = sat(energy + dt*(pose.sleep > 0.8 ? 0.08 : (-0.004 - 0.041*effort)*(0.5+personality.laziness)))
        fullness = sat(fullness - dt*(0.007 + 0.006*effort)*(0.5+personality.appetite))
        let recovery: Float = pose.sleep > 0.8 ? 0.08 : fullness > 0.65 ? 0.03 : 0.012
        playfulness = sat(playfulness + dt*(playing ? -0.09 : recovery*(0.5+personality.playfulness)))
    }
}

// 顶部只接收匿名节拍和短时鼠标水平折返，不接收键值、字母或插入点。
struct TopInteraction {
    private var keyCount = 0
    private(set) var sinceKey: Float = 10
    private(set) var teaserAge: Float = 10
    var cheerPending = false
    private var extreme: Float?
    private var direction: Float = 0
    private var turns: [(time: Float, x: Float)] = []
    private var time: Float = 0

    var typing: Bool { keyCount >= 3 && sinceKey < 1.8 }
    var teasing: Bool { teaserAge < 1.6 }
    var beat: Float { window(sinceKey,0,0.06,0.09,0.24) }

    mutating func key() {
        keyCount = sinceKey < 1.8 ? min(9,keyCount+1) : 1
        sinceKey = 0
    }

    mutating func endInput() {
        keyCount = 0
        sinceKey = 10
        cheerPending = false
    }

    mutating func advance(_ dt: Float, teaserX: Float?, affection: Float) {
        time += dt
        teaserAge += dt
        sinceKey += dt
        if Float(keyCount) >= (9-6*affection).rounded() && sinceKey >= 1.8 { cheerPending = true }
        if sinceKey >= 1.8 { keyCount = 0 }
        guard let x = teaserX, !teasing else {
            direction = 0
            extreme = nil
            turns.removeAll(keepingCapacity:true)
            return
        }
        let previous = extreme ?? x
        if extreme == nil { extreme = x }
        let delta = x-previous
        if direction*delta > 0 { extreme = x }
        guard abs(delta) >= 6 && direction*delta <= 0 else { return }
        if direction != 0 {
            turns.removeAll { time-$0.time > 0.8 }
            turns.append((time,previous))
            if turns.count >= 3 {
                let travel = zip(turns,turns.dropFirst()).reduce(Float(0)) { $0 + abs($1.0.x-$1.1.x) }
                if travel + abs(delta) > 140-100*affection { teaserAge = 0 }
            }
        }
        direction = delta > 0 ? 1 : -1
        extreme = x
    }
}
