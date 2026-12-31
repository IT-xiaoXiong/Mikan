import Foundation
import simd

// One full revolution contains an integer number of steps, so wrapping
// the heading through ±π cannot change the active diagonal or its anchor.
struct TurningStride {
    let side: Float
    let yaw: Float
    let weight: Float
    let sectors: Float
    let phase: Float
    let radius: Float

    init?(_ pose: Pose, cat: ResolvedAppearance) {
        let play = pose.activity.performance
        guard let t = play.pursuit, play.spin > 0, !cat.shortTail else { return nil }
        side = pose.activity.side
        yaw = pose.yaw
        weight = smooth(0.12,0.88,play.spin)*(1-pose.sit)
        sectors = cat.anatomy.legs < 0.9 ? 9 : 7
        phase = -side*yaw*sectors/tau
        radius = 0.19 - 0.083*smooth(0.76,2.92,t)
    }

    // Rotate the body about a point inside the turn. The outside pads
    // cover a wider arc. Contact positions stay in world space throughout
    // the stance, including any bank or vertical compression of the body.
    var offset: V3 {
        let transfer = 0.029*sin(phase*tau)
        return rot(yaw,Y) * V3(side*(radius+transfer),0,0) * weight
    }

    struct Step {
        let position: V3
        let lift: Float
        let planted: Bool
    }
    func step(front: Bool, leg: Float) -> Step {
        let outside = leg == side
        let lead: Float = (front == outside ? 0 : 0.5) + (front ? 0.042 : 0)
        let q = phase+lead
        let plant = floor(q)
        let within = q-plant
        let support: Float = outside ? 0.53 : 0.62
        let swing = sat((within-support)/(1-support))
        let lift = sin(swing * .pi)
        let angle = -side*(plant-lead+support*0.5+smooth(0,1,swing))*tau/sectors
        let pad = V3(leg*0.38+side*(front ? 0.025 : 0.245),0.17,front ? 0.635 : -0.54)
        let hop = (outside ? Float(0.213) : 0.124)*lift*lift
        let position = rot(angle,Y)*pad+Y*hop
        return Step(position:position,lift:hop,planted:within<=support)
    }
    func plant(front: Bool, leg: Float, transform: simd_float3x3, root: V3,
               squash: V3, direction: V3, foot: inout V3) {
        guard weight > 0 else { return }
        let step = step(front:front,leg:leg)
        let origin = V3(0,0.90,0)
        let local = (transform.transpose*(step.position-root-origin))/squash+origin
        foot = blend(foot,local-simd_normalize(direction)*0.05,weight)
    }
}
