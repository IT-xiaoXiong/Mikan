import Foundation
import simd

// Tray visits have two clocks. The digging clock stops mattering at the
// lip. Both rear paws must be clear and planted before the shaking starts.
struct LitterVisit {
    static let exitAt: Float = 5.33
    static let reach: Float = 4.10
    static let shakeDuration: Float = 2.15

    // Allow the trailing diagonal pair to plant before unloading a heel.
    private(set) var outside: Float = -0.31
    var ready: Bool { outside >= Self.shakeDuration }

    mutating func settle(_ dt: Float, arrived: Bool) {
        if arrived { outside += dt }
    }

    static func fill(_ t: Float) -> Float {
        if t <= 0 || t >= 5.21 { return 0 }
        return t < 1.62 ? 0.3 : t < 3.71 ? 0.6 : 0.9
    }

    static func beat(_ t: Float) -> (age: Float, left: Bool)? {
        guard (0..<1.62).contains(t) || (3.71..<5.21).contains(t) else { return nil }
        let time = t < 1.62 ? t : t-3.71
        return (time.truncatingRemainder(dividingBy:0.45),Int(time/0.45)%2 == 0)
    }

    func shake(_ art: inout ActivityPose, weight: Float) {
        // Release the last walking targets as both feet settle on the
        // floor. Do not let the gait solver start another diagonal step.
        art.performance.brace = smooth(-0.30,-0.01,outside)*weight
        guard outside > 0 else { return }
        art.performance.shakeSand(outside,weight:weight)
        art.performance.crouch = 0.64*weight*window(outside,1.91,2.06,2.10,Self.shakeDuration)
    }
}

// Each lap consists of two crossings. Waypoints are measured in the
// current display's walkable rectangle, including displays left of zero.
// Heading, acceleration and braking are solved before advancing the paws.
struct LitterRun {
    private static let heights: [Float] = [0.74,0.37,0.16,0.84,0.49,0.24]
    private let laps: Int
    private let first: Float
    private let upper: Bool
    private var leg = 0
    private var speed: Float = 0
    private var returnAge: Float = 0
    private var anchor: V2?
    private var side: Float = 1
    private var rub: Float = 0
    var greeting: Bool { leg == 2*laps }
    var finished: Bool { rub >= Pastime.nuzzle.duration }

    init(laps: Int, from center: V2, low: V2, high: V2) {
        self.laps = laps
        first = center.x < (low.x+high.x)/2 ? 1 : -1
        upper = center.y < (low.y+high.y)/2
    }

    mutating func steer(_ dt: Float, center: V2, yaw: Float, mouse: V2,
                        low: V2, high: V2, options o: Options) -> Excursion {
        let u = o.unit
        let target: V2
        if greeting {
            returnAge += dt
            // Track the last approach, but don't drag a rubbing cheek after a
            // moving cursor or chase a pointer indefinitely during work.
            if let anchor {
                rub += dt
                if simd_distance(anchor,mouse) > 3.4*u { rub = Pastime.nuzzle.duration }
                return Excursion(goal:center,heading:-side*0.46)
            }
            let sideRoom = mouse.x < low.x+u || mouse.x > high.x-u
            if sideRoom { side = mouse.x < (low.x+high.x)/2 ? 1 : -1 }
            let spot = simd_clamp(mouse+V2(side*0.78,0.66)*u,low,high)
            if simd_distance(spot,center) < 0.11*u {
                if abs(wrap(yaw+side*0.46)) < 0.19 { anchor = mouse }
                return Excursion(goal:center,heading:-side*0.46,racing:true)
            }
            target = spot
            if returnAge > 1.8+2*simd_distance(low,high)/o.topSpeed {
                rub = Pastime.nuzzle.duration
            }
        } else {
            let x = first*(leg%2 == 0 ? 1 : -1) > 0 ? high.x : low.x
            let y = Self.heights[leg]
            target = V2(x,lerp(low.y,high.y,upper ? y : 1-y))
        }
        let delta = target-center
        let distance = simd_length(delta)/u
        let heading = distance < 0.04 ? yaw : atan2(delta.x,-delta.y/floorProjection)
        let alignment = 1-smooth(0.32,1.13,abs(wrap(heading-yaw)))
        let cap = o.topSpeed/u
        let stop = sqrt(2*94*distance)
        speed = min(speed+98*dt,cap,stop)*alignment
        if !greeting && distance < 0.13 {
            leg += 1
            speed = 0
            if greeting { side = center.x < mouse.x ? -1 : 1 }
        }
        return Excursion(goal:target,heading:heading,pace:speed,racing:true)
    }

    func style(_ art: inout ActivityPose, weight: Float) {
        if anchor != nil { art.play(.nuzzle,age:rub,dt:0,weight:weight,side:side) }
    }
}
