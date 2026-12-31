import Foundation
import simd

struct ActivityRandom {
    var seed: UInt64
    mutating func next(_ a: Float, _ b: Float) -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return lerp(a,b,Float(seed >> 40) / 16777216)
    }

    // 保留候选顺序和随机数消耗。中性权重为 1，同一种子仍取原来的下标。
    mutating func pick<T>(_ choices: [T], weight: (T) -> Float) -> T {
        let weights = choices.map(weight)
        var draw = next(0,weights.reduce(0,+))
        for (choice,w) in zip(choices,weights) {
            if draw < w { return choice }
            draw -= w
        }
        return choices[choices.count-1]
    }
}

enum Pastime: Int, CaseIterable {
    case aside, nap, wander, keyboard, wash, loaf, nuzzle, hunt, puff
    case caress, knead, belly, beg, chase, yarn, box, edge, perch, shake, scratch, tail, blep, sneeze
    case pray, hiss, meal, drink, litter, fish
    case yawn, birdWatch, flutter, birdHunt
    case sploot, lounge, tailTuck

    var name: String {
        ["让路","小睡","散步","跟打","洗脸","揣手","蹭蹭","扑星","老吴",
         "摸头","踩奶","翻肚皮","求抱抱","追扑","毛线球","纸箱","探头","窗边","甩毛","挠耳朵","追尾巴","吐舌头","喷嚏","拜托啦","哈气","开饭","喝水","猫砂盆","玩具鱼","打哈欠","窗边观鸟","蝴蝶落鼻尖","潜行扑鸟","板鸭趴","窗沿贵妃躺","受惊夹尾"][rawValue]
    }
    var standing: Bool {
        switch self {
        case .nuzzle,.puff,.chase,.yarn,.shake,.tail,.edge,.hiss,.meal,.drink,.litter,.fish,.birdHunt,.sploot: return true
        default: return false
        }
    }
    var duration: Float {
        switch self {
        case .puff: return 4.55
        case .wash: return 4.46
        case .loaf: return 12.5
        case .hunt: return 3.25
        case .nuzzle: return 2.29
        case .wander: return 2.05
        case .keyboard: return 48
        case .nap: return 0.45
        case .aside: return 2.1
        case .caress: return 3.66
        case .knead: return 4.25
        case .belly: return 5.2
        case .beg: return 2.8
        case .pray: return 3.72
        case .hiss: return 2.24
        case .chase: return 2.45
        case .yarn: return 5.8
        case .box: return 6.4
        case .edge: return 4.8
        case .perch: return 10
        case .shake: return 1.86
        case .scratch: return 3
        case .tail: return 3.8
        case .blep: return 2.7
        case .sneeze: return 1.85
        case .meal, .drink: return groomingStart + Pastime.wash.duration
        case .litter: return 5.6
        case .fish: return 4.46
        case .yawn: return 2.74
        case .birdWatch,.flutter: return 6.48
        case .birdHunt: return BirdHunt.duration
        case .sploot: return 6.35
        case .lounge: return 6.54
        case .tailTuck: return 3.16
        }
    }
    // Give the head time to clear the rim before raising the washing paw.
    var groomingStart: Float { self == .meal ? 4.98 : 4.75 }
    static let finds: [Pastime] = [.box,.fish,.yarn,.meal,.drink,.litter,.birdHunt]
    // Keep the most requested games one click away. The Windows build
    // exports these same entries so new actions never rely on hand-coded IDs.
    static let menu: [(title: String, entries: [Pastime])] = [
        ("", [.puff,.perch,.yarn,.box]),
        ("贴贴与撒娇", [.caress,.nuzzle,.knead,.belly,.beg,.pray]),
        ("玩耍与探索", [.birdHunt,.birdWatch,.flutter,.chase,.fish,.wander,.edge,.hunt,.tail]),
        ("吃喝与休息", [.meal,.drink,.litter,.wash,.loaf,.yawn,.sploot,.lounge]),
        ("小表情", [.hiss,.blep,.scratch,.sneeze,.shake,.tailTuck])
    ]
    static let toys = menu.flatMap { $0.entries }
}

struct Excursion {
    var goal: V2
    var heading: Float
    var pace: Float = 0
    var rest: Float = 0
    var look: Float = 0
    var backing = false
    var atEdge = false
    var ledgeAnchor: V2?
    var racing = false
}

// The cat can borrow the locomotion system without turning a pretend mouse
// into motion events. Only a settled, unoccupied follower may start a trip.
struct Companion {
    private enum Stage { case notice, travel, sniff, turn, play, finish, dismount, stay, home }
    private var stage = Stage.notice
    private var age: Float = 0
    private var random: ActivityRandom
    private var tour: Exploration
    private var outingPace: Float?
    private var runBreak: RunBreak
    private var restAttention: Float = 0
    private var discovery: DesktopFind?
    var day: CatDay?
    var inStory: Bool { day?.occupied == true }
    private var affection = Affection()
    private var wildlife: WorldActor?
    private var wand: PlayWand?
    private var nextLure: Lure?
    var tugging: Bool { wand?.tugging == true }
    var currentLure: Lure? { nextLure ?? wand?.kind }
    mutating func lure(_ kind: Lure?) {
        guard let kind else {
            nextLure = nil
            wand?.end()
            return
        }
        // An explicit menu selection supersedes the previous typing streak.
        // A new keystroke still withdraws the toy, even before it appears.
        if typing { endInput() }
        offered = nil
        requested = nil
        pendingVisit = false
        if busy { recalled = true }
        if wand != nil {
            nextLure = kind
            wand?.end()
        } else { wand = PlayWand(kind) }
    }
    private(set) var temper = Temper()
    private var nature = Temperament.curious
    mutating func petWhileAsleep() { temper.notice(.stroke,nature:nature) }
    func acceptsBrush(at now: Float) -> Bool {
        !typing && !working && !recalled && requested == nil && now-lastKey > 0.78
    }
    private var sprint: LitterRun?
    private var offered: Pastime?
    var ambushCount: Int { discovery?.strikesFromBox ?? 0 }
    var rallyCount: Int { discovery?.passes ?? 0 }
    var worldActor: WorldActor? { day?.visible ?? discovery?.actor ?? wildlife ?? wand?.actor }
    var extraActor: WorldActor? { day?.scene?.secondary ?? day?.parked }
    mutating func cancelStory(at now: Float) {
        // In roam mode the resting guide can reuse the last activity.
        // Never carry a withdrawn story's pose into that guide.
        if day?.scene != nil { art = ActivityPose() }
        day?.cancel(now:now)
    }

    mutating func putToysAway(at now: Float) {
        lure(nil)
        guard let game = day?.scene?.kind ?? day?.pending?.kind ?? day?.intent?.kind else { return }
        switch game {
        case .statue,.yarn,.paper,.boxBall,.cuddle: cancelStory(at:now)
        case .gift,.leaf,.sun,.greet: break
        }
    }

    mutating func retirePlay() {
        lure(nil)
        summoned = false
        pendingVisit = false
        offered = nil
        requested = nil
        if busy { recalled = true }
    }
    // An isolated key can turn an ear. Only an actual typing streak
    // needs the desktop and pauses the other cat.
    var readyForVisit: Bool { !busy && currentLure == nil && !typing }

    mutating func together(_ toy: Invitation, now: Float) {
        retirePlay()
        if day?.scene != nil { art = ActivityPose() }
        day?.request(toy,now:now)
    }
    private var nextGame: Float
    private var gamesSinceFind = 0
    private var mayVisitBar = true
    private var nextTrick: Float = 0
    private var nextPuff: Float = 0
    private var skippedPuff = 0, skippedWalk = 0
    private var requested: Pastime?
    private var isRequest = false
    private var mode = Company.follow
    private var quietRest: QuietRest
    private(set) var roamSleep: RoamSleep
    private var visitUntil: Float = -1
    private var bubbleMode = Bubbles.hearts
    private var returnSpot = RestSpot.classic(-0.67)
    private var summoned = false
    private var pendingVisit = false
    var visiting: Bool { summoned || pendingVisit }
    var detached: Bool { mode != .follow && !visiting }
    var readyForGesture: Bool { !busy && !inStory && wand == nil && requested == nil && !typing && !pendingVisit }
    func needsWindow(at now: Float, automatic: Bool) -> Bool {
        if requested == .perch || requested == .lounge { return true }
        if action == .perch { return stage != .finish && stage != .dismount && stage != .home }
        return automatic && roamSleep.started == nil && !busy && !typing && !summoned && now >= nextGame-0.65
    }
    private var lastGame: Pastime?
    private var lastTrick: Pastime?
    private var energy: Float = 0.67
    private var lastKey: Float = -99
    private var previousKey: Float = -99
    private static let moveDelay: Float = 0.64
    private var blockedFor: Float = 0
    private var boardTime: Float = 0
    private var night = NightTyping()
    private var typing = false
    private var working = false
    private var workPoint: V2?
    private var startMouse = V2.zero
    private var destination = V2.zero
    private var trailEnd: V2?
    private var zoomReturn: V2?
    private var context = DesktopContext()
    private var screen = V4.zero
    private var ledge: DesktopContext.Ledge?
    private var visit = WindowVisit()
    private var lastVisit: Pastime?
    var ledgeActivity: Pastime? { action == .perch ? visit.activity : nil }
    private var launchPoint = V2.zero
    private var landing = V2.zero
    private(set) var invited = false
    private var walkBack = false
    private var fromSeat = false
    private var keptSeat = false
    private var side: Float = 1
    private var finalYaw: Float = 0
    private var tailRepertoire: TailRepertoire
    private var playAge: Float = 0
    // On interruption, skip the playful wind-up but keep the same launch,
    // airborne arc and landing. The pose and root must use the same clock.
    private var stepOffAge: Float { recalled ? min(age*3,age+0.48) : age }
    private var attendedUntil: Float = 0
    private var recalled = false
    private(set) var action: Pastime?
    private(set) var art = ActivityPose()
    private(set) var opacity: Float = 1
    private(set) var ignoreWheelUntil: Float = 0
    var busy: Bool { action != nil }
    private(set) var yieldingTail = false

    func dress(_ pose: inout Pose, cue: inout Cue?, options: Options) {
        pose.eating = 0
        pose.boxDepth = 0
        if !working && !typing { temper.express(&pose) }
        discovery?.pose(&pose,options:options)
        if let sound = discovery?.cue { cue = sound }
        if live && action == .keyboard && stage == .play { night.express(&pose) }
        if let story = day?.scene {
            pose.expression = story.face
            if story.kind == .boxBall { pose.boxDepth = story.primary?.progress ?? 0 }
            if let sound = story.cue { cue = sound }
        }
    }
    var wantsKeys: Bool { action == .keyboard && stage == .play && art.keyboard.reveal > 0.84 && !night.resting }
    var resting: Bool { stage == .stay && busy }

    private let live: Bool
    init(seed: UInt64, live: Bool = false) {
        self.live = live
        tailRepertoire = TailRepertoire(seed:seed)
        if live { day = CatDay(seed:seed) }
        random = ActivityRandom(seed:seed)
        tour = Exploration(seed:seed)
        runBreak = RunBreak(seed:seed)
        quietRest = QuietRest(seed:seed)
        roamSleep = RoamSleep(seed:seed)
        nextGame = 0
        nextGame = random.next(48,94)
    }

    // Prefer invitations, typing and already planned outings to a bar visit.
    mutating func wantsTopVisit(now: Float, idle: Float) -> Bool {
        roamSleep.started == nil && mayVisitBar && readyForGesture && !invited && !summoned && now-lastKey > 2.7 && idle > 3.4 && now >= nextGame &&
            now < min(tour.findAt,tour.visitAt) && (mode == .follow || (mode == .roam && tour.trips > 0)) &&
            random.next(0,1) >= (mode == .roam ? 0.88 : 0.5)
    }

    mutating func endRoamSleep(at now: Float) {
        guard let start = roamSleep.started else { return }
        // Keep the time left on each plan. Don't fire a backlog of objects,
        // visits and games the instant the paws come back down.
        let pause = now - start
        tour.resume(after:pause)
        nextGame += pause
        roamSleep.reset(at:now)
    }

    mutating func afterChaseBreak(at now: Float) {
        ignoreWheelUntil = now+0.42
        nextGame = max(nextGame,now+6.5)
    }

    mutating func deferAfterTopVisit(at now: Float) {
        mayVisitBar = false
        nextGame = now + (mode == .follow ? random.next(52,81) : tour.rest(mode,sleep:10,afterTrip:true))
    }

    private mutating func pick(_ choices: [Pastime], excluding last: Pastime?, affection: Float = 0.5) -> Pastime {
        let pool = choices.filter { $0 != last }
        if affection == 0.5 { return pool[Int(random.next(0,Float(pool.count)))] }
        return random.pick(pool) { game in
            game == .nuzzle ? 1 + (affection-0.5)*(affection > 0.5 ? 6 : 1.8) : 1
        }
    }

    private mutating func typingChoice(at now: Float) -> Pastime {
        if invited { return .keyboard }
        if mode == .quiet || now < nextTrick { return .aside }
        return pick([.keyboard,.keyboard,.aside,.nap,.wander],excluding:lastTrick)
    }

    mutating func key(at now: Float, caret: V2?, glyph: UInt8 = 0, shifted: Bool = false) {
        lure(nil)
        // Sliding window over the last three beats, without storing keys.
        if now - previousKey <= 1.24 { typing = true }
        previousKey = lastKey
        workPoint = caret
        lastKey = now
        if wantsKeys {
            let identified = bubbleMode == .letters
            art.keyboard.tap(identified ? glyph : 0,shifted:identified && shifted,showBubble:bubbleMode != .off)
        }
    }

    mutating func endInput() {
        night.stop()
        workPoint = nil
        previousKey = -99
        blockedFor = 0
        typing = false
        lastKey = -99
    }

    mutating func hideLetters() { art.keyboard.anonymize() }
    mutating func protectInput() {
        requested = nil
        nextLure = nil
        wand?.end(immediate:true)
        endInput()
        art.keyboard.clearBubbles()
        if busy { recalled = true }
    }

    mutating func pointerRequest(at now: Float) {
        if resting && now - lastKey > 2.7 && !detached { recalled = true }
    }

    mutating func invite(_ yes: Bool) { invited = yes }

    mutating func recall() {
        lure(nil)
        requested = nil
        offered = nil
        temper.notice(.greeting,nature:nature)
        pendingVisit = true
        if busy { recalled = true }
    }

    mutating func request(_ kind: Pastime) {
        lure(nil)
        guard kind != .keyboard && kind != .aside && kind != .nap else { return }
        if action == .perch, !recalled, stage != .finish, stage != .dismount, stage != .home,
           WindowVisit.games.contains(kind), kind != .lounge || ledge?.canLounge == true {
            visit.request(kind,at:playAge)
            lastVisit=kind
            return
        }
        offered = nil
        requested = kind
        pendingVisit = false
        if busy { recalled = true }
    }

    // 传话时优先选光标同侧的空位，避免跨过正在编辑的文字或指针。
    var deliveryCaret: V2? { workPoint }

    mutating func startDelivery(at now: Float, work: Bool = false) {
        let caret = workPoint
        let toy = discovery?.actor
        let finish = live && action == .tail && playAge > 0 && (stage == .play || stage == .finish)
        let elapsed = stage == .finish ? age : 0
        day?.interrupt(now:now,work:work,ball:toy,bounds:screen,manual:isRequest)
        relocate(at:now,keepIntent:true)
        workPoint = caret
        // Release the current spin or chin hold through the ordinary finish.
        // The new status owns the stage immediately, but it cannot teleport
        // a wrapped tail or a planted paw. Repeated updates keep the clock.
        if finish {
            yieldingTail = true
            action = .tail
            recalled = true
            enter(.finish)
            age = elapsed
        }
    }

    static func deliveryGuide(_ delivery: inout Delivery, mouse: V2, caret: V2?, center: V2,
                              bounds b: V4, unit u: Float) -> Excursion {
        let lo = V2(b.x,b.y) + V2(repeating:3.1*u)
        let hi = V2(b.z,b.w) - V2(repeating:3.1*u)
        func clearance(_ p: V2) -> Float {
            min(simd_distance(p,mouse),caret.map { simd_distance(p,$0) } ?? .infinity)
        }
        if delivery.destination.map(clearance) ?? 0 < 2.8*u {
            let preferred: Float
            switch delivery.side {
            case "left": preferred = -1
            case "right": preferred = 1
            default: preferred = center.x < mouse.x ? -1 : 1
            }
            let origin = delivery.side == "notch" ? V2((b.x+b.z)/2,hi.y) : mouse
            let offsets = [V2(4,1),V2(4,-2),V2(-4,1),V2(-4,-2),V2(0,4),V2(0,-4)]
            let spots = offsets.map { simd_clamp(origin + $0*V2(preferred,1)*u,lo,hi) }
            delivery.destination = spots.first { clearance($0) >= 3.25*u } ??
                spots.max { clearance($0) < clearance($1) }
        }
        var goal = delivery.destination ?? center
        // 跨到指针对侧时，从垂直于行进方向的一旁绕过去。
        let path = goal-center
        let length = simd_length(path)
        if length > 0.1*u {
            let heading = path/length
            for point in [mouse,caret].compactMap({ $0 }) {
                let along = simd_dot(point-center,heading)
                guard along > 0 && along < length else { continue }
                let normal = V2(-heading.y,heading.x)
                let distance = simd_dot(center-point,normal)
                if abs(distance) < 2.1*u {
                    let offset = normal * (distance < 0 ? -3.2 : 3.2)*u
                    goal = simd_clamp(point+offset,lo,hi)
                    if simd_distance(goal,point) < 2.5*u { goal = simd_clamp(point-offset,lo,hi) }
                    break
                }
            }
        }
        let delta = goal-center
        let distance = simd_length(delta)/u
        if distance < 0.1 {
            return Excursion(goal:goal,heading:goal.x < mouse.x ? 0.38 : -0.38,rest:2.6)
        }
        return Excursion(goal:goal,heading:atan2(delta.x,-delta.y/floorProjection),pace:min(20,distance*8))
    }

    mutating func relocate(at now: Float, keepIntent: Bool = false) {
        if !keepIntent { day?.relocate(now:now) }
        // Keep timers, invitations and cooldowns when switching Spaces.
        endRoamSleep(at:now)
        runBreak.cancel()
        yieldingTail = false
        action = nil
        // Discard in-flight toy coordinates, but keep the last unplayed
        // menu choice through initial placement, landing or a reminder.
        wand = (nextLure ?? wand?.pending).map(PlayWand.init)
        nextLure = nil
        wildlife = nil
        recalled = false
        working = false
        art = ActivityPose()
        opacity = 1
        endInput()
        quietRest.reset()
        offered = nil
        discovery = nil
        sprint = nil
        enter(.notice)
    }

    var greeting: Bool { sprint?.greeting == true }

    mutating func runAfterLanding(mode: Company) {
        guard readyForGesture && !invited else { return }
        self.mode = mode
        action = .litter
        isRequest = false
        playAge = 0
        enter(.play)
    }

    private mutating func enter(_ next: Stage) {
        stage = next
        age = 0
    }

    // Keep the chosen spot stable across wraps and composition windows.
    // Prefer the open side above the current line, then the opposite corner.
    private func shelter(_ point: V2, from center: V2, low: V2, high: V2, unit: Float) -> V2 {
        // Leave a little room for the next few letters. When the cat is
        // already clear, don't make her cross the document to sit closer.
        let here = simd_clamp(center,low,high)
        let gap = abs(here - point) / unit
        if gap.x >= 4.7 || gap.y >= 3.4 { return here }
        var winner = here
        var score: Float = -.infinity
        for x: Float in [-1,1] {
            for y: Float in [1,-1] {
                let spot = simd_clamp(point + V2(5.7*x,4.12*y)*unit,low,high)
                let diff = abs(spot - point) / unit
                let safety = min(diff.x,4.7) + 2.1*min(diff.y,3.4)
                let rank = safety - 0.21*simd_distance(spot,center)/unit + 0.32*y
                if rank > score { winner = spot; score = rank }
            }
        }
        return winner
    }

    private mutating func begin(_ selection: Pastime, at now: Float, center: V2, mouse: V2,
                        low: V2, high: V2, unit: Float, forTyping: Bool, yaw: Float, seated: Bool) {
        var choice = selection
        ledge = nil
        restAttention = 0
        if choice == .perch || choice == .lounge {
            ledge = context.ledge(near:center,low:low,high:high,unit:unit,allowEditor:now-lastKey>3.6)
            if choice == .lounge {
                // An explicit request can still show the pose on flat ground.
                // Never hang a tail over a text field or an invisible edge.
                if ledge?.canLounge == true { choice = .perch } else { ledge = nil }
            } else if ledge == nil { choice = .edge }
        }
        let movingBoard = action == .keyboard && stage == .finish && choice == .keyboard
        if !movingBoard { boardTime = 0; night.stop() }
        blockedFor = 0
        action = choice
        wildlife = nil
        switch choice {
        case .caress,.nuzzle: temper.notice(.stroke,nature:nature)
        case .chase: temper.notice(.pounce,nature:nature)
        case .puff: temper.notice(.fright,nature:nature)
        case .birdWatch,.flutter,.birdHunt: temper.notice(.notice,nature:nature)
        default: break
        }
        affection = Affection()
        working = forTyping
        startMouse = mouse
        side = center.x > mouse.x ? 1 : -1
        destination = center
        trailEnd = nil
        zoomReturn = nil
        outingPace = nil
        discovery = nil
        sprint = nil
        if forTyping {
            let focus = workPoint ?? mouse
            destination = shelter(focus,from:center,low:low,high:high,unit:unit)
            if choice == .wander {
                let dir: Float = destination.x >= focus.x ? 1 : -1
                destination = simd_clamp(destination + V2(dir * random.next(3.2,6.5),0)*unit,low,high)
            }
        } else if Pastime.finds.contains(choice) {
            let spot = tour.spot(from:center,mouse:mouse,low:low,high:high,unit:unit,rolling:choice == .yarn)
            let surprise = now > nextPuff && choice == .yarn && random.next(0,1) < (mode == .quiet ? 0.36 : 0.68)
            let found = DesktopFind(choice,at:spot,screen:screen,low:low,high:high,unit:unit,surprise:surprise,from:center,live:live)
            discovery = found
            destination = found.approach
            tour.found(mode,at:now)
        } else if choice == .wander && !isRequest && mode != .quiet {
            let path = tour.route(from:center,mouse:mouse,low:low,high:high,unit:unit)
            destination = path.sniff
            trailEnd = path.goal
            outingPace = path.pace
            if live && path.pace > 16 && simd_distance(path.goal,path.sniff) > unit*6 &&
                simd_distance(mouse,path.sniff) > unit*4 && (nature == .playful || tour.trips%4 == 2) {
                // A little burst out and back on the same safe stretch.
                // Both stops still go through the normal brake and turn.
                let delta = path.goal-path.sniff
                trailEnd = path.sniff + delta*(min(8*unit,simd_length(delta))/simd_length(delta))
                zoomReturn = path.sniff
            }
        } else if choice == .wander {
            var dir: Float = random.next(0,1) < 0.5 ? 1 : -1
            if (dir > 0 ? high.x-center.x : center.x-low.x) < unit * 12 { dir = -dir }
            let up: Float = high.y-center.y < 4*unit ? -1 : center.y-low.y < 4*unit ? 1 : random.next(0,1) < 0.5 ? -1 : 1
            // Break up a quiet walk with a stop to sniff, then veer toward
            // the open side. A typing detour never takes this longer route.
            destination = simd_clamp(center + V2(dir*random.next(4.3,7.2),up*random.next(0.7,1.8))*unit,low,high)
            let end = simd_clamp(destination + V2(dir*random.next(3.4,7.2),-up*random.next(1.5,3.6))*unit,low,high)
            if simd_distance(end,destination) > unit*2 { trailEnd = end }
        } else if choice == .nuzzle {
            destination = simd_clamp(mouse + V2(side*0.74,0.62)*unit,low,high)
        } else if choice == .belly {
            // The cheek comes much closer to the pointer than a sitting
            // face. Pick a clear spot once, before lowering the shoulder.
            let cheek = V2(side*1.36,0.64)
            let here = (center-mouse)/unit
            let space = 1.04+PointerSpace.outerRadius(inner:16,unit:unit)/unit
            if simd_distance(here,cheek)<space {
                let back = V2(side*(1.48+space),here.y+0.26)
                let highSpot = V2(here.x,0.76+space)
                let lowSpot = V2(here.x,0.52-space)
                for spot in [back,highSpot,lowSpot] {
                    let end = simd_clamp(mouse+spot*unit,low,high)
                    if simd_distance((end-mouse)/unit,cheek)>=space {
                        destination=end
                        break
                    }
                }
            }
        }
        if choice != .nuzzle && choice != .wash && choice != .hunt && choice != .loaf {
            side = destination.x >= mouse.x ? 1 : -1
        }
        finalYaw = -side*choice.startingHeading
        if choice == .puff { nextPuff = now + 210; skippedPuff = 0 }
        if choice == .chase {
            if (side > 0 ? center.x-low.x : high.x-center.x) < 4*unit { side = -side }
            let forward = V2(-side,0)
            let distance = min(4.72,max(2.34,abs(mouse.x-center.x)/unit-0.87))
            let rise = detached ? 0 : max(-1.12,min(1.12,(mouse.y-center.y)/unit))
            landing = simd_clamp(center+(forward*distance+V2(0,rise))*unit,low,high)
            finalYaw = -side*(1.31+0.49*rise)
        }
        if choice == .edge {
            side = (center.x < (low.x+high.x)/2) ? 1 : -1
            destination = V2(side > 0 ? screen.x : screen.z,center.y)
            finalYaw = side*0.36
        }
        if let ledge {
            var choices = WindowVisit.games + [.nap,.wash,.belly,.pray]
            if now <= nextPuff { choices.removeAll { $0 == .puff } }
            if ledge.canLounge { choices.append(.lounge) }
            else { choices.removeAll { $0 == .lounge } }
            let chosen = selection == .lounge ? .lounge : pick(choices,excluding:lastVisit)
            visit = WindowVisit(chosen)
            lastVisit = chosen
            landing = ledge.from
            destination = simd_clamp(landing - V2(ledge.direction*PlayMotion.reachAcross,PlayMotion.rise)*unit,low,high)
            side = -ledge.direction
            // Aim along the projected floor, not at the future seated pose.
            let rise = landing-destination
            finalYaw = atan2(rise.x,-rise.y/floorProjection)
        }
        if Wildlife.supports(choice) {
            side = center.x > (low.x+high.x)/2 ? 1 : -1
            finalYaw = -side*0.39
        }
        if choice == .tail || choice == .belly { finalYaw = -side*1.12 }
        if choice == .beg || choice == .box { finalYaw = -side*0.22 }
        if choice == .pray || choice == .hiss { finalYaw = -side*0.14 }
        if let discovery {
            side = -discovery.direction
            finalYaw = discovery.yaw
        }
        // A small retreat keeps the eyes on the toy, avoiding two 180° spins.
        let path = destination - center
        let floor = V2(path.x,-path.y/floorProjection)
        let opposite = simd_dot(floor,V2(sin(yaw),cos(yaw))) < -0.65*simd_length(floor)
        walkBack = (forTyping || choice == .belly) && choice != .wander && opposite && simd_length(path)<7.7*unit
        fromSeat = (seated || (choice == .caress && abs(yaw) < 1.36)) && discovery == nil && !forTyping && !choice.standing && choice != .wander && choice != .perch
            && (choice != .belly || simd_length(path)<0.08*unit)
            && (abs(wrap(yaw-finalYaw)) < 0.40 || (choice == .caress && abs(yaw)<1.36))
        if fromSeat { finalYaw = yaw }
        keptSeat = false
        playAge = 0
        recalled = false
        enter(fromSeat ? .play : .notice)
        if movingBoard { return }
        if forTyping {
            if choice == .keyboard { invited = false }
            if now >= nextTrick || choice == .keyboard {
                lastTrick = choice
                nextTrick = now + random.next(65,115)
            }
        } else {
            lastGame = choice
            skippedWalk = choice == .wander || discovery != nil && mode == .roam ? 0 : skippedWalk+1
            if choice != .puff && now > nextPuff { skippedPuff += 1 }
            // Free-mode breaks are timed from landing, not take-off.
            if mode == .follow { nextGame = now + random.next(145,204) }
            if !isRequest {
                mayVisitBar = true
                gamesSinceFind = discovery == nil ? gamesSinceFind+1 : 0
            }
        }
    }

    mutating func guide(_ dt: Float, now: Float, mouse: V2, center: V2, yaw: Float,
                        bounds: V4, options o: Options, idle: Float, safe: Bool,
                        sleeping: Bool, waking: Bool, home: RestSpot = .classic(-0.67),
                        context: DesktopContext = DesktopContext(), canRespond: Bool = true, covering: Bool = false,
                        brush: Brush? = nil, engaged: Bool = false, running: Bool = false) -> Excursion? {
        let u = o.unit
        self.context = context
        screen = bounds
        nature = o.nature
        temper.advance(dt,appearanceIdentity:o.appearanceIdentity,asleep:sleeping)
        wildlife = nil
        let pad = simd_min(V2(o.isLongHair ? 2.96 : 2.4, 2.83)*u,
                           V2(bounds.z-bounds.x,bounds.w-bounds.y)*0.45)
        let lo = V2(bounds.x,bounds.y) + pad
        let hi = V2(bounds.z,bounds.w) - pad
        let habits = o.habits
        if bubbleMode != habits.bubbles {
            art.keyboard.clearBubbles()
            bubbleMode = habits.bubbles
        }
        if mode != habits.mode {
            mode = habits.mode
            quietRest.reset()
            if mode == .roam { roamSleep.reset(at:now,first:true) }
            summoned = false
            visitUntil = -1
            if busy { recalled = true }
            offered = nil
            gamesSinceFind = 0
            mayVisitBar = true
            nextGame = tour.setMode(mode,at:now)
        }
        // Finish any airborne motion safely, then sit where we are. Never
        // walk back towards the password field or start a new game here.
        if !busy, var toy = wand {
            if covering || typing || context.pointer.needsSpace || context.pointer == .drag {
                toy.end(immediate:covering)
                nextLure = nil
            }
            let path = toy.step(dt,pointer:mouse,center:center,yaw:yaw,unit:u,
                                low:lo,high:hi,screen:bounds,waking:waking,nature:nature,live:live,art:&art)
            if toy.fired { temper.notice(.pounce,nature:nature) }
            if toy.finished {
                wand = nextLure.map(PlayWand.init)
                nextLure = nil
                art = ActivityPose()
                ignoreWheelUntil = now+0.38
                nextGame = max(nextGame,now+8)
            } else { wand = toy }
            return path
        }
        if covering {
            if !busy || stage == .home {
                if busy { relocate(at:now) }
                opacity += (1-opacity)*damp(12,dt)
                return Excursion(goal:center,heading:0,rest:2.90)
            }
            recalled = true
        }
        // A hand game has the floor until its response ends. Keep all
        // automatic timers running, and let typing and explicit requests in.
        if engaged && readyForGesture && !invited && !covering && canRespond { return nil }
        let automaticVisit = roamSleep.started == nil && !covering && detached && now >= tour.visitAt && now-lastKey > 3.6 &&
            readyForGesture && canRespond && !invited && offered == nil && context.pointer == .arrow &&
            mouse.x >= bounds.x && mouse.x <= bounds.z && mouse.y >= bounds.y && mouse.y <= bounds.w
        if !covering && (pendingVisit || automaticVisit) {
            visitUntil = tour.visiting(mode,at:now,manual:pendingVisit)
            pendingVisit = false
            summoned = true
            if !busy {
                action = .aside
                recalled = true
                playAge = 0
                enter(.home)
            }
        }
        if summoned && now > visitUntil {
            summoned = false
            if mode == .quiet { quietRest.afterOuting(at:now) }
            if mode != .follow { nextGame = now+tour.rest(mode,sleep:o.sleepDelay,afterTrip:false) }
        }
        returnSpot = home
        energy = sat(energy + dt * (sleeping ? 0.004 : busy ? -0.018 : -0.0007))
        if now-lastKey > 2.7 || !habits.canType {
            typing = false
            previousKey = -99
            workPoint = nil
        }
        let focus = workPoint ?? startMouse
        let offset = abs(center - (busy ? focus : workPoint ?? mouse))/u
        let obscures = typing && offset.y < 2.58 && offset.x < 4.0
        // Dim immediately, but let a brief line wrap pass. Only repeated
        // input near a settled cat warrants packing up and walking again.
        if stage == .play || stage == .stay {
            blockedFor = obscures && now-lastKey < 0.54 ? blockedFor + dt : 0
        }
        // A fallback pointer helps find a seat, but is not itself a caret.
        let coveringText = obscures && workPoint != nil && now-lastKey < 0.54
        let targetOpacity: Float = coveringText ? 0.18 : 1
        opacity += (targetOpacity-opacity)*damp(coveringText ? 18 : 9,dt)

        if !habits.canType { invited = false }
        if day != nil && !busy && !summoned && !pendingVisit && requested == nil && !covering {
            let awake = !waking && !sleeping && roamSleep.started == nil
            let yielding = typing || !canRespond || context.pointer != .arrow || now-lastKey < 0.79
            let space = PlaySpace(dt:dt,mouse:mouse,center:center,yaw:yaw,low:lo,high:hi,unit:u,brush:brush,nature:nature)
            let playing = day?.scene != nil
            let requestedToy = day?.pending?.manual == true || day?.intent?.manual == true
            if let path = day?.advance(space,now:now,hour:context.localHour,bounds:bounds,
                canStart:awake && (!invited || requestedToy) && !yielding,canPlay:habits.canPlay,
                automatic:(safe || mode == .roam && idle > 0.85) && idle > 0.76 && now-lastKey > 3.2 &&
                    mouse.x >= bounds.x && mouse.x <= bounds.z && mouse.y >= bounds.y && mouse.y <= bounds.w,
                yielding:yielding) {
                art = day?.scene?.art ?? ActivityPose()
                if day?.scene == nil {
                    nextGame = max(nextGame,now+6)
                    ignoreWheelUntil = now+0.28
                }
                return path
            } else if playing { art = ActivityPose() }
        }
        if mode == .roam && detached && !busy {
            if idle >= 5.2 && canRespond && readyForGesture && !invited && offered == nil &&
                now-lastKey > 2.7 && now < min(nextGame,tour.visitAt,tour.findAt) {
                roamSleep.plan(at:now,delay:o.sleepDelay)
            }
            if let age = roamSleep.age(at:now) {
                // Keep observing the caret and typing timeout, but don't roll
                // a fresh typing trick for activity elsewhere on the screen.
                if age >= roamSleep.duration || (typing && (invited || obscures)) {
                    endRoamSleep(at:now)
                    return Excursion(goal:center,heading:yaw)
                }
                return Excursion(goal:center,heading:yaw,rest:idle)
            }
        }
        let longRest = resting && !recalled && age > 48 && now-lastKey > 48 && !waking
        // A new object can interrupt a casual outing. Keep both hands off
        // explicit requests, typing, active visits, jumps and landings.
        let canExplore = habits.canPlay || mode == .quiet
        let free = !covering && canRespond && !typing && !working && !summoned && requested == nil && now-lastKey > 2.7
        if free && offered == nil && now >= tour.findAt && !isRequest && discovery == nil && sprint == nil &&
                (!busy || (action != .perch && stage != .finish && stage != .home)) {
            offered = tour.find()
            if busy { recalled = true }
        }
        if typing && !working && !isRequest && busy && (invited || obscures) { recalled = true }
        let dueWhileMoving = mode == .follow && now > nextGame+7 && free && context.pointer == .arrow
        let ready = !busy && (safe || (detached && canRespond) || dueWhileMoving)
        let lastLeg = action == .wander && !isRequest && !recalled && trailEnd == nil &&
            (outingPace ?? 0) > 8 && (stage == .travel || stage == .turn)
        let afterRun: Bool
        if free && habits.canPlay && context.pointer == .arrow && offered == nil &&
            (!busy && mode == .follow || lastLeg) && !sleeping && !waking {
            let stopped = lastLeg ? stage == .turn : safe && simd_distance(mouse,center)>2.16*u
            afterRun = runBreak.update(dt,now:now,running:running,stopped:stopped)
        } else {
            runBreak.cancel()
            afterRun = false
        }
        if lastLeg && afterRun {
            action = .sploot
            finalYaw = -side*Pastime.sploot.startingHeading
            restAttention = 0
        }
        if let request = requested, !busy, canRespond {
            requested = nil
            isRequest = true
            begin(request,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u,
                  forTyping:false,yaw:yaw,seated:idle > 2.6 && !sleeping)
        } else if ready || longRest {
            var chosen: Pastime?
            if typing && (invited || now >= attendedUntil) {
                if invited || mode != .quiet || obscures { chosen = typingChoice(at:now) }
            } else if free, let item = offered {
                chosen = item
                offered = nil
            } else if afterRun {
                chosen = .sploot
            } else if canExplore && !typing && (idle > 3.4 || dueWhileMoving) && now >= nextGame &&
                        now+2.5 < tour.findAt && !(0...2.5).contains(tour.visitAt-now) && !summoned {
                let hasLedge=context.ledge(near:center,low:lo,high:hi,unit:u,allowEditor:now-lastKey>3.6) != nil
                if mode == .quiet {
                    chosen = pick([.wash,.loaf,.blep,.scratch,.knead,.wander,.yawn],excluding:lastGame)
                } else if mode == .roam && tour.trips == 0 {
                    chosen = .wander
                } else {
                    chosen = chooseGame(now:now,options:o,hasLedge:hasLedge)
                }
            }
            if let chosen {
                isRequest = false
                begin(chosen,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u,
                      forTyping:typing,yaw:yaw,seated:idle > 2.6 && !sleeping)
            }
        }
        if stage == .play && !recalled && !working, let brush {
            if action == .caress && affection.stroke(brush,t:playAge,yaw:yaw,pose:art.performance) {
                // Stay on the same spot. Roll onto the nearer shoulder, with
                // the old chin rub still fading as the foreleg takes weight.
                action = .belly
                side = sin(yaw) > 0 ? -1 : 1
                finalYaw = -side * 1.12
                fromSeat = true
                age = 0
                playAge = 0
            } else if action == .belly {
                let finished = affection.finished
                if affection.tummy(brush,t:playAge,nature:o.nature) {
                    temper.notice(.tickle,nature:nature)
                }
                if !finished && affection.finished { temper.notice(.enough,nature:nature) }
            }
        }
        guard let kind = action else {
            guard detached else { return nil }
            if mode == .quiet {
                let nook = quietRest.spot(dt,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u)
                if simd_distance(nook,center) > 0.12*u {
                    let d = nook-center
                    let face = atan2(d.x,-d.y/floorProjection)
                    let aligned = 1-smooth(0.39,1.38,abs(wrap(face-yaw)))
                    return Excursion(goal:nook,heading:face,pace:min(7,simd_length(d)/u*3)*aligned)
                }
                let face: Float = center.x > (lo.x+hi.x)/2 ? -0.64 : 0.64
                if abs(wrap(yaw-face)) > 0.08 { return Excursion(goal:center,heading:face) }
            }
            return Excursion(goal:center,heading:yaw,rest:idle)
        }
        if (!canExplore && !isRequest && !working) || (working && !habits.canType) { recalled = true }
        if kind == .sploot && !isRequest && mode == .follow &&
            (!canRespond || context.pointer.needsSpace || simd_distance(center,mouse) > 5.25*u) {
            recalled = true
        }
        if kind == .perch, let ledge, stage != .finish && stage != .dismount && stage != .home,
           !ledge.matches(context) || (ledge.field && now-lastKey<0.4) {
            recalled = true
        }
        // Don't run into a field while the owner is working.
        if sprint?.greeting == true && (typing || context.pointer.needsSpace) { recalled = true }
        if let found = discovery, found.boundary != bounds || found.unit != u { recalled = true }
        let airborne = stage == .play && (discovery?.airborne == true ||
            (kind == .chase || kind == .perch) && (0.67...1.49).contains(playAge))
        if recalled && !airborne && stage != .home && stage != .finish && stage != .dismount {
            enter(stage == .play ? .finish : .home)
        }
        if !waking { age += dt }
        var guide = Excursion(goal:center,heading:yaw)
        var amount: Float = 0
        if stage == .play {
            let settle: Float = fromSeat || kind.standing || kind == .perch || discovery != nil ? 0 : 0.45
            playAge = max(0,age-settle)
            amount = smooth(0,0.24,playAge)
        }
        if discovery != nil {
            let fade: Float = stage == .finish ? 1-smooth(0,0.38,age) : stage == .home ? 0 : 1
            if kind == .box && live && !context.isLesson { discovery?.fitBox(to:o.resolvedAppearance) }
            discovery?.update(dt,playAge:playAge,weight:stage == .finish ? fade*smooth(0,0.24,playAge) : amount,
                              fade:fade,mouse:mouse)
        }
        func walk(to end: V2, rate: Float, backwards: Bool = false) -> Excursion {
            let d = end-center
            let length = simd_length(d)/u
            let travel = atan2(d.x,-d.y/floorProjection)
            let face = length < 0.08 ? yaw : backwards ? wrap(travel + .pi) : travel
            let aligned = 1 - smooth(0.39,1.38,abs(wrap(face-yaw)))
            let speed = min(rate,length*5.6) * smooth(0.025,0.33,age) * aligned
            return Excursion(goal:end,heading:face,pace:speed,backing:backwards)
        }
        switch stage {
        case .notice:
            guide.look = (destination.x >= center.x ? 1 : -1) * 0.38 * smooth(0,0.2,age)
            if !waking && age > 0.32 { enter(.travel) }
        case .travel:
            if kind != .edge { destination = simd_clamp(destination,lo,hi) }
            let far = kind == .edge || kind == .perch
            var rate: Float = far ? 8.5 : walkBack ? 2.43 : kind == .wander ? 2.54 : 3.95
            if let outingPace {
                rate = trailEnd == nil ? outingPace : 3.15
            } else if discovery != nil { rate = mode == .quiet ? 8.1 : 19 }
            if rate > 8 { rate *= o.chaseSpeed.factor }
            if kind == .birdHunt {
                if let path=discovery?.pursueBird(dt,age:age,center:center,facing:yaw,normal:rate) {
                    guide=path
                } else { enter(.turn) }
                break
            }
            guide = walk(to:destination,rate:rate,backwards:walkBack)
            if simd_distance(destination,center) < u*0.082 ||
                    (outingPace == nil && discovery == nil && age > (far ? 24 : 9)) {
                if let back = zoomReturn, trailEnd == nil {
                    zoomReturn = nil
                    destination = simd_clamp(back,lo,hi)
                    enter(.travel)
                } else { enter(trailEnd == nil ? .turn : .sniff) }
            }
        case .sniff:
            if let end = trailEnd {
                let d = end-center
                let turn = wrap(atan2(d.x,-d.y/floorProjection)-yaw)
                guide.look = min(0.5,max(-0.5,turn))*smooth(1.12,1.56,age)
                if age > 1.65 {
                    destination = end
                    trailEnd = nil
                    enter(.travel)
                }
            } else { enter(.turn) }
        case .turn:
            guide.heading = finalYaw
            if abs(wrap(yaw-finalYaw)) < 0.065 && age > 0.24 {
                launchPoint = center
                if live && kind == .tail { tailRepertoire.begin(o.resolvedAppearance,nature:nature) }
                enter(.play)
            }
        case .play:
            guide.heading = finalYaw
            guide.rest = (fromSeat ? 2.92 : 1.82) + age
            var duration = kind.duration
            if kind == .keyboard {
                if playAge > 0 { boardTime += dt }
                duration = now-lastKey > 2.2 ? 4.2 : 48
                if blockedFor > Self.moveDelay && playAge > 0.75 && boardTime < 46 {
                    enter(.finish)
                }
            }
            if kind.standing { guide.rest = 0 }
            switch kind {
            case .chase,.perch:
                guide.goal = launchPoint+(landing-launchPoint)*PlayMotion.jumpProgress(playAge)
                guide.pace = 12
                if kind == .perch, let ledge {
                    // Commit the jump before turning onto the rim. Both
                    // endpoints use the same y, keeping the supporting paws
                    // level throughout the walk and the settling turn.
                    let walk=PlayMotion.rimTravel(playAge)
                    guide.goal += (ledge.to-ledge.from)*walk
                    guide.heading=ledge.direction*PlayMotion.rimHeading(playAge,takeoff:abs(finalYaw))
                    if playAge < 1.54 { guide.ledgeAnchor=landing }
                    guide.rest=playAge<4.81 ? 0 : 1.84+playAge-4.81
                    visit.advance(playAge)
                    visit.arrange(&guide,at:playAge,sleepDelay:o.sleepDelay)
                    duration=visit.duration
                }
            case .litter where discovery == nil || discovery?.leavingTray == true:
                discovery = nil
                var run = sprint ?? LitterRun(laps:random.next(0,1) < 0.5 ? 2 : 3,from:center,low:lo,high:hi)
                guide = run.steer(dt,center:center,yaw:yaw,mouse:mouse,low:lo,high:hi,options:o)
                duration = run.finished ? 0 : .infinity
                sprint = run
            case .yarn, .box, .meal, .drink, .fish, .litter, .birdHunt:
                let startled = discovery?.startled == true
                let previousPasses = rallyCount
                duration = discovery?.perform(dt,center:center,guide:&guide,brush:brush,nature:o.nature) ?? kind.duration
                if rallyCount > previousPasses {
                    temper.notice(.rally,nature:nature)
                    day?.played(.pass,now:now)
                }
                if isRequest && kind == .yarn && playAge >= 0.35 && playAge-dt < 0.35 {
                    day?.played(.pass,now:now)
                }
                if !startled && discovery?.startled == true {
                    temper.notice(.fright,nature:nature)
                    nextPuff = now+210
                    skippedPuff = 0
                }
            case .edge:
                let peek = window(playAge,0.06,1.22,3.42,4.68)
                guide.goal = launchPoint+V2(side*u*(0.69*peek-0.31*sin(playAge*3.82)*peek),0)
                guide.pace = 1.46
                guide.look = 0.41*side*peek
            case .tail:
                let cat = o.resolvedAppearance
                guide.heading = wrap(finalYaw+cat.tailTurn(playAge,side:side))
                guide.look = cat.tailLook(playAge,side:side)
                if live {
                    if !tailRepertoire.matches(cat) { tailRepertoire.begin(cat,nature:nature) }
                    let t = playAge-duration
                    duration += tailRepertoire.selected.duration
                    if t > 0 { guide.rest = 1.78+t }
                }
            case .caress,.beg:
                guide.look = max(-0.42,min(0.42,(mouse.x-center.x)/u*0.37))
            default: break
            }
            if kind != .nap && !(kind == .perch && visit.naps(at:playAge)) {
                guide.rest = min(3,guide.rest)
            }
            if playAge >= duration || (kind == .keyboard && boardTime >= 48) {
                blockedFor = 0
                enter(.finish)
            }
        case .finish:
            // Leave room to fold the feet back under the body. Preserve
            // the quick exit while walking or catching a moving edge.
            let rising = kind == .tail && live && !covering && playAge >= kind.duration
            let quick = kind == .perch && recalled && !visit.lying(at:playAge)
            let release: Float = rising ? (recalled ? 0.66 : 0.78) : (quick ? 0.18 : 0.40)
            amount = smooth(0,0.24,playAge)*(1 - smooth(0,release,age))
            if playAge > 0 && !kind.standing &&
                (kind != .perch || (playAge > 4.8 && !recalled && !visit.naps(at:playAge))) {
                guide.rest = 2.9
            }
            if (kind == .meal || kind == .drink) && playAge >= kind.groomingStart {
                guide.rest = 2.9
            }
            if kind == .birdHunt && playAge>=2.92 { guide.rest=2.9 }
            if kind == .tail && live && playAge >= kind.duration {
                // Rise while facing the same way, before turning home.
                // Otherwise the curled plume snaps upright during the turn.
                let rest = min(2.9,1.78+playAge-kind.duration)
                guide.rest = rising ? lerp(min(2.44,rest),1.84,sat(age/release))
                                    : min(2.9,rest+age)
            }
            let stepOff = kind == .perch && playAge >= 1.35
            if stepOff {
                let leaveField = ledge?.field == true && now-lastKey<3.6
                let stride = leaveField ? V2(-2.5*side,-0.42) : V2(-0.69*side,-2.52)
                landing = simd_clamp(center+stride*u,lo,hi)
                let drop = landing-center
                finalYaw = atan2(drop.x,-drop.y/floorProjection)
                guide.heading = finalYaw
            }
            if age >= release+0.02 && (!stepOff || abs(wrap(yaw-finalYaw))<0.87) {
                if yieldingTail {
                    yieldingTail = false
                    recalled = false
                    action = nil
                    enter(.notice)
                } else if kind == .perch && playAge >= 1.35 {
                    // The ledge may have moved or disappeared. Keep the
                    // take-off point fixed and land on the original display.
                    launchPoint = center
                    enter(.dismount)
                } else if working && !recalled {
                    if kind == .keyboard && blockedFor > Self.moveDelay && typing && now-lastKey < 0.8 {
                        // Re-evaluate the most recent caret after closing the
                        // keyboard. Keep this session's plan and time budget.
                        begin(.keyboard,at:now,center:center,mouse:mouse,low:lo,high:hi,
                              unit:u,forTyping:true,yaw:yaw,seated:false)
                    } else {
                        startMouse = mouse
                        blockedFor = 0
                        enter(.stay)
                    }
                } else {
                    keptSeat = !recalled && !working && (kind == .wash || kind == .hunt || kind == .loaf)
                    enter(.home)
                }
            }
        case .dismount:
            guide.heading = finalYaw
            guide.goal = launchPoint+(landing-launchPoint)*PlayMotion.jumpProgress(stepOffAge)
            guide.pace = 9.0
            if stepOffAge >= 1.74 { enter(.home) }
        case .stay:
            guide.rest = kind == .nap ? o.sleepDelay-1.69+age : 2.9+age
            let asked = simd_distance(mouse,startMouse) > max(15,u*0.93) && now-lastKey > 0.98
            let rested = kind != .nap || age >= 10.5
            if (asked && !detached) || recalled || (detached && rested && now-lastKey > 3.6) {
                enter(.home)
            } else if typing && (invited || now >= nextTrick || blockedFor > Self.moveDelay && age > 2) {
                let choice: Pastime = invited ? .keyboard : mode == .quiet ? .aside : now >= nextTrick
                    ? pick([.keyboard,.keyboard,.aside,.wander,.nap],excluding:lastTrick) : .aside
                begin(choice,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u,forTyping:true,yaw:yaw,seated:false)
            }
        case .home:
            discovery = nil
            sprint = nil
            if ((kind == .perch && ledge?.field == true) || (!working && !isRequest && (obscures || invited))) &&
                typing && habits.canType && !summoned && requested == nil {
                // Transfer directly. Even one idle frame would start a chase
                // back across the new line before the typing solver runs.
                let next = typingChoice(at:now)
                isRequest = false
                begin(next,at:now,center:center,mouse:mouse,low:lo,high:hi,unit:u,
                      forTyping:true,yaw:yaw,seated:false)
                break
            }
            if kind == .edge, center.x < lo.x || center.x > hi.x {
                let safe = V2(center.x < lo.x ? lo.x+u : hi.x-u,center.y)
                guide = walk(to:safe,rate:3.75)
                break
            }
            if detached || requested != nil || wand != nil {
                if detached && !working && offered == nil {
                    nextGame = now + tour.rest(mode,sleep:o.sleepDelay,afterTrip:!isRequest)
                    if mode == .quiet && !recalled { quietRest.afterOuting(at:now) }
                }
                action = nil
                working = false
                recalled = false
                isRequest = false
                attendedUntil = now + 3
                ignoreWheelUntil = now + 0.4
                guide.rest = idle
                break
            }
            let home = returnSpot.heading
            let offset = returnSpot.offset
            let end = simd_clamp(mouse + offset*u,V2(lo.x,bounds.y + min(2.24*u,(bounds.w-bounds.y)*0.45)),hi)
            let d = simd_distance(center,end)/u
            let retreat = kind == .nuzzle && d < 2.4 && simd_distance(mouse,startMouse) < 0.45*u
            guide = walk(to:end,rate:retreat ? 1.92 : min(15,3.2+d*0.69),backwards:retreat)
            if d < 0.10 {
                guide.heading = home
                guide.pace = 0
                if keptSeat { guide.rest = 2.92 }
            } else { keptSeat = false }
            if !waking && ((d < 0.10 && abs(wrap(yaw-home)) < 0.09) || age > 4.2) {
                action = nil
                working = false
                recalled = false
                attendedUntil = now + 3
                ignoreWheelUntil = now + 0.4
                if mode == .follow { nextGame = max(nextGame, now+45) }
            }
        }
        if stage == .dismount {
            art.play(.chase,age:stepOffAge,dt:dt,weight:window(stepOffAge,0,0.32,1.48,1.74),side:side)
        } else {
            let wasCalling=art.calling
            art.play(kind,age:discovery?.poseAge ?? playAge,dt:dt,weight:amount,side:side)
            if kind == .perch && amount>0 {
                visit.perform(&art,time:playAge,dt:dt,weight:amount,side:side)
                if art.calling && !wasCalling { nextPuff=now+210; skippedPuff=0 }
            }
        }
        guide.atEdge = kind == .edge
        art.sniff = stage == .sniff ? window(age,0.12,0.52,0.96,1.38)
            * (0.91 + 0.09 * cos(18 * age)) : 0
        let scene = kind == .perch ? visit.activity : kind
        if Wildlife.supports(scene) && amount > 0 && !recalled {
            let stamp = kind == .perch ? visit.localTime(playAge) : playAge
            let weight = kind == .perch ? amount*visit.blend(playAge) : amount
            let track = Wildlife(kind:scene,age:stamp,weight:weight,side:-side)
            wildlife = track.actor(center:center,unit:u,bounds:screen,cursor:mouse)
            guide.look = max(-0.54,min(0.54,track.local.x*0.21))*art.performance.focused
        }
        if kind == .sploot {
            let distance = simd_distance(center,mouse)/u
            let near = 1-smooth(1.16,2.17,distance)
            restAttention += (near-restAttention)*damp(near>restAttention ? 8.7 : 3.2,dt)
            art.performance.repose.lookUp(restAttention)
            guide.look = restAttention*max(-0.42,min(0.42,(mouse.x-center.x)/u*0.41))
        }
        if kind == .belly { affection.animate(&art.performance,t:playAge,weight:stage == .play ? 1 : amount) }
        if kind == .caress && affection.enjoying { art.performance.chin *= 1.15 }
        discovery?.style(&art,center:center,dt:dt)
        if live && kind == .keyboard {
            night.advance(dt,now:now,hour:context.localHour,atBoard:stage == .play && working && !recalled,
                          active:typing && now-lastKey < 0.84)
            if night.resting { art.keyboard.clearBubbles() }
        }
        if kind == .tail && amount > 0 {
            if live && playAge >= kind.duration {
                if tailRepertoire.matches(o.resolvedAppearance) {
                    tailRepertoire.selected.perform(&art,age:playAge-kind.duration,weight:amount)
                }
            } else { o.resolvedAppearance.chasingTail(&art,t:playAge,weight:amount) }
        }
        sprint?.style(&art,weight:amount)
        return guide
    }

    private mutating func chooseGame(now: Float, options o: Options, hasLedge: Bool) -> Pastime {
        // Don't spend every other wake-up walking. A missed surprise becomes
        // a little more likely, but never bypasses the bristle cooldown.
        if skippedWalk >= (mode == .roam ? 1 : 2) { return .wander }
        if mode == .follow && (gamesSinceFind >= 1 ||
            (lastGame == nil && random.next(0,1) < 0.42)) { return tour.find() }
        if mode == .roam && random.next(0,1) < 0.42 { return .wander }
        var choices: [Pastime] = [.wash,.loaf,.wander,.hunt,.knead,.belly,.beg,.chase,
                                  .edge,.shake,.scratch,.tail,.blep,.sneeze,.pray,.yawn,.birdWatch,.flutter]
        choices += temper.favorites(o.nature,mayApproach:!detached)
        if hasLedge { choices += [.perch,.perch] }
        if o.activeCustomCat == nil {
            choices += o.nature.favorites.filter { !Pastime.finds.contains($0) }
        }
        if !detached { choices.append(.nuzzle) }
        else { choices.removeAll { $0 == .nuzzle } }
        choices += energy > 0.5 ? [.wander,.hunt] : [.wash,.loaf]
        if now > nextPuff { choices += Array(repeating:.puff,count:min(14,5+3*skippedPuff)) }
        else { choices.removeAll { $0 == .puff } }
        return pick(choices,excluding:lastGame,affection:o.resolvedPersonality.affection)
    }
}
