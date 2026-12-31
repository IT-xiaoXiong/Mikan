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
            let flick = 0.43*sin(phase*19-0.85*u)*window(phase,0,0.15,0.31,0.61)
            let pitch = 0.10 + 0.19*wave*u + (0.37+flick)*smooth(0.67,1,u)
            let chase = V3(-side*sin(arc)*cos(pitch),sin(pitch),-cos(arc)*cos(pitch))
            // On the way in and out, route opposing tangents over the
            // haunch so they do not cancel and snap through the body.
            let lift = 3.8*weight*(1-weight)*smooth(0,0.88,-simd_dot(start,chase))
            let direction = blend(start,chase,weight)+Y*lift
            point += direction*(length/max(0.0001,simd_length(direction)))
            tail[i] = V4(point,joint.w)
        }
    }

    // For an arc of half-angle a, the chord/length ratio is sin(a)/a.
    private static func bendAngle(_ ratio: Float) -> Float {
        var lo: Float = 0, hi: Float = 2.62
        for _ in 0..<10 {
            let angle = (lo+hi)*0.5
            if sin(angle)/angle < ratio { hi = angle } else { lo = angle }
        }
        return lo
    }

    // Roll the spare length along the ground instead of shortening links.
    private static func ground(_ delta: V3, rise: Float) -> V3 {
        guard delta.y < rise else { return delta }
        let length = simd_length(delta)
        let up = min(rise,length)
        let run = sqrt(max(0,length*length-up*up))
        let flat = V3(delta.x,0,delta.z)
        return flat*(run/max(0.0001,simd_length(flat)))+Y*up
    }

    // The hip belongs to the new motion from frame one. Rotate the links
    // from the interrupted pose, letting the tip settle after the root.
    mutating func releaseTail(_ saved: TailRelease) {
        guard saved.links.count == tail.count else { return }
        func xyz(_ n: V4) -> V3 { V3(n.x,n.y,n.z) }
        // A turn can already be under way. Preserve the old bearing in
        // world space instead of spinning the displaced tip with the hips.
        let bearing = rot(saved.yaw-pose.yaw,Y)
        var previous = xyz(tail[0]), point = previous
        for i in 1..<tail.count {
            let node = tail[i]
            let current = xyz(node)
            let step = current-previous
            let span = simd_length(step)
            let old = bearing*xyz(saved.links[i]-saved.links[i-1])
            let start = old/max(0.0001,simd_length(old))
            let end = step/max(0.0001,span)
            let u = Float(i)/Float(tail.count-1)
            let f = smooth(0.038*u,TailRelease.duration-0.074*(1-u),saved.age)
            let lift = 3.4*f*(1-f)*smooth(0.05,0.9,-simd_dot(start,end))
            let dir = blend(start,end,f)+Y*lift
            let length = lerp(simd_length(old),span,f)
            let delta = dir*(length/max(0.0001,simd_length(dir)))
            point += Self.ground(delta,rise:min(node.w,current.y)-point.y)
            tail[i] = V4(point,node.w)
            previous = current
        }
    }

    // A long tail can swing outside the canvas while the hips turn back
    // from a roll. Turn the last few links along the current arc. Bending in
    // the ground plane keeps the same length, height and root attachment.
    mutating func foldLongTip() {
        let row = (transform.transpose*X)*squashVec
        let bearing = V3(row.x,0,row.z)
        let radius = simd_length(bearing)
        if radius < 0.1 { return }
        let horizontal = bearing/radius
        let forward = V3(-horizontal.z,0,horizontal.x)
        let edge = canvasSpan*0.5
        func xyz(_ n: V4) -> V3 { V3(n.x,n.y,n.z) }
        func width(_ n: V4) -> Float { abs(worldPt(xyz(n)).x-pose.framingX)+n.w }
        let extent = tail.suffix(9).reduce(Float(0)) { max($0,width($1)) }
        guard extent > edge-0.45 else { return }
        let begin = edge-(longHair ? 0.90 : 0.75)
        let turn = smooth(edge-0.45,edge-0.04,extent)
        var previous = xyz(tail[3]), point = previous
        for i in 4..<tail.count {
            let node = tail[i], source = xyz(node)
            var step = source-previous
            let x = worldPt(source).x-pose.framingX
            let local = abs(x)+node.w
            if local > begin {
                let outward = x > 0 ? horizontal : -horizontal
                let run = simd_dot(step,outward)
                let depth = simd_dot(step,forward)
                let flat = simd_length(V2(run,depth))
                if run > 0 && flat > 0.001 {
                    let q = turn*smooth(begin,edge-0.06,local)*smooth(0.11,0.68,run/flat)
                    let pitch = atan2(depth,run)
                    let arc = 1.55*(2*smooth(-0.47,-0.10,pitch)-1)
                    let angle = lerp(pitch,arc,q)
                    step = (outward*cos(angle)+forward*sin(angle))*flat+Y*step.y
                }
            }
            point += step
            tail[i] = V4(point,node.w)
            previous = source
        }
    }

    // Unwind to the rear before wrapping the opposite flank. A cross-fade
    // of mirrored joint positions would pull the tail through the rump.
    mutating func guardTip(_ cue: V3, side: Float, short: Bool) {
        let base = tail[0], end = tail[12]
        let span = transform*V3(end.x-base.x,end.y-base.y,end.z-base.z)
        let reference = 1.26*side*pose.tailSide
        let arc = reference+wrap(atan2(side*span.x,-span.z)-reference)
        let origin = V3(base.x,base.y,base.z)
        var length: Float = 0
        if cue.y > 0 && !short {
            for i in 1..<tail.count {
                let step = tail[i]-tail[i-1]
                let v = transform*V3(step.x,step.y,step.z)
                length += simd_length(V2(v.x,v.z))
            }
        }
        // A long plume has much more arc length than an ordinary tail.
        // Curve the surplus back around the paws to keep the visible tip
        // on our own side of the visitor's shoulder, still within reach.
        let reach = 1.62 + side*worldPt(origin).x
        let bend = length > 0 ? max(0.87,Self.bendAngle(reach/length)) : 0.87
        let arch = 1.27*smooth(2.10,3.31,length)
        var prev = origin, point = prev, used: Float = 0
        for i in 1..<tail.count {
            let node = tail[i]
            let src = V3(node.x,node.y,node.z)
            let step = src-prev
            let u = Float(i)/Float(tail.count-1)
            let swing = sat((cue.y-0.056*u)/0.944)
            let twitch = cue.x*(short ? 0.81 : 1.03)*smooth(0.44,1,u)
            // Mirror across the screen, not the tilted spine. A local
            // reflection alone buries the tip behind a three-quarter view.
            let v = transform*step
            let initial = arc+wrap(atan2(side*v.x,-v.z)-arc)
            let run = simd_length(V2(v.x,v.z))
            let along = length > 0 ? (used+0.5*run)/length : u
            used += run
            let angle = side*((initial+1.70+bend*(2*along-1))*swing+twitch)
            var delta = transform.transpose*(rot(angle,Y)*rot(-0.36*twitch,X)*v)
            // As the two curls unwind, a plume would briefly point straight
            // out of frame. Raise the base first and let the tip hang back.
            // Vary pitch, preserving link lengths and both endpoints in time.
            let lift = arch*window(swing,0,0.26,0.42,0.97)
            if lift > 0 {
                let flat = V3(delta.x,0,delta.z)
                let run = simd_length(flat)
                if run > 0.0001 {
                    let pitch = atan2(delta.y,run)+lift*(1-2*smooth(0.24,0.79,along))
                    delta = (flat*(cos(pitch)/run)+Y*sin(pitch))*simd_length(delta)
                }
            }
            point += Self.ground(delta,rise:min(node.w,src.y)-point.y)
            tail[i] = V4(point,node.w)
            prev = src
        }
        if cue.z > 0 && !short { gatherTail(side:side,cup:-cue.z) }
    }

    // Bend a full-length tail to the chin or paws. Fit a circular arc to
    // the available length. Blend link directions, never two tip positions
    // on opposite sides of the body. Keep thick plumes outside the cheek.
    mutating func gatherTail(side: Float, cup: Float) {
        func xyz(_ p: V4) -> V3 { V3(p.x,p.y,p.z) }
        let origin = xyz(tail[0])
        var length: Float = 0
        for i in 1..<tail.count { length += simd_distance(xyz(tail[i]),xyz(tail[i-1])) }
        let end = cup > 0 ? head+headBasis*V3(0,-0.27,0.66+tail[12].w) : V3(0,tail[12].w+0.05,0.98)
        let axis = simd_normalize(end-origin)
        let outside = V3(-side,0,-0.32)
        let normal = simd_normalize(outside-axis*simd_dot(outside,axis))
        // At full reach the inverse sinc has an infinite derivative.
        // Ease the last few degrees of bend while the chin approaches.
        let reach = simd_distance(origin,end)/max(0.01,length)
        let ratio = reach < 0.80 ? reach : 0.80+0.20*(1-exp(-5*(reach-0.80)))
        let bend = Self.bendAngle(ratio)
        var prev = origin, point = origin
        var covered: Float = 0
        let w = abs(cup)
        for i in 1..<tail.count {
            let node = tail[i], next = xyz(node)
            let link = next-prev
            let span = simd_length(link)
            let u = (covered+0.5*span)/max(0.01,length)
            covered += span
            let angle = bend*(1-2*u)
            let tangent = axis*cos(angle)+normal*sin(angle)
            let old = link/max(0.0001,simd_length(link))
            let detour = 4*w*(1-w)*smooth(0.23,0.91,-simd_dot(old,tangent))
            var dir = blend(old,tangent,w)+V3(-0.32*side,1,-0.7)*detour
            dir *= span/max(0.0001,simd_length(dir))
            point += Self.ground(dir,rise:node.w-point.y)
            prev = next
            tail[i] = V4(point,node.w)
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
