import Foundation
import simd

// The native hosts store one word per appearance. No pointer positions,
// typed content, window titles, AI data, or changes to share codes.
struct LifeNote: Equatable {
    static func storageKey(_ identity: String) -> String { "Life1-"+identity }
    var toy: Invitation?
    var corner = 0      // bottom left/right, top left/right, or unknown
    var yarn = false
    var lastHour = 0    // UTC, rounded down

    init() {}
    init(word: UInt32) {
        guard word >> 29 == 2, word & 0xc0 == 0, (word >> 2) & 7 <= 4 else { return }
        toy = Invitation(rawValue:Int(word & 3))
        corner = Int((word >> 2) & 7)
        yarn = word & 32 != 0
        lastHour = Int((word >> 8) & 0x1fffff)
    }
    var word: UInt32 {
        let stamp = UInt32(max(0,min(0x1fffff,lastHour)))
        return 0x40000000 | stamp << 8 | UInt32(corner << 2) | (yarn ? 32 : 0) | UInt32(toy?.rawValue ?? 0)
    }
}

struct CatDay {
    struct Pending {
        let kind: Everyday
        let manual: Bool
    }
    struct Intent {
        let kind: Everyday
        var ball: WorldActor?
        let bounds: V4
        let unit: Float
        var expires: Float
        let manual: Bool
        var working: Bool
        var age: Float = 0
    }
    private var identity = ""
    private(set) var note = LifeNote()
    private(set) var scene: DailyScene?
    private(set) var pending: Pending?
    private(set) var intent: Intent?
    private var random: ActivityRandom
    private var automaticAt: Float
    private var recallUntil: Float = -1
    private var readyAt: Float = 0
    private var activeRequest = false
    private var resumed = false
    private var activeBounds = V4.zero
    private var activeUnit: Float = 0
    private var previous: Everyday?
    private var previousToy: Invitation?
    private var lastPlay: Float = -2000
    private var repeatToy: Everyday?
    private var repeatAt: Float = .infinity
    private var sleepAt: Float?
    private var sunAfter: Float = 0
    private var choice = 0
    var occupied: Bool { scene != nil || pending != nil }
    var visible: WorldActor? { scene?.primary }
    var parked: WorldActor? { intent?.ball }
    init(seed: UInt64) {
        random = ActivityRandom(seed:seed ^ 0x7ebd341a)
        automaticAt = random.next(24,48)
    }

    mutating func restore(_ raw: UInt32, for id: String, stamp: Int, now: Float) {
        guard id != identity else { return }
        // A menu click can arrive before the first host clock tick.
        // Preserve only that initial invitation, never another cat's plan.
        let firstRequest = identity.isEmpty && pending?.manual == true ? pending : nil
        self = CatDay(seed:random.seed)
        identity = id
        note = LifeNote(word:raw)
        let gap = stamp-note.lastHour
        automaticAt += now
        if let firstRequest {
            pending = firstRequest
        } else if note.lastHour > 0 && gap >= 4 && gap <= 24*14 {
            pending = Pending(kind:note.yarn && gap <= 72 ? .cuddle : .greet,manual:false)
            readyAt = now+1.25
        }
        if gap < 0 || gap > 72 { note.yarn = false }
        note.lastHour = stamp
    }

    mutating func updateClock(_ stamp: Int) {
        if stamp > 0 { note.lastHour = stamp }
    }

    mutating func rest(at now: Float, center: V2, bounds: V4, asleep: Bool) {
        guard asleep else { sleepAt = nil; return }
        if sleepAt == nil { sleepAt = now }
        if now-(sleepAt ?? now) > 6 {
            note.corner = (center.x < (bounds.x+bounds.z)/2 ? 1 : 2) + (center.y > (bounds.y+bounds.w)/2 ? 2 : 0)
        }
    }

    mutating func played(_ toy: Invitation, now: Float) {
        if previousToy == toy && now-lastPlay < 1.5 { return }
        if previousToy == toy && now-lastPlay < 1800 {
            repeatToy = Everyday(toy)
            repeatAt = now+random.next(28,65)
        }
        previousToy = toy
        note.toy = toy
        note.yarn = toy == .pass
        lastPlay = now
    }

    mutating func request(_ toy: Invitation, now: Float) {
        cancel(now:now)
        pending = Pending(kind:Everyday(toy),manual:true)
        readyAt = now
    }

    mutating func cancel(now: Float) {
        pending = nil
        activeRequest = false
        scene = nil
        intent = nil
        repeatToy = nil
        // Changing activity or covering the eyes ends the request, not
        // the shared experience. A different toy or a reunion consumes it.
        recallUntil = now+15
    }

    mutating func relocate(now: Float) {
        if scene != nil || intent != nil {
            scene = nil
            intent = nil
            automaticAt = now+random.next(34,90)
        }
    }

    // Keep a single goal, not a stack of every interruption. A working
    // status can hold the toy until the job ends, with an absolute cap.
    mutating func interrupt(now: Float, work: Bool, ball: WorldActor? = nil, bounds: V4? = nil,
                            manual: Bool = false) {
        // Repeated bursts of typing must not keep restarting the same
        // invitation. One recovery belongs to the original episode.
        if !resumed, let game = scene?.resumable {
            intent = Intent(kind:game.kind,ball:game.ball,bounds:activeBounds,unit:activeUnit,
                            expires:now+(work ? 1800 : 22),manual:activeRequest,working:work)
        } else if let ball, ball.kind == .yarn, ball.reveal > 0.55, let bounds {
            intent = Intent(kind:.yarn,ball:ball,bounds:bounds,unit:ball.scale,
                            expires:now+(work ? 1800 : 22),manual:manual,working:work)
        }
        if work, var held = intent, !held.working, held.expires > now {
            // A short interruption can lead straight into a long job.
            // Count the time already spent away against the same cap.
            held.working = true
            held.expires = now+max(0,1800-held.age)
            intent = held
        }
        if scene != nil && resumed { automaticAt = max(automaticAt,now+35) }
        scene = nil
        activeRequest = false
        readyAt = now+1.23
        automaticAt = max(automaticAt,now+19)
    }

    // The gait solver caps long frames. A suspended plan still ages in real time.
    mutating func skip(_ seconds: Float) {
        intent?.expires -= seconds
        intent?.age += seconds
    }

    mutating func afterWork(now: Float, busy: Bool, bounds: V4, unit: Float,
                            dt: Float = 0, mouse: V2? = nil, caret: V2? = nil) {
        guard var held = intent else { return }
        if held.expires <= now || held.bounds != bounds || held.unit != unit {
            intent = nil
            return
        }
        if held.working && !busy {
            held.expires = min(now+20,held.expires)
            held.working = false
            readyAt = now+0.82
        }
        held.age += dt
        // Keep the exact resting place and yarn rotation. Clear the writing
        // area quickly, and let a long-running job recede into the background.
        if var item = held.ball {
            let hand = mouse.map { simd_distance(item.position,$0)/unit } ?? .infinity
            let text = caret.map { simd_distance(item.position,$0)/unit } ?? .infinity
            let idleAlpha = lerp(0.52,0.22,smooth(8,17,held.age))
            let alpha = idleAlpha * smooth(0.76,1.53,min(hand,text-0.46))
            item.opacity = lerp(item.opacity,alpha,damp(alpha < item.opacity ? 18 : 6,dt))
            if abs(item.opacity-alpha) < 0.001 { item.opacity = alpha }
            item.reveal = lerp(item.reveal,1,damp(10,dt))
            item.velocity = .zero
            held.ball = item
        }
        intent = held
    }

    private mutating func choose(at now: Float, hour: Int, space: PlaySpace) -> Everyday {
        choice += 1
        if choice == 1 {
            if let toy = note.toy { return Everyday(toy) }
            return space.nature == .sleepy ? .yarn : .statue
        }
        if hour >= 9 && hour < 17 && now > sunAfter && previous != .sun && random.next(0,1) < 0.21 {
            sunAfter = now+1200
            return .sun
        }
        var ideas: [Everyday] = [.yarn,.statue,.paper,.leaf,.gift,.boxBall]
        switch space.nature {
        case .close: ideas += [.gift,.yarn]
        case .playful: ideas += [.paper,.statue]
        case .shy: ideas += [.boxBall,.leaf]
        case .sleepy: ideas += [.yarn,.boxBall]
        case .curious: ideas += [.statue,.leaf]
        case .reserved: ideas += [.gift,.boxBall]
        }
        ideas.removeAll { $0 == previous }
        return ideas[min(ideas.count-1,Int(random.next(0,Float(ideas.count))))]
    }

    mutating func advance(_ s: PlaySpace, now: Float, hour: Int, bounds: V4, canStart: Bool,
                          canPlay: Bool, automatic: Bool, yielding: Bool) -> Excursion? {
        if scene != nil && (activeBounds != bounds || activeUnit != s.unit) { relocate(now:now) }
        if yielding || (!canPlay && !activeRequest) {
            if scene != nil { interrupt(now:now,work:false) }
            if !canPlay {
                if pending?.manual == false { pending = nil }
                if intent?.manual == false { intent = nil }
            }
            if yielding { return nil }
        }
        if scene == nil && canStart && now >= readyAt {
            var play = pending
            var recovering = false
            var ball: WorldActor?
            if play == nil, let plan = intent, !plan.working {
                play = Pending(kind:plan.kind,manual:plan.manual)
                ball = plan.ball
                recovering = true
                intent = nil
            }
            if play == nil && canPlay && automatic && now > recallUntil {
                if let repeatToy, now > repeatAt {
                    if now-lastPlay < 1800 { play = Pending(kind:repeatToy,manual:false) }
                    self.repeatToy = nil
                }
                if play == nil && now >= automaticAt {
                    play = Pending(kind:choose(at:now,hour:hour,space:s),manual:false)
                }
            }
            if let play, canPlay || play.manual {
                activeRequest = play.manual
                resumed = recovering
                activeBounds = bounds
                activeUnit = s.unit
                scene = DailyScene(play.kind,space:s,hour:hour,ball:ball,corner:note.corner,
                                   demonstrate:!play.manual && !recovering)
                previous = play.kind
                pending = nil
                automaticAt = now+random.next(78,153)
            }
        }
        guard var story = scene else { return nil }
        let alreadyPlayed = story.responded
        let path = story.advance(s,hour:hour)
        if (!alreadyPlayed && story.responded && !activeRequest) || (story.age <= s.dt && activeRequest && !resumed) {
            switch story.kind {
            case .paper: played(.paper,now:now)
            case .statue: played(.statue,now:now)
            case .yarn,.boxBall: played(.pass,now:now)
            default: break
            }
        }
        if story.kind == .cuddle && (story.finished || story.age > 0.8) { note.yarn = false }
        scene = story.finished ? nil : story
        if story.finished {
            activeRequest = false
            readyAt = now+2.2
            automaticAt = max(automaticAt,now+35)
        }
        return path
    }
}
