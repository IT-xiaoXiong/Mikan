import Foundation
import simd

// The three invitations need a live desktop pointer and the space around it.
// They share the toy controls, not the recorded skit or top-bar action IDs.
enum Invitation: Int, CaseIterable {
    case statue = 1, pass, paper
    var name: String {
        switch self {
        case .statue: return "一二三木头猫"
        case .pass: return "来回传球"
        case .paper: return "拨纸团"
        }
    }
}

struct PlaySpace {
    let dt: Float
    let mouse, center: V2
    let yaw: Float
    let low, high: V2
    let unit: Float
    let brush: Brush?
    let nature: Temperament
    var style: PerformanceProfile { PerformanceProfile(nature) }
    var middle: V2 { (low+high)*0.5 }
    var side: Float { center.x > middle.x ? -1 : 1 }
    func safe(_ point: V2) -> V2 { simd_clamp(point,low,high) }
    func distance(_ point: V2) -> Float { simd_distance(center,point)/unit }
    func walk(to point: V2, speed: Float, facing: Float, stop: Float = 0.14) -> Excursion {
        let target = safe(point)
        let d = (target-center)/unit
        let length = simd_length(d)
        let heading = length < stop ? facing : atan2(d.x,-d.y/floorProjection)
        let alignment = 1-smooth(0.52,1.56,abs(wrap(heading-yaw)))
        return Excursion(goal:target,heading:heading,pace:length < stop ? 0 : min(speed,6.5*length)*alignment)
    }
    func sweep(at point: V2, radius: Float, minimum: Float) -> V2? {
        guard let b = brush, b.canSweep, b.speed >= minimum else { return nil }
        let d = (mouse-point)/unit
        let t = sat(simd_dot(d,b.step)/max(0.000001,simd_dot(b.step,b.step)))
        guard simd_length(d-t*b.step) < radius else { return nil }
        return b.step/max(0.00001,simd_length(b.step))
    }
}

// Keep the stealth game in world space. Only the hand's travel counts
// towards a freeze. Approaching a parked cursor never catches the cat.
struct StatueGame {
    private enum Stage { case wait, stalk, freeze, sneakAway, caught }
    private var stage = Stage.wait
    private var age: Float = 0
    private var total: Float = 0
    private var focus = V2.zero
    private var from = V2.zero
    private var inward: Float = 0
    private var still: Float = 0
    private var heading: Float = 0
    private var side: Float = 1
    let demonstrate: Bool
    private(set) var prompts = 0
    private(set) var stops = 0
    init(demonstrate: Bool = false) { self.demonstrate = demonstrate }
    private(set) var finished = false
    var frozen: Bool { stage == .freeze }

    private mutating func enter(_ next: Stage, _ s: PlaySpace) {
        stage = next
        age = 0
        from = s.center
        heading = s.yaw
        inward = 0
    }

    mutating func advance(_ s: PlaySpace, art: inout ActivityPose, face: inout Expression) -> Excursion {
        let style = s.style
        if total == 0 {
            focus = s.mouse
            side = s.mouse.x < s.center.x ? -1 : 1
            from = s.center
        }
        age += s.dt
        total += s.dt
        let b = s.brush
        let speed = b?.speed ?? 0
        let delta = (s.mouse-s.center)/s.unit
        let gap = simd_length(delta)
        let toward = b.map { -simd_dot($0.step,delta)/max(0.1,gap) } ?? 0
        let directed = b?.canSweep == true && speed > 1.6 && toward > 0.54*speed*s.dt
        inward = directed ? inward+toward : max(0,inward-3*s.dt)
        still = speed < 0.64 ? still+s.dt : 0
        let look = max(-0.46,min(0.46,delta.x*0.23))
        art.side = side
        var path = Excursion(goal:s.center,heading:s.yaw)
        let turnedAway = b?.canSweep == true && toward < -0.025 && speed > 1.42
        if stage != .caught && stage != .sneakAway && (total > 16 || stops >= 3 && stage != .freeze) {
            enter(.sneakAway,s)
        }
        switch stage {
        case .wait:
            // A conspicuous glance over the shoulder before taking the
            // first step. Leave a small runway on a crowded screen.
            path.look = look
            art.performance.alert = window(age,0,0.29,1.34,2.13)
            face.ear.x = 0.32*window(age,0,0.11,0.23,0.57)
            if gap < 4.15 && age < 1.65 {
                let away = V2(-side*4.74,0.72)
                let mark = s.safe(s.mouse+away*s.unit)
                let other = s.safe(s.mouse+V2(-away.x,away.y)*s.unit)
                let edge = simd_distance(mark,s.mouse) > 3.64*s.unit ? mark : other
                path = s.walk(to:edge,speed:3.88,facing:side*1.1)
                path.look = look
            } else if still > 0.34+style.hesitation || age > 2.6 {
                side = delta.x < 0 ? -1 : 1
                focus = s.mouse
                enter(.stalk,s)
            }
        case .stalk:
            let weight = smooth(0,0.34,age)
            let pace = (0.52+0.74*style.pace)*(0.83+0.17*cos(6*age))
            let target = s.safe(focus-V2(side*1.49,-0.73)*s.unit)
            path = s.walk(to:target,speed:pace*weight,facing:side*0.91)
            path.look = look*0.54
            art.performance.prowl = weight*0.84
            art.performance.focused = smooth(0,0.15,age)
            art.performance.wiggle = weight*0.16*sin(12*age)
            face.tip = sin(age*6)*0.39
            if inward >= 0.22+0.09*style.hesitation && gap < 9 && age > 0.26 {
                stops += 1
                enter(.freeze,s)
            } else if demonstrate && stops == 0 && prompts < 2 &&
                      age > (prompts == 0 ? 0.82 : 1.03) && gap > 1.91 && still > 0.38 {
                // Pause with one paw suspended and check the hand. Do not
                // count a demonstration as a catch, a memory or a reward.
                prompts += 1
                enter(.freeze,s)
            } else if s.distance(target) < 0.23 || age > 5.35 {
                enter(s.nature == .reserved || s.nature == .shy || gap > 3.56 ? .sneakAway : .caught,s)
            }
        case .freeze:
            path = Excursion(goal:from,heading:heading)
            let lift = window(age,0,0.107,0.47,0.93)
            let pretending = s.nature == .reserved || s.nature == .shy || stops > 1 || prompts > 1 && stops == 0
            art.performance.prowl = 0.84*(1-smooth(0.07,0.48,age))
            face.paw = side*lift
            face.eye.x = look*window(age,0.17,0.27,0.74,1.14)
            face.head = -side*0.32*window(age,0.3,0.59,1.08,1.52)
            if pretending {
                art.wash = window(age,0.38,0.74,1.19,1.49)
                art.lick = window(age,0.73,0.94,1.01,1.15)
                art.performance.tongue = art.lick
            }
            if stops == 0 {
                face.head += side*0.48*window(age,0,0.16,0.43,0.81)
                face.tip = 0.38*sin(12*age)*window(age,0,0.16,0.50,0.82)
            }
            if age > (pretending ? 1.49 : 0.86) && (turnedAway || still > 0.64 || age > 2.53) {
                focus = s.mouse
                side = delta.x < 0 ? -1 : 1
                enter(stops >= 3 || s.nature == .shy && stops > 1 ? .sneakAway : .stalk,s)
            }
        case .sneakAway:
            path = s.walk(to:from+V2(-side*2.38,0.91)*s.unit,speed:2.58,facing:-side)
            face.head = side*0.43*window(age,0.69,0.93,1.13,1.58)
            face.tip = 0.39*window(age,0.15,0.36,0.55,1.1)
            finished = age > 1.96
        case .caught:
            path.heading = heading
            art.performance.bat = window(age,0.02,0.28,0.36,0.61)
            art.performance.crouch = 0.36*window(age,0,0.10,0.24,0.56)
            art.sniff = window(age,0.56,0.86,1.24,1.52)*(0.74+0.19*sin(age*15))
            finished = age > 1.73
        }
        return path
    }
}

// Start with a demonstration. A nudge, then a look at the hand gives the
// user a second chance before the cat quietly collects her toy.
struct FetchGame {
    enum Stage { case invite, flying, retrieve, bat, curl }
    let paper: Bool
    private var age: Float = 0
    private var total: Float = 0
    private(set) var stage = Stage.invite
    private var side: Float = 1
    private var start = V2.zero
    private var target = V2.zero
    private var seat = V2.zero
    private var duration: Float = 1
    private var first = true
    private let initialOpacity: Float?
    private var returning = false
    private var nextHit: Float = 0
    private var armed = true
    private(set) var passes = 0
    private(set) var nudged = false
    private(set) var finished = false
    private(set) var actor: WorldActor
    private(set) var cue: Cue?

    init(paper: Bool, space s: PlaySpace, ball: WorldActor? = nil, cuddle: Bool = false) {
        self.paper = paper
        let turn: Float = s.mouse.x < s.center.x ? -1 : 1
        let toward = s.center.x + turn*4.6*s.unit
        side = toward >= s.low.x && toward <= s.high.x ? turn : s.side
        let paw = s.center+V2(1.36*side,-0.79)*s.unit
        initialOpacity = ball?.opacity
        actor = ball ?? WorldActor(kind:paper ? .paper : .yarn,position:paw,facing:side,
                                   scale:paper ? 0.87*s.unit : s.unit)
        seat = s.center
        if let ball {
            seat = s.safe(ball.position-V2(side*1.4,-0.79)*s.unit)
            stage = .retrieve
            first = false
            returning = true
        }
        if cuddle { stage = .curl; start = actor.position }
    }

    private mutating func enter(_ next: Stage) {
        age = 0
        stage = next
        start = actor.position
    }

    mutating func rescue(_ s: PlaySpace, direction: V2) {
        armed = false
        passes = 1
        let power = 3.4+3.2*smooth(2,16,s.brush?.speed ?? 0)
        shoot(s,toward:actor.position+direction*power*s.unit,speed:7.4,returned:true)
    }

    private mutating func shoot(_ s: PlaySpace, toward point: V2, speed: Float, returned: Bool) {
        returning = returned
        target = s.safe(point)
        duration = max(0.42,min(1.45,simd_distance(actor.position,target)/(s.unit*speed)))
        enter(.flying)
        cue = .toy
        nextHit = total+0.23
    }

    mutating func advance(_ s: PlaySpace, art: inout ActivityPose, face: inout Expression) -> Excursion {
        total += s.dt
        age += s.dt
        cue = nil
        art.side = -side
        let u = s.unit
        let old = actor.position
        let style = s.style
        var path = Excursion(goal:s.center,heading:side*1.18)
        let waiting = stage == .invite && !first
        let gap = s.distance(actor.position)
        if simd_distance(s.mouse,actor.position) > 1.18*u { armed = true }
        if (waiting || stage == .flying || stage == .retrieve), armed, total > nextHit, total < 23,
           let step = s.sweep(at:actor.position,radius:paper ? 0.69 : 0.83,minimum:paper ? 3.2 : 1.04),
           paper || simd_dot(step,(s.center-actor.position)/u) > gap*0.43 {
            passes += 1
            armed = false
            let strength = smooth(2,17,s.brush?.speed ?? 0)
            let point = paper ? actor.position+step*u*(3.8+strength*6.2) :
                s.center+V2(1.58*side, -0.74+step.y*0.91)*u
            shoot(s,toward:point,speed:6+strength*8,returned:true)
        }
        switch stage {
        case .invite:
            if first {
                let tap = 0.68+style.hesitation
                let swing = age-tap
                art.performance.bat = window(swing,-0.37,-0.02,0.09,0.41)
                art.performance.alert = smooth(0,0.26,age)
                if swing >= 0 {
                    let aim = (s.mouse-s.center)/u
                    let distance = min(6.28,max(3.62,abs(aim.x)-0.60))
                    let rise = max(-1.62,min(1.21,aim.y-0.19))
                    shoot(s,toward:s.center+V2(side*distance,rise)*u,speed:4.62,returned:false)
                    first = false
                }
            } else {
                path.rest = min(2.9,1.92+age)
                let hand = (s.mouse.x-actor.position.x)/u
                let shift = window(age,0.26,0.53,1.24,1.64)+window(age,3.1,3.52,4.29,4.61)
                face.eye.x = max(-1,min(1,hand))*shift*0.64
                face.head = -side*shift*0.49
                face.ear.x = 0.32*shift
                let t = age-1.91
                // Approach before the nudge. Never move a remote ball from
                // a paw that hasn't arrived.
                if t >= 0 && !nudged {
                    seat = s.safe(actor.position-V2(side*1.53,-0.81)*u)
                    path = s.walk(to:seat,speed:2.75*style.pace,facing:side*1.14)
                    if s.distance(seat) < 0.28 { enter(.bat) }
                } else if nudged && age > 2.24+style.hesitation {
                    seat = s.safe(actor.position-V2(side*0.84,-0.64)*u)
                    returning = false
                    enter(.retrieve)
                }
            }
        case .flying:
            let f = sat(age/duration)
            let bounce = sin(.pi*sat(f*2.2))*(paper ? 0.47 : 0.14)
            actor.position = start+(target-start)*(f*(2-f))+V2(0,u*bounce)
            art.performance.focused = 1
            if returning {
                let dx = target.x-s.center.x
                if abs(dx)>0.63*u { side = dx > 0 ? 1 : -1 }
                seat = s.safe(target-V2(1.42*side,-0.78)*u)
                if age > 0.12 { path = s.walk(to:seat,speed:11*style.pace,facing:side*1.16) }
            } else if age < 0.36 {
                art.performance.bat = 1-smooth(0.07,0.35,age)
            }
            if f == 1 { enter(returning ? .retrieve : .invite) }
        case .retrieve:
            path = s.walk(to:seat,speed:returning ? 8.8*style.pace : 3.18,facing:side*1.15)
            art.performance.focused = returning ? 1 : 0.28
            if s.distance(seat) < 0.22 {
                if returning && total < 21 { enter(.bat) } else { enter(.curl) }
            }
        case .bat:
            let beat = age-0.42-style.hesitation*0.4
            path.heading = side*1.20
            art.performance.bat = window(beat,-0.28,-0.03,0.05,0.35)
            art.performance.crouch = 0.32*window(beat,-0.40,-0.23,-0.10,0.04)
            if beat >= 0 {
                if !returning { nudged = true }
                let nudge: Float = returning ? 3.5+style.followThrough*1.2 : 0.87
                let room = (side > 0 ? s.high.x-actor.position.x : actor.position.x-s.low.x)/u
                let direction = room > 0.45 ? side : -side
                let point = actor.position+V2(direction*nudge,0.18)*u
                if direction != side { side = direction }
                shoot(s,toward:point,speed:returning ? 6.7 : 2.63,returned:false)
            }
        case .curl:
            path.heading = side*0.45
            path.rest = 2.9
            let snuggle = window(age,0.12,1.18,4.32,5.4)
            actor.position = start+(s.center+V2(0.39*side,-0.74)*u-start)*smooth(0,1.1,age)
            art.loaf = snuggle
            art.performance.content = window(age,0.61,1.46,4.23,5.17)
            face.nod = 0.22*snuggle
            face.tip = 0.31*snuggle*cos(3*age)
            actor.reveal = 1-smooth(4.1,5.2,age)
            finished = age > 5.48
        }
        if total > 28 && stage != .curl { enter(.curl) }
        let diff = (actor.position-old)/u
        actor.phase += diff.x/(paper ? 0.39 : 0.61)
        actor.velocity = (actor.position-old)/s.dt
        actor.facing = diff.x == 0 ? side : (diff.x > 0 ? 1 : -1)
        if stage != .curl { actor.reveal = initialOpacity == nil ? smooth(0,0.36,total) : 1 }
        actor.opacity = 1-0.57*(1-smooth(0.35,0.87,simd_distance(actor.position,s.mouse)/u))
        if let initialOpacity { actor.opacity = lerp(initialOpacity,actor.opacity,smooth(0,0.42,total)) }
        return path
    }
}
