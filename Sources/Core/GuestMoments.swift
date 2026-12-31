import Foundation
import simd

// A shared clock for cause and response. The visitor receives only a local
// target, never the resident's pointer stream, habits or message state.
enum GuestMoments {
    static func tease(_ t: Float, host: inout VisitBeat, visitor: inout VisitBeat,
                      side s: Float, short: Bool, gap: V2, tip: V2?, style: PerformanceProfile) {
        let show = window(t,0,0.94,1.99,3.07)
        guard show > 0 else { return }
        let watch = window(t,0.46,0.83,1.81,2.39)
        let delay = 0.11*style.hesitation
        let tap = window(t-delay,1.14,1.56,1.69,2.12)
        let tuck = window(t-delay,1.71,2.19,2.48,3.18)
        host.face.offered = s*show
        host.face.tip += (short ? 0.08 : 0.17)*sin(10*t)*show
        host.face.ear += (s > 0 ? V2(0.36,0.08) : V2(0.08,0.36))*tuck
        host.face.head += 0.45*s*tuck
        visitor.face.eye = V2(-s*0.52,-0.49)*watch
        visitor.face.head -= s*0.25*watch
        visitor.face.nod += 0.24*watch
        visitor.art.performance.focused = watch
        if short {
            // A bobtail never grows to meet the paw. The visitor stops
            // short, sniffs and looks back at the owner.
            visitor.art.sniff = tap
            visitor.face.head += 0.45*s*tuck
            visitor.face.paw = -s*0.69*tap
        } else {
            let point = (tip ?? V2(s*1.40,-0.81))-gap
            let x = max(0.63,min(1.92,-s*point.x))
            let y = min(0.17,max(-1.04,point.y))+0.21*(1-tap)
            visitor.face.tapAt = V3(-s*x,y,tap)
        }
    }

    static func yawn(_ t: Float, first: inout VisitBeat, next: inout VisitBeat, delay: Float) {
        guard t >= 0 && t < 3.9 else { return }
        first.art.performance.yawn(t,weight:1)
        next.face.ear.y += 0.31*window(t,0.52,0.67,0.84,1.13)
        next.face.nod += 0.14*window(t,0.69,0.86,1.02,1.26)
        next.art.performance.yawn(t-delay,weight:1)
    }

    static func listen(_ t: Float, who: inout VisitBeat, side: Float, angle: Float) {
        let turn = window(t,0.13,0.54,1.02,1.47)
        let back = window(t,1.11,1.47,1.77,2.19)
        let twitch = window(t,0,0.11,0.29,0.48)
        who.face.ear += (side > 0 ? V2(0.32,0) : V2(0,0.32))*twitch
        who.face.eye += V2(side,0.46)*window(t,0.07,0.20,1.08,1.39)*0.57
        who.face.head += wrap(side*0.86-angle)*turn+0.52*angle*back
        who.face.nod -= 0.16*turn
        who.blink = max(who.blink,0.83*window(t,1.54,1.77,1.83,2.09))
    }
}
