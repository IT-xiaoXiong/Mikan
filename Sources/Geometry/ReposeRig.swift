import Foundation
import simd

extension Repose {
    func body(_ hip: inout V3, _ chest: inout V3, breath: Float, side s: Float) {
        // Drop onto the elbows before the pelvis. The shoulder blades
        // still breathe while the chin rests just above the forepaws.
        hip = blend(hip,V3(0.04*s,0.535,-0.765),stretch)
        chest = blend(chest,V3(-0.03*s,0.526+breath,0.614+0.074*ease),sploot)
        chest.y += 0.10*lift
        // Let the hip slide away from the viewer. The near forearm
        // takes some of the load, with the far shoulder slightly higher.
        hip = blend(hip,V3(-0.127*s,0.544,-0.732),flank)
        chest = blend(chest,V3(0.14*s,0.942+breath-0.061*ease,0.477),lounge)
        hip = blend(hip,V3(0,0.622,-0.499),tuck)
        chest = blend(chest,V3(-0.06*s,1.016+breath,0.318),tuck)
    }

    func face(_ target: inout V3, breath: Float, side s: Float) {
        target = blend(target,V3(0.016*s,1.136+0.6*breath-0.207*ease,1.38+0.055*ease),sploot)
        target.y += 0.34*lift
        target.z -= 0.095*lift
        target = blend(target,V3(0.30*s,1.779+breath-0.088*ease,0.892),lounge)
        target = blend(target,V3(-0.046*s,1.646+breath,0.62),tuck)
    }

    // Use a small eye-level turn after the ears swivel, without rotating
    // the planted feet. The tucked animal looks back over one shoulder.
    func aim(side s: Float) -> V3 {
        let peek = sploot*(0.59+0.16*glance) + 0.22*lift
        let lean = lounge*(0.64+0.23*glance)
        let wary = listen*(0.12+0.58*glance)
        let pitch = 0.045*sploot-0.18*lift-0.08*lounge+0.125*listen
        let tilt = 0.082*ease+0.099*lift-0.19*listen*glance
        return V3(s*(peek+lean+wary),pitch,s*tilt)
    }

    func restLimb(_ limb: inout Limb, side s: Float) {
        let front = limb.front, sign = limb.side, near = sign == s
        var toe: V3, knee: V3
        var bend: Float, angle: Float
        if sploot > 0 || stretch > 0 {
            if front {
                bend = sploot
                toe = V3(sign*0.506,0.17,near ? 1.914 : 1.772)
                knee = V3(sign*0.603,0.226,0.894)
                angle = -0.18*sign
            } else {
                // Open at the hip, then point the toes back instead of
                // flipping the foot direction through a zero vector.
                bend = smooth(near ? 0.14 : 0,near ? 1 : 0.86,stretch)
                toe = V3(sign*(near ? 0.71 : 0.81),0.162,near ? -1.806 : -1.62)
                knee = V3(sign*0.681,0.231,-1.054)
                angle = sign*2.84
            }
        } else if lounge > 0 || flank > 0 {
            if front {
                bend = lounge
                toe = near ? V3(0.551*s,0.17,1.423) : V3(-0.303*s,0.17,0.933)
                knee = near ? V3(0.586*s,0.417,0.762) : V3(-0.31*s,0.53,0.462)
                angle = 0.18*s
            } else {
                bend = flank
                toe = near ? V3(1.132*s,0.17,-0.387) : V3(0.59*s,0.17,-1.029)
                knee = near ? V3(0.657*s,0.329,-0.137) : V3(-0.107*s,0.25,-0.962)
                angle = s*(near ? 1.69 : 2.05)
            }
        } else {
            bend = tuck
            toe = V3(sign*(front ? 0.302 : 0.391),0.17,front ? 0.787 : -0.19)
            knee = V3(sign*(front ? 0.394 : 0.511),front ? 0.549 : 0.31,front ? 0.35 : -0.148)
            angle = sign*(front ? -0.13 : 0.18)
        }
        guard bend > 0 else { return }
        let origin = atan2(limb.footDir.x,limb.footDir.z)
        let turn = origin + wrap(angle-origin)*bend
        let axis = V3(sin(turn),0,cos(turn))
        limb.bend = blend(limb.bend,knee,bend)
        limb.toe = blend(limb.toe,toe,bend)
        limb.footDir = simd_normalize(axis+V3(0,limb.footDir.y*(1-bend),0))
        limb.ankle = limb.toe - limb.footDir*0.14
    }
}

extension Rig {
    // Guide live tangents around the thigh, rebuilding each link from
    // its predecessor. A bobtail folds at the hip, it never grows to
    // reach the forepaws. Leave a hanging window tail to settleTail.
    mutating func reposeTail(_ r: Repose, short: Bool, rail: Float) {
        let amount = max(r.stretch,r.tuck,r.flank)*(1-rail)
        guard amount > 0 else { return }
        let s = pose.activity.side
        let count = tail.count-1
        // On a narrow bar curl the tip upwards before it swings past
        // the near foot. Support stays on the original row of pixels.
        let onBar = pose.renderSize > 0 && r.tuck > 0 && !short
        let length: Float = short ? 0.67 : longHair ? 2.51 : 2.24
        var previous = V3(tail[0].x,tail[0].y,tail[0].z)
        var point = blend(previous,hip+V3(0,0.045,-0.312),amount)
        tail[0] = V4(point,tail[0].w)
        for i in 1...count {
            let u = (Float(i)-0.5)/Float(count)
            let w = smooth(0.16*u,1,amount)
            let node = tail[i]
            let current = V3(node.x,node.y,node.z)
            let delta = current-previous
            previous = current
            let size = simd_length(delta)
            let slow = sin(pose.time*2.06 - 2.3*u)
            let sweep: Float
            let down: Float
            if r.stretch > 0 {
                // Trail between the legs, lifting over the far hock. Only
                // the free end twitches while the paws are still.
                sweep = -s*(0.06 + 1.71*smooth(0.11,0.89,u) + 0.21*slow*u)
                down = 0.11 - 0.68*smooth(0.42,0.78,u) + (1+slow)*0.57*smooth(0.69,1,u)
            } else {
                let arc: Float
                if r.flank > 0 {
                    arc = short ? 0.16+0.43*u : 0.61+1.52*smooth(0.08,0.87,u)
                } else {
                    arc = short ? 0.82+1.43*u : 1.15+2.07*smooth(0.089,0.665,u)
                }
                sweep = s*(arc+0.07*slow*u)
                down = short ? -0.51 : -0.95+0.949*smooth(0.08,0.34,u)+0.074*slow*u
            }
            let hook: Float = onBar ? (longHair ? 0.58 : 0.27)*smooth(0.31,0.84,u) : 0
            let goal = V3(sin(sweep),down+hook,-cos(sweep))
            let old = delta/max(size,0.0001)
            // Move out around the flank before folding forwards. Blending
            // opposing directions directly can flip a whole chain in one frame.
            let via = r.stretch > 0 ? V3(-0.28*s,0.16,-1) : V3(s,0.04+hook,-0.08)
            let dir = qbez(old,via,simd_normalize(goal),w)
            let link = lerp(size,length/Float(count),w)
            var step = dir*(link/max(0.0001,simd_length(dir)))
            let floor = lerp(min(node.w+0.009,current.y),node.w+0.009,w)
            if point.y+step.y < floor {
                let rise = min(link,floor-point.y)
                let flat = V3(dir.x,0,dir.z)
                let run = sqrt(max(0,link*link-rise*rise))
                step = flat*(run/max(0.0001,simd_length(flat)))+Y*rise
            }
            point += step
            tail[i] = V4(point,node.w)
        }
    }
}
