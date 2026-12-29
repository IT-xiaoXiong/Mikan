import Foundation
import simd

// Birds and butterflies never attach to the head or teleport when the cat
// turns. This small track is shared by ledges, the desktop and the guide.
struct Wildlife {
    let kind: Pastime
    let age: Float
    let weight: Float
    let side: Float

    static func supports(_ kind: Pastime) -> Bool { kind == .birdWatch || kind == .flutter }
    var bird: Bool { kind == .birdWatch }
    var voice: Float { bird ? 2.12 : 3.38 }
    private var proximity: Float {
        bird ? window(age,0.19,1.85,3.56,4.82) : window(age,0.18,2.11,3.40,4.67)
    }
    var local: V2 {
        let t = age
        let exit = smooth(3.60,4.84,t)
        let near = proximity
        if bird {
            let sweep = lerp(5.06,1.84,near)-2.72*exit
            return V2(side*(sweep+0.24*sin(t*3.7)),1.68+0.36*sin(4*t)+0.93*exit)
        }
        let touch = window(t,1.79,2.28,3.39,3.87)
        let x = (1-near)*3.55+0.86+0.39*sin(t*6)*(1-touch)
        let y = lerp(1.56+0.45*sin(7*t),0.35,touch)+0.58*exit
        return V2(x*side,y)
    }

    func actor(center: V2, unit: Float, bounds: V4, cursor: V2? = nil) -> WorldActor? {
        let reveal = weight*window(age,0.12,0.51,4.49,4.93)
        guard reveal > 0 else { return nil }
        let padding = V2(0.87,0.68)*unit
        let pos = simd_clamp(center+local*unit,V2(bounds.x,bounds.y)+padding,V2(bounds.z,bounds.w)-padding)
        let alpha: Float = cursor.map { smooth(0.3,1.32,simd_distance($0,pos)/unit) } ?? 1
        return WorldActor(kind:bird ? .bird : .butterfly,position:pos,
                          facing:age<3.62 ? -side : side,reveal:reveal,
                          progress:bird ? 0 : window(age,2.08,2.43,3.3,3.48),
                          phase:age,opacity:0.34+0.66*alpha,scale:unit*(bird ? 0.82 : 0.74))
    }

    // The ears lead, the shoulders lower a beat later. Keep watching the
    // empty patch of sky before resuming the washing stroke.
    func animate(_ a: inout ActivityPose) {
        let t=age, w=weight
        let early = 1-smooth(0.19,0.79,t)
        let resume = window(t,4.95,5.43,5.77,6.34)
        a.wash = w*max(window(t,0,0.18,0.46,0.98)*0.88,resume)
        a.wipe = w*(window(t,0,0.22,0.48,0.90)*0.67+resume*0.68)
        a.lick = w*window(t,5.32,5.51,5.58,5.88)
        a.performance.focused = w*(1-early)*(1-smooth(4.7,5.17,t))
        a.performance.alert = w*window(t,0.54,0.99,4.67,5.16)
        a.performance.crouch = w*window(t,0.89,1.55,4.01,4.98)*(bird ? 0.44 : 0.17)
        a.performance.tailTap = w*window(t,0.86,1.26,3.82,4.41)*0.68
        a.performance.chin = w*window(t,0.51,1.02,4.57,5.16)*max(0,local.y*0.24)
        if bird {
            let chatter = window(t,2.0,2.14,2.39,2.50) + window(t,2.61,2.76,3.04,3.20)
            a.chew = w*chatter*(0.55+0.45*sin(43*t))
            a.performance.shiver = a.chew*0.10
        } else {
            a.performance.inhale = w*window(t,2.70,3.12,3.21,3.39)
            a.performance.sneeze = w*window(t,3.27,3.40,3.49,3.79)
            a.performance.content = w*window(t,2.26,2.44,2.56,2.84)
        }
    }
}

extension PlayMotion {
    mutating func yawn(_ time: Float, weight: Float) {
        let w = weight
        inhale = w*window(time,0.14,0.68,1.28,1.96)
        chin = w*0.51*window(time,0.26,0.85,1.48,2.04)
        yawnGap = w*window(time,0.40,1.04,1.41,1.88)
        tongue = w*(0.85*window(time,0.67,1.04,1.42,1.69)+window(time,1.91,2.03,2.12,2.32))
        content = w*window(time,0.24,0.65,1.52,2.27)
    }
}
