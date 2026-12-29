import Foundation
import simd

// The host supplies both rectangles in the old screen's units. A trip keeps
// its original gate even if the pointer subsequently moves within the new
// display. A reversal or a change of destination cancels it.
struct DisplayCrossing {
    let source: V4
    let destination: V4
    let walkable: V4
    let edge: V2
    let direction: V2
    let translation: V2
    let unit: Float
    private let target: V2

    init?(source a: V4, destination b: V4, center: V2, mouse: V2, unit u: Float,
          walkable: V4? = nil) {
        guard a != b, a.z>a.x, a.w>a.y, b.z>b.x, b.w>b.y, u>0 else { return nil }
        let horizontal = b.x >= a.z-0.5 || b.z <= a.x+0.5
        let vertical = b.y >= a.w-0.5 || b.w <= a.y+0.5
        guard horizontal || vertical else { return nil }
        let d = mouse-center
        let along = horizontal && (!vertical || abs(d.x)>=abs(d.y)) ? 0 : 1
        let across = 1-along
        let positive = b[along]>=a[along+2]-0.5
        var normal=V2.zero
        normal[along] = positive ? 1 : -1
        let out = a[along+(positive ? 2 : 0)]
        let entry = b[along+(positive ? 0 : 2)]
        let fraction = abs(d[along])>0.01 ? sat((out-center[along])/d[along]) : 0.5
        let projected = center[across] + fraction*d[across]
        func lane(_ lo: Float,_ hi: Float) -> Float {
            let room = min(2.99*u,(hi-lo)*0.45)
            return min(hi-room,max(lo+room,projected))
        }
        let floor = walkable ?? a
        self.walkable = floor
        let lower = max(floor[across],b[across])
        let upper = min(floor[across+2],b[across+2])
        var gate=V2.zero, shift=V2.zero
        gate[along]=out
        shift[along]=entry-out
        // A few pixels of overlap cannot accommodate a whole stride. In
        // that case give each monitor its own reachable exit and entrance,
        // just as for diagonally arranged displays. Ignore the taskbar only
        // along the direction of travel, never on the transverse axis.
        if upper-lower >= 2*2.99*u {
            gate[across]=lane(lower,upper)
        } else {
            gate[across]=lane(floor[across],floor[across+2])
            shift[across]=lane(b[across],b[across+2])-gate[across]
        }
        source=a
        destination=b
        unit=u
        edge=gate
        direction=normal
        translation=shift
        // Aim past the seam, so the gallop never brakes against an invisible
        // wall. Align to the opening before crossing an offset screen.
        target=gate+normal*(5.4*u)
    }

    func signedDistance(_ center: V2) -> Float { simd_dot(center-edge,direction) }
    func approach(center: V2, yaw: Float, limit: Float) -> Excursion {
        let normal = signedDistance(center)
        let sideways = (center-edge)-direction*normal
        let align = smooth(0.58,2.48,simd_length(sideways)/unit)
        let goal=target-direction*(7.24*unit*align)
        let delta=goal-center
        let heading=atan2(delta.x,-delta.y)
        let turn=smooth(0.42,2.54,abs(wrap(heading-yaw)))
        return Excursion(goal:goal,heading:heading,pace:limit/unit*(1-0.91*turn),racing:true)
    }
    func positionInDestination(_ center: V2) -> V2 {
        let minimum=V2(destination.x,destination.y)
        let dimensions=V2(destination.z,destination.w)-minimum
        return (center+translation-minimum)/dimensions
    }
}
