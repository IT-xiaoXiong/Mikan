import Foundation
import simd

// These are short exchanges on the existing floor. Positions are in points.
// Spin is integrated from the actual displacement, including on reversals.
struct YarnRally {
    private enum Stage { case returning, trap, shooting, wait }
    private var stage = Stage.returning
    private var from, to, push: V2
    private var delay: Float = 0
    private var elapsed: Float = 0
    private var duration: Float = 0
    private var lift: Float = 0
    private var side: Float
    private var aim: V2
    private var paw: V2
    private var strength: Float = 0
    private var limit: Int
    private(set) var count = 0
    private(set) var complete = false
    private(set) var tapped = false

    init(ball: WorldActor, side: Float, nature: Temperament) {
        from = ball.position
        to = from
        push = from
        aim = from
        paw = V2(side*1.72,-0.83)*ball.scale
        self.side = side
        limit = nature == .playful ? 4 : nature == .shy || nature == .sleepy ? 2 : 3
    }

    var canPass: Bool { count < limit && (count == 0 || stage == .wait || (stage == .shooting && elapsed>0.085)) }

    // A stationary pointer, a fly-by and a mouse moving with the ball
    // cannot return it. Sweep in the opposite direction at its leading edge.
    static func meets(_ b: Brush, ball: WorldActor, center: V2, side: Float) -> Bool {
        guard b.allowed, b.speed > 1.05, b.speed < 18, -side*b.step.x > abs(b.step.y)*0.64,
              (ball.position.x-center.x)*side > 2.13*ball.scale else { return false }
        let relative = b.local - (ball.position-center)/ball.scale
        let f = sat(simd_dot(relative,b.step)/max(0.000001,simd_dot(b.step,b.step)))
        return simd_length(relative-b.step*f) < 0.78 && side*relative.x > -0.42
    }

    mutating func intercept(_ b: Brush, ball: WorldActor, center: V2, low: V2, high: V2) {
        let u = ball.scale
        count += 1
        stage = .returning
        elapsed = 0
        strength = smooth(1.2,15,b.speed)
        from = ball.position
        push = from
        let room = max(0,abs(from.x-center.x)/u-2.36)
        let step = min(room,0.53+room*0.18)
        let curve = max(-0.74,min(0.74,b.step.y/max(0.001,abs(b.step.x))))
        let stepY = max(-0.6,min(0.6,(from.y-center.y-paw.y)/u+curve*0.62))
        aim = simd_clamp(center+V2(side*step,stepY)*u,low,high)
        to = aim+paw
        duration = min(1.32,max(0.35,0.21+simd_distance(from,to)/u/(7.8+7*strength)))
        lift = 0.064+strength*0.16
    }

    mutating func advance(_ dt: Float, ball: inout WorldActor, center: V2,
                          guide: inout Excursion, bounds: V4) {
        tapped = false
        let u = ball.scale
        elapsed += dt
        let previous = ball.position
        let difference = simd_distance(aim,center)/u
        guide.goal = aim
        guide.heading = side*1.24
        guide.pace = min(10,difference*8)*smooth(0,0.16,elapsed+delay)
        guide.look = side*(stage == .wait ? 0.13*sin(4*elapsed) : 0.19)
        if stage == .returning || stage == .shooting {
            let f = sat(elapsed/duration)
            let friction: Float = stage == .returning ? 0.48 : 0.88
            let roll = f*(1+friction*(1-f))
            ball.position = from+(to-from)*roll + V2(0,u*lift*sin(.pi*sat(f*2.6)))
            if f == 1 {
                delay = 1
                if stage == .returning {
                    if difference < 0.1 || elapsed-duration>1 {
                        stage = .trap
                        elapsed = 0
                    }
                } else {
                    stage = .wait
                    elapsed = 0
                }
            }
        } else if stage == .trap {
            // Curl one wrist, hold for a beat, then strike. Reserve the
            // last return for the original wall bounce and possible jump.
            ball.position = to - V2(side*0.16*u,0)*window(elapsed,0,0.13,0.25,0.49)
            if count >= limit { complete = elapsed > 0.53 }
            else if elapsed >= 0.56 {
                tapped = true
                from = ball.position
                let reach = max(2.84,min(8.2,simd_distance(from,push)/u+0.8))
                let margin = V2(0.83,0.72)*u
                let target = V2(from.x+side*reach*u,push.y)
                to = simd_clamp(target,V2(bounds.x,bounds.y)+margin,V2(bounds.z,bounds.w)-margin)
                lift = 0.21
                elapsed = 0
                duration = 0.42+0.072*simd_distance(from,to)/u
                stage = .shooting
            }
        } else if elapsed>1.5 {
            // No reply. Walk to the stopped ball before winding up.
            aim = to-paw
            guide.goal = aim
            guide.pace = min(8,difference*6)*smooth(1.5,1.88,elapsed)
            complete = difference < 0.094 && elapsed > 1.72 || elapsed > 5.5
        }
        let dx = ball.position.x-previous.x
        ball.phase += dx/(u*0.61)
        ball.velocity = (ball.position-previous)/dt
        if abs(dx)>0.001 { ball.facing = dx>0 ? 1 : -1 }
        ball.opacity += (1-ball.opacity)*damp(22,dt)
    }

    func pose(_ a: inout PlayMotion, weight w: Float) {
        let t = elapsed
        a.alert = w
        a.focused = w
        a.bat = 0
        a.crouch = 0
        switch stage {
        case .returning:
            let contact = t-duration
            a.crouch = w*0.43*smooth(-0.34,-0.06,contact)
            a.bat = w*0.62*smooth(-0.19,0,contact)
        case .trap:
            let stand = 1-smooth(0.16,0.45,t)
            a.bat = w*(0.62*(1-smooth(0.10,0.31,t)) + (count<limit ? smooth(0.32,0.56,t) : 0))
            a.crouch = w*(0.43*stand+0.25*window(t,0.14,0.27,0.36,0.55))
        case .shooting:
            a.bat = w*(1-smooth(0.03,0.29,t))
        case .wait:
            a.wiggle = w*0.27*window(t,0.16,0.32,0.89,1.26)*sin(t*12)
        }
    }
}
