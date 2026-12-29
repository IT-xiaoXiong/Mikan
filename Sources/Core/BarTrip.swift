import Foundation
import simd

// Automatic visits use desktop locomotion all the way to the last paw
// plant. Only the short jump crosses the boundary of the walkable area.
struct BarTrip {
    let entering: Bool
    let bounds: V4
    let zones: PerchZones
    let desktop, bar: V2
    let small, large: Float
    private var speed: Float = 0
    private(set) var age: Float = -1
    private var startYaw: Float = 0
    private var start = V2.zero

    init(entering: Bool, origin: V2, bounds: V4, zones: PerchZones, options o: Options,
         bar: V2, size: Float) {
        self.entering = entering
        self.bounds = bounds
        self.zones = zones
        self.bar = bar
        self.small = size
        self.large = o.size
        let u = o.unit
        let pad = simd_min(V2(3.05,2.95)*u, V2(bounds.z-bounds.x,bounds.w-bounds.y)*0.45)
        let upper = bar.y > (bounds.w+bounds.y)/2
        let y = upper ? zones.barMinY - 3.3*u : zones.barMaxY+3.3*u
        desktop = simd_clamp(V2(bar.x,y),V2(bounds.x,bounds.y)+pad,V2(bounds.z,bounds.w)-pad)
        start = origin
        if !entering { age=0 }
    }
    var afterLitter = false
    var forMessage = false
    var jumping: Bool { age >= 0 }
    var finished: Bool { age >= 1.72 }

    mutating func approach(_ dt: Float, center: V2, yaw: Float, ready: Bool, options o: Options) -> Excursion {
        let gap = desktop-center
        let d = simd_length(gap)/o.unit
        let toward = d < 0.12 ? bar-center : gap
        let heading = atan2(toward.x,-toward.y/floorProjection)
        let error = abs(wrap(heading-yaw))
        let aligned = 1-smooth(0.36,1.50,error)
        let allowed = min(o.topSpeed/o.unit,22,sqrt(2*68*d))
        speed = min(speed+83*dt,allowed*aligned)
        if d < 0.12 && ready && error < 0.12 {
            age=0
            start=center
        }
        return Excursion(goal:desktop,heading:heading,pace:speed)
    }

    // Compact the same rig in the air. The feet stay full size until
    // launch, then take the new weight before normal steering resumes.
    mutating func jump(_ dt: Float, time: Float, pose p: inout Pose, center: inout V2,
                       size: inout Float, cue: inout Cue?) {
        if age == 0 { startYaw = p.yaw }
        let old = age
        age += dt*1.73
        let progress = PlayMotion.jumpProgress(age)
        let target = entering ? bar : desktop
        let delta = target-start
        let direction = atan2(delta.x,-delta.y/floorProjection)
        center = start+delta*progress
        size = lerp(large,small,entering ? progress : 1-progress)
        if old < 0.76 && age >= 0.76 { cue = .hop }
        var frame = Pose()
        frame.yaw = wrap(startYaw + wrap(direction-startYaw)*smooth(0,0.70,age))
        frame.time = time
        frame.energy = p.energy
        frame.tailSide = p.tailSide
        frame.tailRise = lerp(p.tailRise,entering ? 0.10 : 0.88,damp(6,dt))
        frame.activity.play(.chase,age:age,dt:dt,weight:window(age,0,0.23,1.48,1.71),side:p.tailSide)
        frame.activity.performance.leap *= 0.72
        p = frame
    }
}
