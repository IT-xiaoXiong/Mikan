import Foundation
import simd

extension RestDetails {
    func body(_ hind: inout V3, _ fore: inout V3, near: Float) {
        fore.y -= 0.076*sink+0.132*skid+0.12*slouch
        fore.z += 0.132*sink+0.16*skid-0.19*slouch
        hind.y += 0.069*squeeze-0.043*sink
        hind.x += shimmy+near*(0.092*slouch-0.075*highLeg)
        fore.x += 0.175*shuffle+near*(0.16*skid-0.16*highLeg)
        fore.x -= 0.086*shimmy
        fore.y -= 0.098*squeeze
        hind.z += 0.184*squeeze
        fore.x += 0.11*near*supine
        fore.y += 0.042*supine
    }

    // Set the ankle target before IK so the elbow still meets the chest.
    func leg(_ front: Bool, sign s: Float, near: Float, head: V3, basis: simd_float3x3,
             foot: inout V3, dir: inout V3) {
        if front {
            if sink > 0 {
                foot = blend(foot,V3(s*0.38,0.154,s == near ? 1.17 : 0.99),sink)
                dir = blend(dir,V3(0.12*s,0,1),sink)
            }
            if facePaw > 0 && s == near {
                foot = blend(foot,head+basis*V3(s*0.31,0.025,0.68),facePaw)
                dir = blend(dir,basis*V3(-0.89*s,0.42,0.18),facePaw)
            }
            if skid > 0 && s == near { foot.z += 0.48*skid; foot.x += s*0.23*skid }
            if squeeze > 0 {
                foot = blend(foot,V3(s*0.53,0.41,0.74),squeeze)
                dir = blend(dir,V3(0.29*s,-0.44,0.78),squeeze)
            }
            if dangling > 0 && s != near {
                foot = blend(foot,V3(-s*1.01,0.24,0.67),dangling)
                dir = blend(dir,V3(-s*0.44,-0.83,0.16),dangling)
            }
        } else {
            if highLeg > 0 && s == near {
                foot = blend(foot,V3(s*0.82,1.47,-0.07),highLeg)
                dir = blend(dir,V3(s*0.04,0.94,0.22),highLeg)
            }
            if squeeze > 0 {
                let kick = max(0,s*shimmy)
                foot = blend(foot,V3(s*(0.56+kick),0.56+kick,-0.83-1.1*kick),squeeze)
                dir = blend(dir,V3(s*0.34,0.47,-0.77),squeeze)
            }
        }
        if slouch > 0 {
            let point = front ? V3(s*0.26,0.67,0.67) : V3(s*0.64,0.17,0.96)
            foot = blend(foot,point,slouch)
            dir = blend(dir,V3(0.22*s,front ? -0.8 : 0.14,0.91),slouch)
        }
        if shuffle != 0 {
            let up = max(0,(front ? s : -s)*shuffle)
            foot += V3(0.14*shuffle,0.21*up,0.12*s*shuffle)
        }
        if shadow > 0 {
            foot.x += shadow*(s*0.088-0.094*near)
            foot.y += shadow*(s == near ? 0.13 : 0.08)
        }
        if supine > 0 {
            let lifted = front ? V3(0.426*s,1.226,0.476) : V3(s*0.534,1.051,-1.10)
            foot = blend(foot,lifted,supine)
            dir = blend(dir,V3(-0.3*s,0.80,front ? -0.63 : 0.41),supine)
        }
        let twitch = front ? toes.x : toes.y
        if twitch != 0 && s == (front ? near : -near) {
            foot.y += 0.082*abs(twitch)
            dir.y += 0.53*twitch
        }
    }
}
