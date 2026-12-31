import Foundation
import simd

enum Everyday: Equatable {
    case statue, yarn, paper, gift, leaf, sun, cuddle, greet, boxBall

    init(_ invitation: Invitation) {
        switch invitation {
        case .statue: self = .statue
        case .pass: self = .yarn
        case .paper: self = .paper
        }
    }
}

struct DailyScene {
    let kind: Everyday
    private(set) var fetch: FetchGame?
    private(set) var statue: StatueGame?
    private(set) var primary: WorldActor?
    private(set) var secondary: WorldActor?
    private(set) var face = Expression()
    private(set) var art = ActivityPose()
    private(set) var cue: Cue?
    private(set) var finished = false
    private(set) var age: Float = 0
    private(set) var resting = false
    private(set) var responded = false
    private(set) var shifts = 0
    private var atSpot: Float = 0
    private var mark: V2
    private var origin: V2
    private var seat: V2
    private var side: Float
    private let sunDuration: Float
    private let startHour: Int
    private var touchedAt: Float?
    private var sunFade: (start: Float, light: Float)?

    init(_ kind: Everyday, space s: PlaySpace, hour: Int, ball: WorldActor? = nil, corner: Int = 0, demonstrate: Bool = false) {
        self.kind = kind
        startHour = hour
        sunDuration = 3*60
        origin = s.center
        side = s.mouse.x < s.center.x ? -1 : 1
        seat = s.safe(s.mouse-V2(side*3.24,-1.12)*s.unit)
        mark = seat
        switch kind {
        case .statue: statue = StatueGame(demonstrate:demonstrate)
        case .yarn,.paper,.cuddle:
            fetch = FetchGame(paper:kind == .paper,space:s,ball:ball,cuddle:kind == .cuddle)
        case .gift,.leaf:
            // If the pointer is against the near edge deliver from the
            // opposite side, outside the user's working patch.
            if simd_distance(seat,s.mouse) < 2.45*s.unit {
                side *= -1
                seat = s.safe(s.mouse-V2(side*3.24,-1.16)*s.unit)
            }
            mark = seat+V2(side*1.47,-0.83)*s.unit
        case .sun:
            side = hour < 14 ? 1 : -1
            let y = corner > 2 ? s.high.y : s.low.y
            let preferred: Float = corner == 1 || corner == 3 ? 1 : -1
            let x = (corner == 0 ? s.side : preferred) > 0 ? s.low.x : s.high.x
            let candidate = s.safe(V2(x,y)+V2(side*1.92,0.72)*s.unit)
            origin = simd_distance(candidate,s.mouse) > 5*s.unit ? candidate :
                s.safe(V2(s.low.x+s.high.x-candidate.x,y))
            side = origin.x < s.middle.x ? 1 : -1
            seat = origin
        case .boxBall:
            side = s.side
            seat = s.center
            origin = seat+V2(0,-0.80)*s.unit
        case .greet: break
        }
    }

    // Once picked up, the ball is a regular rally even while the box
    // fades. The box is scenery and should never be parked as a toy.
    var resumable: (kind: Everyday, ball: WorldActor?)? {
        switch kind {
        case .statue,.paper,.yarn: return (kind,primary)
        case .boxBall where fetch != nil: return (.yarn,secondary)
        default: return nil
        }
    }

    mutating func advance(_ s: PlaySpace, hour: Int) -> Excursion {
        age += s.dt
        cue = nil
        face = Expression()
        art = ActivityPose()
        resting = false
        switch kind {
        case .statue:
            guard var game = statue else { break }
            let guide = game.advance(s,art:&art,face:&face)
            finished = game.finished
            responded = game.stops > 0
            statue = game
            return guide
        case .yarn,.paper,.cuddle:
            guard var game = fetch else { break }
            let guide = game.advance(s,art:&art,face:&face)
            primary = game.actor
            cue = game.cue
            finished = game.finished
            responded = game.passes > 0
            resting = game.stage == .curl
            fetch = game
            return guide
        case .gift,.leaf: return deliver(s)
        case .sun: return bask(s,hour:hour)
        case .greet: return greet(s)
        case .boxBall: return ambush(s)
        }
        finished = true
        return Excursion(goal:s.center,heading:s.yaw)
    }

    private mutating func deliver(_ s: PlaySpace) -> Excursion {
        let u = s.unit
        let leaf = kind == .leaf
        let style = s.style
        let facing = side*0.94
        let carrying = s.center+V2(1.41*sin(s.yaw),0.21-0.51*cos(s.yaw))*u
        if atSpot > 0 || s.distance(seat) < 0.18 { atSpot += s.dt }
        let t = atSpot
        var path = s.walk(to:seat,speed:6.8*style.pace,facing:facing)
        let dropped = smooth(0.12,0.58,t)
        let point = carrying+(mark-carrying)*dropped+V2(0,0.12*sin(.pi*dropped))*u
        var item = WorldActor(kind:leaf ? .leaf : .fish,position:point,facing:side,
                              reveal:smooth(0,0.42,age),progress:0,phase:age,scale:u*0.79)
        art.side = -side
        art.chew = (1-dropped)*0.22
        if t > 0 {
            path = Excursion(goal:seat,heading:facing,rest:min(2.95,1.76+t))
            if touchedAt == nil && t > 0.64 && t < 4.32,
               s.sweep(at:mark,radius:0.84,minimum:0.74) != nil {
                responded = true
                touchedAt = t
                cue = leaf ? .rustle : .purr
            }
            let wait = window(t,0.52,0.84,3.61,4.31)
            face.eye.x = wait*side*0.55
            face.head = wait*side*(0.17+0.12*sin(t*3.6))
            face.ear.x = 0.28*wait
            art.performance.alert = wait*0.63
            let after = t-(touchedAt ?? 4.32)
            if after > 0 {
                if leaf {
                    // Give it back? On second thought she wants it herself.
                    let fly = smooth(0,0.7,after)
                    item.position += V2(side*(-0.76*fly),0.83*sin(fly * .pi))*u
                    item.phase += 4*fly
                    art.performance.bat = window(after,0,0.14,0.22,0.51)
                    art.sniff = window(after,0.6,0.96,1.44,1.79)
                } else if responded {
                    art.rub = window(after,0.16,0.56,1.07,1.61)
                    face.tip = 0.48*art.rub
                    art.performance.content = art.rub
                } else {
                    art.eat(after)
                    art.sniff *= window(after,0,0.35,1.31,1.63)
                    art.chew *= window(after,0.15,0.43,1.25,1.64)
                    if after >= 0.53 && after-s.dt < 0.53 { cue = .munch }
                }
                item.reveal *= 1-smooth(leaf ? 1.43 : 0.53,leaf ? 1.91 : 1.26,after)
                finished = after > 2.03
            }
        }
        if age > 14 { item.reveal *= 1-smooth(14,14.65,age) }
        finished = finished || age > 14.72
        primary = item
        return path
    }

    private mutating func bask(_ s: PlaySpace, hour: Int) -> Excursion {
        // A static translucent layer is moved by the host, never repainted
        // every tick. Two short relocations, with time for sleep in between.
        let u = s.unit
        let progress = sat(age/sunDuration)
        let spot = s.safe(origin+V2(3.22*side,0.63)*u*progress)
        var show = window(age,0,1.62,sunDuration-2.48,sunDuration)
        if sunFade == nil && ((hour != startHour && !(9...17).contains(hour)) || simd_distance(spot,s.mouse) < 2.86*u) {
            sunFade = (age,primary?.reveal ?? 0)
        }
        if let fade = sunFade {
            show = min(show,fade.light*(1-smooth(0,1.24,age-fade.start)))
            if age-fade.start >= 1.24 { finished = true }
        }
        primary = WorldActor(kind:.sunshine,position:spot-V2(0,0.78)*u,reveal:show,scale:u*1.36)
        if sunFade == nil && simd_distance(seat,spot) > 1.22*u && age < sunDuration-4 {
            seat = spot
            shifts += 1
            atSpot = -0.88
        }
        if atSpot < 0 { atSpot = min(0,atSpot+s.dt) }
        else if s.distance(seat) < 0.17 { atSpot += s.dt }
        let drowsy = atSpot < 0 ? smooth(-0.89,-0.19,-0.89-atSpot) : smooth(0,1.28,atSpot)
        let nap = drowsy*show
        art.loaf = nap
        art.performance.content = nap
        face.nod = 0.153*nap
        face.peek = shifts > 0 && atSpot < 0 ? 0.52*side*nap : 0
        face.ear.y = 0.23*window(atSpot,-0.85,-0.65,-0.42,-0.22)
        resting = nap > 0.91
        finished = finished || age > sunDuration
        if atSpot < 0 { return Excursion(goal:s.center,heading:s.yaw,rest:2.9) }
        var path = s.walk(to:seat,speed:shifts == 0 ? 5.5 : 1.65,facing:side*0.67)
        if atSpot > 0 { path.rest = 2.89 }
        return path
    }

    private mutating func greet(_ s: PlaySpace) -> Excursion {
        let shy = s.nature == .shy || s.nature == .reserved
        let t = age-(shy ? 1.66 : 0.42)
        if t < 0 {
            face.ear.y = 0.39*window(age,0,0.28,1.34,1.63)
            face.head = side*0.41*smooth(0.32,1.11,age)
            return Excursion(goal:s.center,heading:shy ? -side*1.87 : s.yaw,rest:2.82)
        }
        if atSpot > 0 || s.distance(seat) < 0.18 { atSpot += s.dt }
        art.side = side
        let rub = window(atSpot,0.08,0.42,1.16,1.77)
        art.rub = (shy ? 0.32 : 0.87)*rub
        art.performance.content = rub
        face.tip = side*0.32*rub
        finished = atSpot > 2 || t > 7.5
        return s.walk(to:seat,speed:6*s.style.pace,facing:side*0.42)
    }

    // The body and paws finish the same pose while the ball starts moving.
    // Re-evaluate the contact frame, so a sweep in either direction can
    // interrupt even the middle of a reach without dropping the paw.
    private mutating func boxPose(at t: Float, inside: Float, weight: Float) {
        let wobble = window(t,1.99,2.34,2.87,3.33)
        let focus = window(t,0.48,0.98,1.68,2.08)+window(t,3.12,3.55,4.15,4.77)
        let first = window(t,0.85,1.23,1.36,1.87)
        let reach = window(t,3.17,3.75,3.84,4.44)
        let doze = window(t,4.18,4.71,5.12,5.72)
        art.performance.hide = inside*weight
        art.performance.focused = lerp(art.performance.focused,focus,weight)
        art.performance.content = doze*weight
        face.paw = side*(first-reach)*weight
        face.reach = (first+0.72*reach)*weight
        face.tip = 0.41*wobble*cos(15*t)*weight
        face.head = -side*0.42*window(t,2.58,2.91,3.32,3.75)*weight
        face.nod = 0.29*doze*weight
    }

    private mutating func ambush(_ s: PlaySpace) -> Excursion {
        let t = touchedAt ?? age
        let inside = window(t,0.27,0.98,4.72,5.62)
        let reveal = window(t,0,0.31,5.72,6.21)
        art.performance.external = true
        if var game = fetch, let touchedAt {
            let exit = age-touchedAt
            let path = game.advance(s,art:&art,face:&face)
            secondary = game.actor
            if exit < 0.32 {
                boxPose(at:t,inside:inside,weight:1-smooth(0,0.32,exit))
            }
            art.performance.leap = window(exit,0.075,0.34,0.36,0.68)
            primary?.progress = inside*(1-smooth(0,0.41,exit))
            primary?.reveal = reveal*(1-smooth(0.35,0.84,exit))
            if exit > 0.84 { primary = nil }
            cue = game.cue
            finished = game.finished
            resting = game.stage == .curl
            fetch = game
            return path
        }
        let u = s.unit
        let shake = 0.087*window(t,1.99,2.34,2.87,3.33)*sin(t*26)
        let roll = smooth(0.17,1.84,t)
        let out = smooth(3.15,4.74,t)
        let x = side*(4.28*(1-roll)-1.76*out)
        let point = origin+V2(x,0.21*sin(.pi*out))*u
        primary = WorldActor(kind:.box,position:origin+V2(shake*u,0),reveal:reveal,progress:inside,scale:u)
        secondary = WorldActor(kind:.yarn,position:point,facing:-side,
                               reveal:reveal*(1-window(t,1.37,1.89,3.17,3.68)),phase:x/0.61,scale:u*0.83)
        art.side = side
        boxPose(at:t,inside:inside,weight:1)
        if t >= 1.62 && t-s.dt < 1.62 { cue = .rustle }
        // The thread vanishes, then moves at the opposite corner. A hand
        // can save the same ball before it goes in or as it rolls out.
        if let ball = secondary, ball.reveal > 0.77, t < 5.42,
           let dir = s.sweep(at:ball.position,radius:0.73,minimum:2.4) {
            var game = FetchGame(paper:false,space:s,ball:ball)
            game.rescue(s,direction:dir)
            fetch = game
            touchedAt = age
            responded = true
            cue = .toy
        }
        resting = art.performance.content > 0.5
        finished = t > 6.26
        return Excursion(goal:s.center,heading:side*0.26,rest:2.89,look:side*(0.52-roll*0.88))
    }
}
