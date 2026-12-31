import Foundation
import simd

extension PlayMotion {
    func positionLimb(_ i: Int, side: Float, foot: inout V3, direction d: inout V3) {
        let s: Float = i.isMultiple(of:2) ? 1 : -1
        let front = i<2
        // Absorb a vertical landing over the original four paw prints.
        let reachOnLanding: Float = verticalJump ? 0 : land
        if front {
            // The weight shifts over the lower paw before its partner lifts.
            foot = blend(foot,V3(s*0.34,0.155,0.965),knead)
            foot += V3(0,0.284*paws[i],-0.105*paws[i])
            foot = blend(foot,V3(s*(0.39+0.19*reach[i]),1.48+0.635*reach[i],1.04+0.21*reach[i]),beg)
            d = blend(d,V3(s*0.10,-0.46+0.91*reach[i],0.90),beg)
            let together = V3(s*(0.187+0.036*bow),1.282+0.59*reach[i]-0.065*bow,0.87+0.23*bow)
            foot = blend(foot,together,prayer)
            d = blend(d,V3(-s*0.12,0.46-0.87*bow,1),prayer)
            if s == side {
                foot = blend(foot,V3(s*0.355,0.39,1.86),bat)
                foot = blend(foot,V3(s*0.49,1.26+0.22*box,1.03),peek)
            }
            foot = blend(foot,V3(s*0.37,0.32,1.77),launch)
            foot = blend(foot,V3(s*0.38,0.17,1.31),reachOnLanding)
            d = blend(d,V3(s*0.14,-0.21,1),launch)
            // Stagger the wrists in height and reach so they separate
            // as the bird escapes, even on a thumbnail-sized desktop pet.
            let lead: Float = s == side ? 1 : -1
            foot = blend(foot,V3(0.32*s,1.58-0.17*lead,2.31-0.07*lead),catchBird)
            d = blend(d,V3(-s*0.13,0.56,0.93),catchBird)
        } else {
            if s == side {
                foot = blend(foot,V3(s*(0.986+0.057*itch),1.91+0.146*itch,0.815),scratch)
                d = blend(d,V3(-s*0.65,0.76,0.06),scratch)
            }
            foot = blend(foot,V3(s*0.325,0.39,-1.37),launch)
            foot = blend(foot,V3(0.36*s,0.135-0.073*s*side,-1.76),catchBird)
            foot.z += 0.28*reachOnLanding
            foot = blend(foot,V3(s*0.395,0.586,-0.508),gatherLegs)
            d = blend(d,V3(s*0.15,-0.80,0.45),gatherLegs)
        }
    }

    // All four joints of a limb turn in the same frame. The lower forepaw
    // remains on the floor longer and is the first to take the weight again.
    func rollLimb(_ leg: inout Limb, around center: V3, basis: simd_float3x3, side: Float) {
        let s = leg.side
        let high = s == side
        let swing = leg.front ? rollChest : rollHip
        let lift = smooth(high ? 0.02 : 0.25,high ? 0.43 : 0.73,swing)
        let rest = leg.front ? V3(s*0.34,0.18,high ? 0.88 : 1.11) : V3(s*0.46,0.18,-0.34)
        let wrist, elbow, toes: V3
        if leg.front {
            let flex = wrists[high ? 0 : 1]
            wrist = V3(s*(0.25-0.07*flex),-0.814-0.148*flex,(high ? -0.08 : -0.39)+0.14*flex)
            elbow = V3(s*0.345,-0.454,0.092)
            toes = V3(-0.17*s,-0.30-0.45*flex,-0.88+0.24*flex)
        } else {
            let reach = kick[high ? 0 : 1]
            wrist = V3(s*(0.308+0.058*reach),-0.813-0.405*reach,(high ? -0.386 : 0.063)-0.395*reach)
            elbow = V3(s*0.368,-0.473-0.122*reach,0.224-0.40*reach)
            toes = V3(s*0.23,-0.83+0.24*reach,-0.51-0.32*reach)
        }
        var pad = blend(rest,center+basis*wrist,lift)
        if leg.front && embrace > 0 {
            // Curve the toes inward around the toy instead of crossing wrists.
            let around = V3(s*0.154, -0.77-0.23*touchOffset.y,
                            -0.23+0.44*side*touchOffset.x+(high ? -0.075 : 0.075))
            pad = blend(pad,center+basis*around,embrace)
        }
        pad.y = max(pad.y,0.18)
        let folded = V3(s*0.41,0.33,leg.front ? 0.54 : -0.51)
        let bend = blend(folded,center+basis*elbow,swing)
        leg.bend = blend(leg.bend,bend,belly)
        let dir = blend(V3(side*0.42,0,1),basis*toes,lift)
        leg.footDir = simd_normalize(blend(leg.footDir,dir,belly))
        leg.toe = blend(leg.toe,pad,belly)
        leg.ankle = leg.toe-leg.footDir*0.14
    }

    // Bend each segment before normalizing its direction. The tip trails
    // the root by 140 ms, with a smaller second swish and soft recoil.
    func tailSwish(_ u: Float) -> Float {
        guard swish.y != 0 else { return 0 }
        let t = swish.x-0.14*u
        let first = window(t,0.31,0.56,0.60,0.92)-0.45*window(t,0.77,0.95,0.99,1.19)
        let second = window(t,1.06,1.27,1.32,1.64)-0.38*window(t,1.47,1.70,1.76,2.09)
        return (first+0.82*second)*swish.y*u
    }

    func tailJoint(_ p: V3, hip: V3, u: Float, side s: Float, time: Float) -> V3 {
        var joint = p
        if box > 0 {
            let tucked = qbez(hip,V3(s*1.38,0.12,-0.28),V3(s*0.16,0.29,0.44),u)
            joint = blend(joint,tucked,box)
        }
        if beg > 0 {
            let base = qbez(hip,V3(-s*1.39,0.23,-1.14),V3(-s*1.90-2*counter,0.28,-0.33),u)
            joint = blend(joint,base,beg)
        }
        if spin > 0 && pursuit == nil {
            joint = blend(joint,qbez(hip,V3(-s*2.03,0.81,-1.52),V3(-s*1.38,1.28,0.73),u),spin)
        }
        if haunch+coil > 0 {
            let bend = V3(1.36*s,2.27,-1.41)
            let plume = V3(1.09*s+0.21*wiggle,2.37-0.72*coil,-1.92)
            joint = blend(joint,qbez(hip+V3(0,0.11,-0.19),bend,plume,u),sat(haunch+coil)*(1-0.74*prowl))
        }
        if launch > 0 {
            joint = blend(joint,qbez(hip,V3(0.38*s,1.57,-1.63),V3(0.87*s,0.94,-2.25),u),launch)
            joint = blend(joint,qbez(hip,V3(0.23*s,0.87,-1.69),V3(0.43*s,0.54,-2.68),u),catchBird)
        }
        joint.x += tailTap*u*u*u*0.42*sin(15*time-2.1*u)
        joint.x += u*(0.21*wiggle+0.13*shake*sin(time*31.5-u*4.1))
        joint.y += (0.135*pet+0.068*knead)*u*u*(1+sin(5.9*time-u))
        return joint
    }
}
