import Foundation
import simd

enum WorldActorKind: Int, CaseIterable { case none, bowl, litter, bird, yarn, heart, butterfly, fish, box, water }

struct WorldActor {
    var kind: WorldActorKind
    var position: V2
    var velocity = V2.zero
    var facing: Float = 1
    var reveal: Float = 0
    var progress: Float = 1   // 各道具独立使用，例如余粮、吊线长度或纸箱遮挡深度
    var phase: Float = 0
    var opacity: Float = 1
    // At rest the loose end stays on the side it trailed on.
    var rollingLeft: Bool { velocity.x == 0 ? facing < 0 : velocity.x < 0 }
    var pop: Float { kind == .fish ? reveal : 0.72 + 0.28*reveal + 0.1*sin(Float.pi*reveal) }
    var scale: Float = 1      // 每个模型单位对应的点数
}
