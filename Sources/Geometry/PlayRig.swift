import Foundation
import simd

extension PlayMotion {
    func positionLimb(_ i: Int, side: Float, foot: inout V3, direction d: inout V3) {
        let s: Float = i.isMultiple(of:2) ? 1 : -1
        let front = i<2
        if front {
            // The weight shifts over the lower paw before its partner lifts.
            foot = blend(foot,V3(s*0.34,0.155,0.965),knead)
            foot += V3(0,0.284*paws[i],-0.105*paws[i])
            foot = blend(foot,V3(s*(0.39+0.19*reach[i]),1.48+0.635*reach[i],1.04+0.21*reach[i]),beg)
            d = blend(d,V3(s*0.10,-0.46+0.91*reach[i],0.90),beg)
            let together = V3(s*(0.187+0.036*bow),1.282+0.59*reach[i]-0.065*bow,0.87+0.23*bow)
            foot = blend(foot,together,prayer)
            d = blend(d,V3(-s*0.12,0.46-0.87*bow,1),prayer)
            foot = blend(foot,V3(-s*0.31,1.26+0.12*kick[i],0.396+0.053*s),belly)
            d = blend(d,V3(-s*0.17,0.48,-0.92),belly)
            if s == side {
                foot = blend(foot,V3(s*0.355,0.39,1.86),bat)
                foot = blend(foot,V3(s*0.49,1.26+0.22*box,1.03),peek)
            }
            foot = blend(foot,V3(s*0.37,0.32,1.77),launch)
            foot = blend(foot,V3(s*0.38,0.17,1.31),land)
            d = blend(d,V3(s*0.14,-0.21,1),launch)
        } else {
            let extensionY = kick[i-2]
            foot = blend(foot,V3(-s*0.395,1.34+0.45*extensionY,-0.80-0.51*extensionY),rollHip)
            d = blend(d,V3(-s*0.33,0.72,-0.52),rollHip)
            if s == side {
                foot = blend(foot,V3(s*(0.986+0.057*itch),1.91+0.146*itch,0.815),scratch)
                d = blend(d,V3(-s*0.65,0.76,0.06),scratch)
            }
            foot = blend(foot,V3(s*0.325,0.39,-1.37),launch)
            foot.z += 0.28*land
            foot = blend(foot,V3(s*0.395,0.586,-0.508),gatherLegs)
            d = blend(d,V3(s*0.15,-0.80,0.45),gatherLegs)
        }
    }

    func tailJoint(_ p: V3, hip: V3, u: Float, side s: Float, time: Float) -> V3 {
        var joint = p
        if box > 0 {
            let tucked = qbez(hip,V3(s*1.38,0.12,-0.28),V3(s*0.16,0.29,0.44),u)
            joint = blend(joint,tucked,box)
        }
        if rollHip > 0 {
            let flop = qbez(hip,V3(-s*1.28,0.22,-1.05),V3(-s*0.28,0.24,-2.25),u)
            joint = blend(joint,flop,rollHip)
        }
        if beg > 0 {
            let base = qbez(hip,V3(-s*1.39,0.23,-1.14),V3(-s*1.90-2*counter,0.28,-0.33),u)
            joint = blend(joint,base,beg)
        }
        if perch > 0 {
            let wave = sin(time*2.2-1.9*u)
            let hang = qbez(hip,V3(2.385*s,0.62,0.18),V3(1.62*s+0.27*wave,-1.22,0.77),u)
            joint = blend(joint,hang,perch)
        }
        if spin > 0 {
            joint = blend(joint,qbez(hip,V3(-s*2.03,0.81,-1.52),V3(-s*1.38,1.28,0.73),u),spin)
        }
        if haunch+coil > 0 {
            let bend = V3(1.36*s,2.27,-1.41)
            let plume = V3(1.09*s+0.21*wiggle,2.37-0.72*coil,-1.92)
            joint = blend(joint,qbez(hip+V3(0,0.11,-0.19),bend,plume,u),sat(haunch+coil))
        }
        if launch > 0 {
            joint = blend(joint,qbez(hip,V3(0.38*s,1.57,-1.63),V3(0.87*s,0.94,-2.25),u),launch)
        }
        joint.x += u*(0.21*wiggle+0.13*shake*sin(time*31.5-u*4.1))
        joint.y += (0.135*pet+0.068*knead)*u*u*(1+sin(5.9*time-u))
        return joint
    }
}
