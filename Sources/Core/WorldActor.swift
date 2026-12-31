import Foundation
import simd

enum WorldActorKind: Int, CaseIterable { case none, bowl, litter, bird, yarn, heart, butterfly, fish, box, water, cup, pill, laser, feather, paper, leaf, sunshine, bug }

struct WorldActor {
    var kind: WorldActorKind
    var position: V2
    var velocity = V2.zero
    var peck: Float? = nil  // nil in flight, depth of the peck when grounded
    var facing: Float = 1
    var reveal: Float = 0
    var progress: Float = 1   // 各道具独立使用，例如余粮、吊线长度或纸箱遮挡深度
    var phase: Float = 0
    var opacity: Float = 1
    // At rest the loose end stays on the side it trailed on.
    var rollingLeft: Bool { velocity.x == 0 ? facing < 0 : velocity.x < 0 }
    var pop: Float { kind == .fish ? reveal : 0.72 + 0.28*reveal + 0.1*sin(Float.pi*reveal) }
    // Translation, opacity and reveal are applied by the compositor.
    // Only changing ink invalidates the raster of the independent prop.
    func sameDrawing(as other: WorldActor) -> Bool {
        guard kind == other.kind, scale == other.scale else { return false }
        switch kind {
        case .none,.heart,.sunshine: return true
        case .paper,.leaf,.bug: return phase == other.phase
        case .box: return progress == other.progress
        case .bowl: return progress == other.progress && (progress == 0 || phase == other.phase)
        case .water: return progress == other.progress && (progress == 1 || phase == other.phase)
        case .litter: return progress == other.progress && (progress == 0 || phase == other.phase)
        case .yarn: return phase == other.phase && rollingLeft == other.rollingLeft
        case .bird: return phase == other.phase && peck == other.peck && facing == other.facing
        case .fish,.butterfly,.laser,.feather,.cup,.pill:
            return phase == other.phase && progress == other.progress && facing == other.facing
        }
    }
    var scale: Float = 1      // 每个模型单位对应的点数
}
