import Foundation
import simd

enum PointerRole: Int {
    case arrow, text, hand, precision, wait, forbidden, drag
    var needsSpace: Bool { self == .text || self == .precision || self == .wait || self == .forbidden }
}

// All coordinates are in the same (right, up) desktop space as Motion.
struct DesktopContext {
    var localHour = 12
    var pointer = PointerRole.arrow
    var window: V4?
    var editor: V4?
    // Lessons play a recorded hand path relative to the stock prop anchor.
    var isLesson = false

    // Only two horizontal surfaces with known geometry qualify. Clip against
    // the current monitor first, then reserve room at both ends for the feet.
    struct Ledge {
        let frame: V4
        let field: Bool
        let canLounge: Bool
        let from: V2
        let to: V2
        var direction: Float { to.x > from.x ? 1 : -1 }

        func matches(_ context: DesktopContext) -> Bool {
            (field ? context.editor : context.window) == frame
        }
    }

    func ledge(near center: V2, low: V2, high: V2, unit: Float, allowEditor: Bool) -> Ledge? {
        func find(_ rect: V4?, field: Bool) -> Ledge? {
            guard let r=rect, r.x.isFinite, r.y.isFinite, r.z.isFinite, r.w.isFinite,
                  r.w > r.y, r.w+1.28*unit < high.y, r.w > low.y+1.18*unit else { return nil }
            if field && (r.w-r.y > 8.5*unit || r.w-r.y < 12) { return nil }
            let a=max(low.x,r.x+1.78*unit), b=min(high.x,r.z-1.78*unit)
            guard b-a >= 2.35*unit else { return nil }
            let length=min(4.25*unit,b-a)
            let right=center.x <= (a+b)/2
            let x=right ? max(a,min(b-length,center.x)) : min(b,max(a+length,center.x))
            let y=r.w+1.28*unit
            return Ledge(frame:r,field:field,canLounge:!field && length >= 3.85*unit,
                         from:V2(x,y),to:V2(x+(right ? length : -length),y))
        }
        if let top=find(window,field:false) { return top }
        return allowEditor ? find(editor,field:true) : nil
    }
}

struct RestSpot {
    let offset: V2
    let heading: Float
    static func classic(_ value: Float) -> Self {
        Self(offset: V2(-sin(value)*1.66,1.17+0.68*cos(value)), heading:value)
    }
}

// Draw once per *stop*, never per frame. A separate stream keeps little
// pointer corrections from changing the next game or typing choice.
struct RestPlanner {
    private var seed: UInt64?
    private var anchor: V2?
    private var previous: RestSpot?
    private var protected = false
    init(_ seed: UInt64?) { self.seed = seed }

    mutating func reset() { anchor = nil; previous = nil }

    mutating func choose(mouse: V2, center: V2, bounds b: V4, unit u: Float,
                         roomy: Bool, longHair: Bool) -> RestSpot {
        guard var rng = seed else { return .classic((b.z-mouse.x)/u < 2.76 ? 0.67 : -0.67) }
        if let anchor, let previous, simd_distance(mouse,anchor) < 1.36*u,
           protected || !roomy { return previous }
        let low = V2(b.x,b.y) + V2(longHair ? 2.96 : 2.4,2.24)*u
        let high = V2(b.z,b.w) - V2(longHair ? 2.96 : 2.4,2.83)*u
        let here = (center-mouse)/u
        var best = -Float.infinity
        var result = RestSpot.classic(-0.67)
        for s: Float in [-1,1] {
            // The lower positions keep a three-quarter view of the face.
            for delta in [V2(1.19,1.88),V2(2.01,1.04),V2(2.27,-0.46),V2(1.60,-1.76)] {
                rng = rng &* 2862933555777941757 &+ 3037000493
                let jitter = Float(rng >> 40) / 16777216
                // Leave breathing room for paws and a long-haired cat's side nap.
                let radius: Float = roomy ? 1.80 : longHair ? 1.12 : 1.06
                let offset = V2(s * delta.x,delta.y) * radius
                let point = mouse + offset*u
                let spill = simd_distance(point,simd_clamp(point,low,high))/u
                let detour = min(5,simd_distance(here,offset))
                let repeatCost: Float = previous.map { simd_distance($0.offset,offset)<0.8 ? 0.36 : 0 } ?? 0
                let score = jitter - spill * 3 - detour * 0.085 - repeatCost + delta.y * 0.035
                if score > best {
                    best = score
                    let yaw = min(1.22,atan2(delta.x,delta.y))
                    result = RestSpot(offset:offset,heading:-s*yaw)
                }
            }
        }
        seed = rng
        anchor = mouse
        protected = roomy
        previous = result
        return result
    }
}
