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
    private var bird: BirdHunt?
    mutating func pursueBird(_ dt: Float, age: Float, center: V2,
                             facing: Float, normal: Float) -> Excursion? {
        bird?.pursue(dt,age:age,center:center,facing:facing,normal:normal)
    }
    private var birdFade: Float = 1
    private var takeoff: V2?
    private(set) var actor: WorldActor
    private var tray = LitterVisit()
    var leavingTray: Bool { kind == .litter && tray.ready }
    private let exit: V2
    private var elapsed: Float = 0
    private var hover = HoverDwell()
    private var contact: Float?
    private var rolled: Float = 0
    private var rally: YarnRally?
    private var ambush: BoxAmbush?
    private var boxEffort: Float?
    private var liveAge: Float = 0
    var poseAge: Float { t }
    var strikesFromBox: Int { ambush?.strikes ?? 0 }
    private(set) var passes = 0
    private let low, high: V2
    // A compact screen needs only the final shot. On open ground the
    // kitten can catch up to one or two softer taps before the rebound.
    private var shortRolls = 0
    private var strikeAt: Float = 0.89
    private var runOffset = V2.zero
    private var runSpin: Float = 0
    private var bend: Float = 0
    private var t: Float = 0
    private var weight: Float = 0
    private(set) var cue: Cue?
    var yaw: Float {
        switch kind {
        case .litter: return -direction*0.82
        case .yarn: return direction*1.24
        case .birdHunt: return bird?.yaw ?? 0
        case .box: return direction*1.3
        case .meal, .drink: return direction*0.82
        default: return direction*1.02
        }
    }

    init(_ kind: Pastime, at point: V2, screen: V4, low: V2, high: V2, unit u: Float, surprise: Bool, from start: V2? = nil, live: Bool = false) {
        if kind == .box && live { ambush = BoxAmbush() }
        self.kind = kind
        self.surprise = surprise
        boundary = screen
        self.low = low
        self.high = high
        unit = u
        if kind == .birdHunt {
            let target=BirdHunt(from:start ?? (low+high)*0.5,near:point,low:low,high:high,screen:screen,unit:u)
            bird=target
            approach=target.approach
            direction=target.direction
            exit=target.landing
            origin=target.perch
            actor=WorldActor(kind:.bird,position:target.perch,facing:target.direction,scale:u*0.78)
            return
        }
        let towardEdge: Float = point.x < (low.x+high.x)*0.5 ? -1 : 1
        let d = kind == .yarn ? towardEdge : -towardEdge
        direction = d
        let shape: WorldActorKind
        let offset: V2
        switch kind {
        case .meal, .drink:
            shape = kind == .meal ? .bowl : .water
            offset = V2(1.62*d,kind == .drink ? -1.28 : -1.20)
        // Align the bottom with the extended toes on a digging stroke.
        // The bar uses its own, shallower projection in TopCorridor.
        case .litter: shape = .litter; offset = V2(0,-1.30)
        case .box: shape = .box; offset = V2(d*1.70,-0.80)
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
        exit = simd_clamp(approach + V2(d*LitterVisit.reach,-0.42)*u,low,high)
        let margin = min(0.98*u,(screen.z-screen.x)/2)
        origin = simd_clamp(approach+offset*u,V2(screen.x+margin,screen.y),V2(screen.z-margin,screen.w))
        if kind == .yarn {
            let wall = d < 0 ? screen.x : screen.z
            let space = abs(wall-origin.x)/u - 0.69
            shortRolls = space >= 17 ? 2 : space >= 10.6 ? 1 : 0
            let room = (low.y+high.y)*0.5 - approach.y
            bend = (room < 0 ? -1 : 1)*min(1.16,abs(room)/u+0.14,(high.y-low.y)/(2*u))
        }
        let bowl = shape == .bowl || shape == .water
        actor = WorldActor(kind:shape,position:origin,facing:d,progress:bowl ? 1 : 0,scale:bowl ? 0.90*u : u)
    }

    mutating func fitBox(to cat: ResolvedAppearance) {
        guard ambush != nil else { return }
        // Retain a little clearance for the upper lip and both paws.
        let effort = BoxAmbush.effort(cat)
        boxEffort = effort
        let size = 0.94 - 0.046*effort
        actor.scale = unit*size
        actor.position.y = origin.y-(1-size)*0.62*unit
    }

    // Separate the time since the item appeared from the performance clock.
    // The latter only advances after the cat has arrived and turned.
    mutating func update(_ dt: Float, playAge: Float, weight: Float, fade: Float, mouse: V2) {
        cue = nil
        elapsed += dt
        let previousT=t
        liveAge = playAge
        self.t = ambush == nil ? playAge : BoxAmbush.clock(playAge,top:false)
        self.weight = weight
        actor.reveal = smooth(0,0.32,elapsed)*fade
        if kind != .yarn { actor.phase = elapsed }
        if let bird {
            birdFade=fade
            bird.animateBird(&actor,t:t,elapsed:elapsed,dt:playAge == 0 ? dt : max(0,t-previousT),cue:&cue)
        }
        hover.update(dt,cursor:mouse,target:actor.position,
                     near:simd_distance(mouse,actor.position) < 1.32*unit,unit:unit)
        actor.opacity += ((hover.age > 0.48 ? 0.42 : 1)-actor.opacity)*damp(16,dt)
        let playing = playAge > 0 && weight > 0
        if kind == .meal || kind == .drink {
            actor.reveal *= 1 - smooth(-0.12,0.39,t-kind.groomingStart)
        }
        switch kind {
        case .meal:
            actor.progress = 1-sat((t-0.25)/4.2)
            let beat = (t-0.25).truncatingRemainder(dividingBy:0.7)
            if playing && t < 4.45 && beat >= 0.41 && beat-dt < 0.41 { cue = .munch }
        case .drink:
            // Every other lap has a tiny wet click at tongue contact.
            let cycle = (t-0.49).truncatingRemainder(dividingBy:0.64)
            if playing && t<4.02 && cycle >= 0 && cycle < dt { cue = .lap }
            actor.progress = 1-0.64*smooth(0.3,4.1,t)
            actor.phase = t
        case .litter:
            actor.progress = playing ? LitterVisit.fill(t) : 0
            actor.phase = t
            if playing, let beat = LitterVisit.beat(t),
               beat.age >= PawBeat.contact && beat.age-dt < PawBeat.contact { cue = .scratch }
        case .box:
            actor.progress = depth*weight
        case .fish:
            actor.phase = elapsed*0.72
            let kick = Self.fishKick(t)
            actor.position = origin + V2(direction*0.63,0.57)*unit*kick
            if Self.strikes.contains(where:{ t >= $0 && t-dt < $0 }) { cue = .toy }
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
    var airborne: Bool {
        if bird != nil { return (0.67...1.69).contains(t) }
        if surprise, let contact { return t-contact < 0.63 }
        return kind == .box && ((0.34...1.07).contains(t) || (5.04...5.77).contains(t))
    }
    var startled: Bool { surprise && contact != nil }

    mutating func perform(_ dt: Float, center: V2, guide: inout Excursion,
                           brush: Brush? = nil, nature: Temperament = .curious) -> Float {
        switch kind {
        case .birdHunt:
            // Commit from the last planted footprint, not a nearby waypoint.
            let mark = takeoff ?? center
            takeoff = mark
            bird?.steer(&guide,t:t,from:mark)
        case .box:
            let inside = window(t,0.40,0.98,5.10,5.68)
            guide.goal = approach + V2(origin.x-approach.x,0)*inside
            guide.pace = 7
            guide.heading = direction*(1.30-1.08*smooth(0.68,1.33,t)-1.32*smooth(4.16,5.04,t))
            guide.rest = 2.93*window(t,1.04,1.45,4.26,4.76)
            if var play = ambush {
                let local = (brush?.local ?? .zero)+(center-origin)/unit-V2(0,0.96)
                play.advance(dt,t:liveAge-1.58,cursor:local,unit:unit,allowed:brush?.allowed == true,
                             style:PerformanceProfile(nature))
                actor.position.x = origin.x+play.wobble*unit
                if play.sound { cue = play.missed ? .rustle : .pat }
                ambush = play
                return kind.duration+BoxAmbush.pause
            }
        case .litter:
            let step = t-LitterVisit.exitAt
            guide.heading = yaw*(1-2*smooth(3.22,3.79,t))
            guide.rest = 2.91*window(t,1.59,1.91,2.91,3.27)
            if step > 0 {
                let d = simd_distance(exit,center)/unit
                guide.goal = exit
                guide.pace = min(3.42,sqrt(2*9*d))*smooth(0,0.28,step)
                tray.settle(dt,arrived:d < 0.07)
                // Finish turning while walking. A late twist would cause
                // the diagonal step solver to pick up the supporting heel.
                guide.heading = direction*lerp(0.82,1.40,smooth(0,0.36,step))
                guide.look = -0.38*direction*window(tray.outside,0.03,0.26,1.64,1.98)
            }
            return .infinity
        case .meal, .drink:
            // Approach from the back corner of the bowl and keep the
            // near cheek and the tip of the tongue visible over the rim.
            let settle = smooth(-0.27,0.29,t-kind.groomingStart)
            guide.look = -0.24*direction*(1-settle)
            guide.heading = lerp(yaw,0.29*direction,settle)
            guide.rest = 2.94*sqrt(settle)
        case .yarn:
            if let brush, contact == nil, (rally?.canPass ?? (passes == 0 && t > strikeAt+0.04 && actor.velocity.x*direction>0)),
               YarnRally.meets(brush,ball:actor,center:center,side:direction) {
                if rally == nil { rally = YarnRally(ball:actor,side:direction,nature:nature) }
                rally?.intercept(brush,ball:actor,center:center,low:low,high:high)
                passes += 1
                cue = .toy
            }
            if var play = rally {
                play.advance(dt,ball:&actor,center:center,guide:&guide,bounds:boundary)
                if play.tapped { cue = .toy }
                rally = play
                if play.complete {
                    rally = nil
                    runOffset = (actor.position-origin)/unit
                    runSpin = actor.phase*0.61
                    shortRolls = 0
                    strikeAt = t + 0.56
                }
                return .infinity
            }
            return roll(dt,center:center,guide:&guide)
        default: break
        }
        return kind.duration
    }

    // Each tap releases the ball at paw contact. It rolls to rest under
    // constant friction. Wait for the walking solver to plant the cat
    // behind it before winding up again, even at the lowest chase speed.
    private mutating func chase(_ age: Float, room: Float, center: V2, guide: inout Excursion) {
        let reach = min(shortRolls == 2 ? 6.1 : 7.2,(room-5.8)/Float(shortRolls))
        let leg = V2(direction*reach,bend)
        let length = simd_length(leg)
        let duration: Float = 0.64 + length*0.047
        let f = sat(age/duration)
        let progress = f*(2-f)
        let hop = 0.24*sin(.pi*sat(age/0.34))
        actor.position = origin + (runOffset+leg*progress+V2(0,hop))*unit
        actor.velocity = leg*(2*(1-f)*unit/duration)
        actor.phase = (runSpin+direction*length*progress)/0.61
        let target = approach+(runOffset+leg)*unit
        let gap = simd_distance(target,center)/unit
        let pursue = smooth(0.14,0.36,age)
        guide.goal = target
        guide.pace = min(12.2,8.8*gap)*pursue
        let heading = atan2(leg.x,-leg.y/floorProjection)
        guide.heading = lerp(yaw,heading,window(age,0.04,0.26,duration-0.18,duration+0.1))
        guide.look = 0.24*direction*window(age,0,0.12,0.36,0.79)
        if f == 1 && gap < 0.11 {
            runOffset += leg
            runSpin += direction*length
            bend *= -0.84
            shortRolls -= 1
            strikeAt = t + (shortRolls == 0 ? 0.71 : 0.58)
        }
    }

    // Analytic rolling friction on either side of the impact avoids tunneling
    // through a boundary on a slow frame. The catch depends on the live paws.
    private mutating func roll(_ dt: Float, center: V2, guide: inout Excursion) -> Float {
        let age = t-strikeAt
        if age < 0 { return .infinity }
        if age < dt { cue = .toy }
        let start = origin + runOffset*unit
        let wall = direction < 0 ? boundary.x+0.69*unit : boundary.z-0.69*unit
        let length = max(0,(wall-start.x)*direction/unit)
        if shortRolls > 0 {
            chase(age,room:length,center:center,guide:&guide)
            return .infinity
        }
        let seat = approach + runOffset*unit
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
            let gap = distance - (center.x-seat.x)*direction/unit
            if bounced && (gap < 0.38 || back > 3.0) {
                contact = t
                rolled = max(0,distance)*direction
            }
        }
        if let contact {
            let after = t-contact
            distance = abs(rolled) - 0.46*smooth(0,0.25,after)
            let f = sat(after/0.25)
            velocity = -0.46*6*f*(1-f)/0.25
        } else {
            rolled = distance*direction
            let reach = min(length*0.64,11)
            guide.goal = seat + V2(direction*unit*reach,0)
            guide.pace = min(12,reach*2.4)*smooth(0.21,0.55,age)*(1-smooth(0.04,0.40,back))
        }
        let hop = 0.32*window(age,0,0.12,0.13,0.39) + 0.19*window(back,0,0.09,0.12,0.32)
        actor.position = start + V2(direction*distance,hop)*unit
        actor.velocity = V2(direction*velocity*unit,0)
        if let contact, t-contact >= 0.25 { actor.facing = -direction }
        actor.phase = (runSpin+distance*direction)/0.61
        guard let contact else { return .infinity }
        return contact + (surprise ? Pastime.puff.duration+0.21 : 1.45)
    }

    func style(_ art: inout ActivityPose, center: V2, dt: Float) {
        if let bird {
            bird.style(&art,t:t,elapsed:elapsed,fade:birdFade)
            return
        }
        guard weight > 0 else { return }
        if (kind == .meal || kind == .drink) && t >= kind.groomingStart {
            art.play(.wash,age:t-kind.groomingStart,dt:0,weight:weight,side:-direction)
            return
        }
        switch kind {
        case .meal:
            art.eat(max(0,t-0.25))
            art.sniff *= weight
            art.chew *= weight
            art.lick *= weight
        case .drink:
            art.drink(t,weight:weight)
        case .litter:
            tray.shake(&art,weight:weight)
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
            if let rally {
                rally.pose(&art.performance,weight:weight)
            } else if let contact, surprise {
                art.startledByYarn(t-contact,weight:weight,side:-direction)
            } else {
                let catchTime = t-(contact ?? 100)
                let swing = t-strikeAt
                art.performance.bat = weight*(window(swing,-0.45,-0.05,0.03,0.35)+window(catchTime,0,0.15,0.31,0.53))
                art.performance.crouch = weight*(0.54*window(swing,-0.56,-0.35,-0.24,0.02)+0.44*window(catchTime,0,0.12,0.42,0.88))
                art.performance.alert = weight
            }
            let local = (actor.position-center)/unit
            art.performance.ball = V4(local.x,local.y,actor.phase,actor.reveal)
            art.performance.external = true
        default: break
        }
    }

    func pose(_ p: inout Pose, options: Options? = nil) {
        guard weight > 0 else { return }
        switch kind {
        case .meal, .drink:
            p.eating = weight*window(t,0,0.31,kind == .meal ? 4.45 : 3.94,4.62)
            p.happy = max(p.happy,p.activity.chew,p.activity.lick)
        case .litter:
            if let beat = LitterVisit.beat(t) {
                if beat.left {
                    p.leftAge = beat.age
                    p.left = PawBeat.amount(beat.age)*weight
                } else {
                    p.rightAge = beat.age
                    p.right = PawBeat.amount(beat.age)*weight
                }
            } else {
                p.squash -= 0.13*window(t,1.62,1.94,2.97,3.26)*weight
            }
        case .box:
            p.boxDepth = weight*depth
            if let options, let play = ambush {
                let cat = options.resolvedAppearance
                play.pose(&p,weight:p.boxDepth,cat:cat,style:PerformanceProfile(options.nature))
                // The paws are already on the rim. A broad rump needs
                // a second push. Never move either of the jump endpoints.
                guard let strain = boxEffort else { return }
                let press = weight*window(t,0.86,1.12,1.19+strain*0.24,1.67+strain*0.21)
                p.expression.rest.squeeze = press*(0.58+strain*0.42)
                p.expression.rest.shimmy = press*sin((t-0.96)*21)*(0.04+0.16*strain)
                p.expression.nod += 0.27*press
                p.expression.ear.y += 0.37*press
                p.squash -= 0.068*press
            }
        case .fish: p.look += direction*0.34*Self.fishKick(t)*weight
        default: break
        }
    }
}
