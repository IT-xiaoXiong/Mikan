import Foundation
import simd

extension WheelPaw {
    // The hips load the opposite side. Alternating the sign every half
    // cycle keeps the weight transfer continuous as the paws trade places.
    func hipShift(lag: Float = 0) -> Float {
        -0.126*side*sin(.pi*min(1,phase-lag))*smooth(0.09,0.27,elapsed)
    }

    // Both forelegs stay stretched along the scratching surface. Slide one
    // paw forward at a time and peel only its wrist off the surface on return.
    func climbingFoot(_ leg: Int, socket: V3, foot: inout V3, wrist: inout V3) {
        let s: Float = leg.isMultiple(of:2) ? 1 : -1
        let tip: V3
        if leg < 2 {
            let active = amount(leg)
            let hook = active*reach
            let open = active*lift
            let climbing = direction == .up
            let spread: Float = climbing ? 0.393 : 0.426
            let brace: Float = climbing ? 2.424 : 2.007
            let peel = active*curl
            tip = V3(s*(spread-0.019*hook+0.009*open),
                     0.63+0.115*open+0.045*peel,brace+1.265*hook-0.05*peel)
            let along = simd_normalize(tip-socket)
            wrist = blend(wrist,along+V3(-0.026*s,0.20*open-0.16*peel,0),slope)
        } else {
            // Hold both rear paws on the same spots throughout the scratch.
            tip = V3(s*0.493,0.247,-1.262)
            wrist = blend(wrist,V3(s*0.14,-0.12,-1),slope)
        }
        foot = blend(foot,tip,slope)
    }

    // On a slope the tail trails behind the hips. Its tip follows the
    // weight transfer later than the base. Preserve the chosen tail length.
    func trail(_ nodes: inout [V4], from hip: V3, short: Bool, long: Bool, time: Float) {
        let length: Float = short ? 0.60 : long ? 2.12 : 1.78
        let baseShift = hipShift()
        for i in nodes.indices {
            let u=Float(i)/Float(nodes.count-1)
            let wave = sin(3.4*time-3.55*u)+0.23*sin(6.7*time-4.8*u)
            let curve = u*(0.55+0.27*wave) - 0.53*sin(u*3.98)
            let lag = hipShift(lag:0.27*length*u) - baseShift
            // A short double flick travels only along the tip, even while
            // both back paws remain planted. Bobtails get the same rhythm.
            let t = (elapsed-0.105*u).truncatingRemainder(dividingBy:2.17)
            let flick = window(t,0.52,0.63,0.65,0.79) - 0.78*window(t,0.75,0.84,0.86,1.02)
            let tip = length*0.108*flick*smooth(0.47,1,u)
            let point = hip+V3(0.52*length*curve+lag+tip,0.09+0.098*sin(u*4.1),-0.275-length*u)
            let old = nodes[i]
            // Sweep around the flank instead of cutting through the spine.
            let progress = smooth(0.16*u,0.80+0.20*u,slope)
            var position = blend(V3(old.x,old.y,old.z),point,progress)
            position.x += length * u * 0.44 * sin(.pi*progress)
            nodes[i] = V4(position,old.w)
        }
    }
}
