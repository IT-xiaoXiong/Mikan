import Foundation
import simd

// The destination belongs to the screen, never to the moving cat's canvas.
// The same downstroke drives contact, the toy's departure and its sound.
struct DesktopFind {
    let kind: Pastime
    let direction: Float
    let approach, origin: V2
    let boundary: V4
    let unit: Float
    let surprise: Bool
    private(set) var actor: WorldActor
    private var elapsed: Float = 0
    private var contact: Float?
    private var rolled: Float = 0
    private var t: Float = 0
    private var weight: Float = 0
    private(set) var cue: Cue?
    var yaw: Float {
        switch kind {
        case .litter: return direction*0.8
        case .yarn: return direction*1.24
        case .box: return direction*1.3
        case .meal, .drink: return direction*0.82
        default: return direction*1.02
        }
    }

    init(_ kind: Pastime, at point: V2, screen: V4, low: V2, high: V2, unit u: Float, surprise: Bool) {
        self.kind = kind
        self.surprise = surprise
        boundary = screen
        unit = u
        let towardEdge: Float = point.x < (low.x+high.x)*0.5 ? -1 : 1
        let d = kind == .yarn ? towardEdge : -towardEdge
        direction = d
        let shape: WorldActorKind
        let offset: V2
        switch kind {
        case .meal, .drink:
            shape = kind == .meal ? .bowl : .water
            offset = V2(1.62*d,kind == .drink ? -1.28 : -1.20)
        case .litter: shape = .litter; offset = V2(0,-0.91)
        case .box: shape = .box; offset = V2(d*1.70,-0.69)
        case .fish: shape = .fish; offset = V2(d*1.51,-1.16)
        default: shape = .yarn; offset = V2(d*1.72,-0.83)
        }
        var seat = point
        if kind == .yarn {
            // Leave enough room for a genuine chase even on the nearer side.
            let wall = d < 0 ? screen.x : screen.z
            let distance = min((screen.z-screen.x)*0.49,max(8*u,abs(wall-point.x)))
            seat.x = wall-d*distance
        }
        if kind == .box {
            let end = simd_clamp(point+offset*u,low,high)
            seat.x = end.x - offset.x*u
        }
        approach = simd_clamp(seat,low,high)
        let margin = min(0.98*u,(screen.z-screen.x)/2)
        origin = simd_clamp(approach+offset*u,V2(screen.x+margin,screen.y),V2(screen.z-margin,screen.w))
        let bowl = shape == .bowl || shape == .water
        actor = WorldActor(kind:shape,position:origin,facing:d,progress:bowl ? 1 : 0,scale:bowl ? 0.90*u : u)
    }

    // Separate the time since the item appeared from the performance clock.
    // The latter only advances after the cat has arrived and turned.
    mutating func update(_ dt: Float, playAge: Float, weight: Float, fade: Float, mouse: V2) {
        cue = nil
        elapsed += dt
        self.t = playAge
        self.weight = weight
        actor.reveal = smooth(0,0.32,elapsed)*fade
        actor.phase = elapsed
        let underPointer = simd_distance(mouse,actor.position) < 1.32*unit
        actor.opacity += ((underPointer ? 0.24 : 1)-actor.opacity)*damp(14,dt)
        let playing = playAge > 0 && weight > 0
        switch kind {
        case .meal:
            actor.progress = 1-sat((t-0.25)/4.2)
            let beat = (t-0.25).truncatingRemainder(dividingBy:0.7)
            if playing && t < 4.45 && beat >= 0.41 && beat-dt < 0.41 { cue = .munch }
        case .drink:
            actor.progress = 1-0.64*smooth(0.3,4.1,t)
            actor.phase = t
        case .litter:
            actor.progress = !playing || t>5.21 ? 0 : t<1.62 ? 0.3 : t<3.71 ? 0.6 : 0.9
            let beat = digAge.truncatingRemainder(dividingBy:0.45)
            if digging && beat>=PawBeat.contact && beat-dt<PawBeat.contact { cue = .scratch }
        case .box:
            actor.progress = depth*weight
        case .fish:
            actor.phase = elapsed*0.72
            let kick = Self.fishKick(t)
            actor.position = origin + V2(direction*0.63,0.57)*unit*kick
            if Self.strikes.contains(where:{ t >= $0 && t-dt < $0 }) { cue = .toy }
        case .yarn: actor.phase = rolled/0.61
        default: break
        }
    }

    private static let strikes: [Float] = [0.76,1.71,2.97]
    private static func fishKick(_ t: Float) -> Float {
        for beat in strikes where t >= beat && t < beat+0.69 {
            let fly = (t-beat)/0.69
            return sin(fly*Float.pi)*(1-fly)*1.63
        }
        return 0
    }
    private var depth: Float { window(t,0.88,1.17,4.97,5.36) }
    private var digging: Bool { t > 0 && (t < 1.62 || (t >= 3.71 && t < 5.21)) }
    private var digAge: Float { t < 1.62 ? t : max(0,t-3.71) }
    var airborne: Bool {
        if surprise, let contact { return t-contact < 0.63 }
        return kind == .box && ((0.34...1.07).contains(t) || (5.04...5.77).contains(t))
    }
    var startled: Bool { surprise && contact != nil }

    mutating func perform(_ dt: Float, center: V2, guide: inout Excursion) -> Float {
        switch kind {
        case .box:
            let inside = window(t,0.40,0.98,5.10,5.68)
            guide.goal = approach + V2(origin.x-approach.x,0)*inside
            guide.pace = 7
            guide.heading = direction*(1.30-1.08*smooth(0.68,1.33,t)-1.32*smooth(4.16,5.04,t))
            guide.rest = 2.93*window(t,1.04,1.45,4.26,4.76)
        case .litter:
            guide.heading = yaw*(1-2*smooth(3.22,3.79,t))
            guide.rest = 2.91*window(t,1.59,1.91,2.91,3.27)
        case .meal, .drink:
            // Approach from the back corner of the bowl and keep the
            // near cheek and the tip of the tongue visible over the rim.
            guide.look = -0.24*direction
        case .yarn:
            return roll(dt,center:center,guide:&guide)
        default: break
        }
        return kind.duration
    }

    // Analytic rolling friction on either side of the impact avoids tunneling
    // through a boundary on a slow frame. The catch depends on the live paws.
    private mutating func roll(_ dt: Float, center: V2, guide: inout Excursion) -> Float {
        let age = t-0.89
        if age < 0 { return .infinity }
        if age < dt { cue = .toy }
        let wall = direction < 0 ? boundary.x+0.69*unit : boundary.z-0.69*unit
        let length = max(0,(wall-origin.x)*direction/unit)
        let speed = 8.4 + length*0.91
        let impact = sqrt(max(0.1,speed*speed-4*length))
        let hit = 2*length/(speed+impact)
        let back = max(0,age-hit)
        let travel = min(age,hit)
        let bounced = age >= hit
        var distance = travel*(speed-travel) - back*(0.78*impact-0.62*back)
        var velocity = !bounced ? speed-2*travel : -(0.78*impact-1.24*back)
        if bounced && back < dt { cue = .toy }
        if contact == nil {
            let gap = distance - (center.x-approach.x)*direction/unit
            if bounced && (gap < 0.38 || back > 3.0) {
                contact = t
                rolled = max(0,distance)*direction
            }
        }
        if let contact {
            let after = t-contact
            distance = abs(rolled) - 0.46*smooth(0,0.25,after)
            velocity = -1 + smooth(0,0.25,after)
        } else {
            rolled = distance*direction
            let reach = min(length*0.64,11)
            guide.goal = approach + V2(direction*unit*reach,0)
            guide.pace = min(12,reach*2.4)*smooth(0.21,0.55,age)*(1-smooth(0.04,0.40,back))
        }
        let hop = 0.32*window(age,0,0.12,0.13,0.39) + 0.19*window(back,0,0.09,0.12,0.32)
        actor.position = origin + V2(direction*distance,hop)*unit
        actor.velocity = V2(direction*velocity*unit,0)
        actor.phase = distance*direction/0.61
        guard let contact else { return .infinity }
        return contact + (surprise ? Pastime.puff.duration+0.21 : 1.45)
    }

    func style(_ art: inout ActivityPose, center: V2, dt: Float) {
        guard weight > 0 else { return }
        switch kind {
        case .meal:
            art.eat(max(0,t-0.25))
            art.sniff *= weight
            art.chew *= weight
            art.lick *= weight
        case .drink:
            let dip = weight*window(t,0.12,0.52,3.94,4.25)
            let lap = (t-0.39).truncatingRemainder(dividingBy:0.32)
            let taste = window(lap,0,0.10,0.14,0.26)*dip
            art.lick = 0.37*taste + weight*window(t,4.18,4.36,4.45,4.70)
            art.sniff = 0.75*dip + 0.18*taste
            art.performance.tongue = taste
        case .box:
            art.performance.external = true
            let jump = t > 4 ? t-4.70 : t
            let u = sat((jump-0.40)/0.58)
            art.performance.leap = weight*(4*u*(1-u))
            art.performance.crouch = weight*window(jump,0.09,0.29,0.34,0.50)
            art.performance.land = weight*window(jump,0.87,1.02,1.11,1.29)
            art.performance.hide *= depth
        case .fish:
            let bat = Self.strikes.map { window(t,$0-0.33,$0-0.05,$0+0.02,$0+0.23) }.max() ?? 0
            art.performance.bat = bat*weight
            art.performance.alert = weight*window(t,0,0.42,3.4,4.2)
            art.performance.crouch = weight*0.62*window(t,0.2,0.49,0.56,0.82)
        case .yarn:
            if let contact, surprise {
                art.startledByYarn(t-contact,weight:weight,side:-direction)
            } else {
                let catchTime = t-(contact ?? 100)
                art.performance.bat = weight*(window(t,0.44,0.84,0.92,1.24)+window(catchTime,0,0.15,0.31,0.53))
                art.performance.crouch = weight*(0.54*window(t,0.12,0.50,0.63,0.91)+0.44*window(catchTime,0,0.12,0.42,0.88))
                art.performance.alert = weight
            }
            let local = (actor.position-center)/unit
            art.performance.ball = V4(local.x,local.y,actor.phase,actor.reveal)
            art.performance.external = true
        default: break
        }
    }

    func pose(_ p: inout Pose) {
        guard weight > 0 else { return }
        switch kind {
        case .meal, .drink:
            p.eating = weight*window(t,0,0.31,kind == .meal ? 4.45 : 3.94,4.62)
            p.happy = max(p.happy,p.activity.chew,p.activity.lick)
        case .litter:
            if digging {
                let beat = digAge.truncatingRemainder(dividingBy:0.45)
                if Int(digAge/0.45)%2 == 0 {
                    p.leftAge = beat
                    p.left = PawBeat.amount(beat)*weight
                } else {
                    p.rightAge = beat
                    p.right = PawBeat.amount(beat)*weight
                }
            } else {
                p.squash -= 0.13*window(t,1.62,1.94,2.97,3.26)*weight
            }
        case .box: p.boxDepth = weight*depth
        case .fish: p.look += direction*0.34*Self.fishKick(t)*weight
        default: break
        }
    }
}
