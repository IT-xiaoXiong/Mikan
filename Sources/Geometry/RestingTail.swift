import Foundation
import simd

extension Rig {
    // Curl around the same flank for the whole turn, regardless of which
    // side faces the camera. Rotate each existing link instead of moving the
    // root or stretching a Bézier from the pelvis to a fixed target.
    mutating func pursueTail(_ phase: Float, side: Float, weight: Float) {
        var original = V3(tail[0].x,tail[0].y,tail[0].z)
        var point = original
        for i in 1..<tail.count {
            let joint = tail[i]
            let next = V3(joint.x,joint.y,joint.z)
            let delta = next-original
            original = next
            let u = (Float(i)-0.5)/Float(tail.count-1)
            let length = simd_length(delta)
            let start = delta/max(0.0001,length)
            let wave = sin(5.4*phase-2.35*u)
            let arc = 1.03 + 1.20*smooth(0,0.57,u) + 0.42*smooth(0.50,1,u) + 0.12*wave*u
            let pitch = 0.10 + 0.19*wave*u + 0.37*smooth(0.77,1,u)
            let chase = V3(-side*sin(arc)*cos(pitch),sin(pitch),-cos(arc)*cos(pitch))
            // On the way in and out, route opposing tangents over the
            // haunch so they do not cancel and snap through the body.
            let lift = 3.8*weight*(1-weight)*smooth(0,0.88,-simd_dot(start,chase))
            let direction = blend(start,chase,weight)+Y*lift
            point += direction*(length/max(0.0001,simd_length(direction)))
            tail[i] = V4(point,joint.w)
        }
    }

    // Follow the already simulated links, including their lag and individual
    // flicks. Give the tip most of the extra reach. At floor contact any
    // remaining length travels along the ground, but a hanging tip is free.
    mutating func extendTail(rail: Float, compact: Bool, wrap: Float) {
        let gain: Float = (compact ? 0.15 : 0.245) * (1-0.42*wrap)
        var source = V3(tail[0].x,tail[0].y,tail[0].z)
        var point = source
        let last = Float(tail.count-1)
        for i in 1..<tail.count {
            let node = tail[i]
            let next = V3(node.x,node.y,node.z)
            let u = (Float(i)-0.5)/last
            var step = (next-source)*(1+gain*(0.6+0.8*u))
            source = next
            let contact = min(node.w+0.01,next.y)
            // Thick plumes widen away from the base. Even a rising link
            // can dip under the floor when its radius grows faster than Y.
            if point.y+step.y < contact, rail < 1 {
                let rise = lerp(step.y,min(simd_length(step),contact-point.y),1-rail)
                let run = sqrt(max(0,simd_dot(step,step)-rise*rise))
                let tangent = V3(step.x,0,step.z)
                step = tangent*(run/max(0.001,simd_length(tangent))) + V3(0,rise,0)
            }
            point += step
            tail[i] = V4(point,node.w)
        }
    }

    // Start with the live tail, then turn its links, keeping their lengths.
    // Blending the points of a forward curl into a backward curve would
    // retract the tail through the haunch halfway through a roll.
    mutating func settleTail(short: Bool) {
        let act = pose.activity.performance
        let roll = max(sprawl,act.rollHip)
        let base = max(act.perch,roll)
        let support = pose.simulatedTail ? pose.tailRest.y : act.perch
        let lag = pose.simulatedTail ? pose.tailRest.z-roll : 0
        let s = pose.tailSide
        let length: Float = short ? 0.68 : (longHair ? 2.61 : 2.26)
        let count = tail.count-1
        var previous = V3(tail[0].x,tail[0].y,tail[0].z)
        var point = blend(previous,hip+V3(0,0.039,short ? -0.26 : -0.36),base)
        tail[0] = V4(point,tail[0].w)
        let wave = sin(1.63*pose.time)
        let sway = (0.34-0.23*pose.sleep)*wave + 0.08*sin(2.91*pose.time-0.57)
        let outward = transform.transpose * V3(s,0,0)
        let toward = transform.transpose * Z
        for i in 1...count {
            let u = (Float(i)-0.5)/Float(count)
            let rim = lerp(act.perch,support,u)
            let mix = max(rim,roll)
            let node = tail[i]
            let source = V3(node.x,node.y,node.z)
            let delta = source-previous
            previous = source
            let distance = simd_length(delta)
            let oldDir = delta/max(distance,0.0001)
            let link = lerp(distance,length/Float(count),mix)
            let rest: V3
            if short {
                // A bobtail can turn with the hips but cannot reach the edge.
                rest = V3(s*(0.20+0.55*u),-0.19+0.32*u+0.09*u*wave,-1)
            } else {
                // On the floor the brush lies around the outside of the
                // hind foot. Leave a little movement in the last two links.
                let arc = lerp(-1.05,-1.47,sprawl)+2.61*smooth(0.13,0.98,u)
                let sweep = arc + sway*smooth(0.40,1,u)-0.7*lag*u
                let floor = node.w+0.02
                let down = max(-0.61,min(0.08,(floor-point.y)*2.7))
                let flat = V3(s*cos(sweep),down+0.10*smooth(0.76,1,u)*(1+wave),sin(sweep))
                // The pelvis turns, the ledge stays put. Clear the thigh
                // before dropping over the lip, then curve the tip inward.
                let pendulum = 0.135*sin(1.80*pose.time-1.4*u)*(1-0.73*pose.sleep)
                let pitch = 0.087+1.42*smooth(0.09,0.61,u)+(pendulum-0.96*lag)*u+(0.69+sway)*smooth(0.67,1,u)
                let azimuth = 0.59*sin(.pi*u)
                let across = outward*cos(azimuth)+toward*sin(azimuth)
                let hanging = across*cos(pitch)-Y*sin(pitch)
                rest = blend(flat,hanging,rim/max(0.0001,mix))
            }
            var dir = blend(oldDir,rest,mix)
            if rim>0 && mix<1 && !short {
                // A dangling tip and an upright one may be antiparallel.
                // Route the bend behind the pelvis, away from the viewer.
                let opposed = smooth(0.12,0.94,-simd_dot(oldDir,rest))
                dir -= (Z+toward)*(1.40*mix*(1-mix)*opposed)
            }
            point += dir*(link/max(0.0001,simd_length(dir)))
            if rim<0.0001 {
                let floor = node.w+0.01
                point.y = max(point.y,lerp(min(floor,source.y),floor,mix))
            }
            tail[i] = V4(point,node.w)
        }
    }
}
