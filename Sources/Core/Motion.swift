import Foundation
import simd

// Coordinates in macOS points, y up. Ground plane in model space uses +z toward viewer.
struct Motion {
    private var companion: Companion?
    private var living: LivingMotion?
    private var handGames = PointerGames()
    private var tailIdentity: TailIdentity?
    private let projectTail: ((Pose,Options) -> TailSample)?
    var mirrorMove: MirrorGame.Move? { handGames.mirror.move }
    var tailTouches: Int { handGames.tail.count }
    private var visiting: GuestVisit?
    private var guestRole = false
    var guestFrame: VisitFrame? { visiting?.frame }
    var guestID: String? { visiting?.guestID }
    var visitPart: GuestVisit.Part? { visiting?.part }
    var visitReturns: Int { visiting?.returns ?? 0 }

    static func guest(at center: V2, heading: Float, options: Options) -> Motion {
        var driver = Motion(live:true)
        driver.guestRole = true
        driver.place(at:center-V2(1.04,1.79)*options.unit,options)
        driver.yaw = heading
        driver.aim = heading
        driver.landingAngle = heading
        driver.pelvisAngle = heading
        driver.pose.yaw = heading
        driver.tail = TailDynamics(heading:heading)
        return driver
    }

    @discardableResult mutating func visit(_ cat: Options, resident: Options) -> Bool {
        guard companion != nil, !guestRole, !covering, resident.top.scope != .topOnly,
              cat.appearanceIdentity != resident.appearanceIdentity else { return false }
        leaveBreak()
        stopApproach()
        topStage.reset()
        companion?.cancelStory(at:time)
        companion?.retirePlay()
        arouse()
        visiting = GuestVisit(guest:cat,resident:resident)
        return true
    }

    mutating func endVisit() {
        guard visiting != nil else { return }
        visiting = nil
        arouse()
    }
    private(set) var topStage: TopStage
    private(set) var onTop = false
    private(set) var effectiveSize = Options().size
    private(set) var agentPresence = AgentPresence()
    // A temporary higher-priority task must not undo a manual recall.
    // Only the newest recalled update for each task is needed.
    private var recalledUpdates: [AgentTask:Int] = [:]
    private(set) var delivery = Delivery()
    var bubbleAnchor: V2 { center + (onTop ? V2(0,-0.62) : V2(0.34,0.60))*effectiveSize }
    var worldActor: WorldActor? {
        if delivery.active { return delivery.actor }
        if let ball = visiting?.ball { return ball }
        return onTop ? topStage.worldActor : companion?.worldActor
    }

    var extraActor: WorldActor? {
        guard !onTop, !covering, trip == nil else { return nil }
        return companion?.extraActor
    }
    var dailyScene: DailyScene? { companion?.day?.scene }
    var lifeNote: UInt32 { companion?.day?.note.word ?? 0 }
    var heldPlan: CatDay.Intent? { companion?.day?.intent }
    mutating func restoreLife(_ word: UInt32, id: String, stamp: Int) {
        companion?.day?.restore(word,for:id,stamp:stamp,now:time)
    }
    mutating func clock(hour: Int, stamp: Int) {
        context.localHour = hour
        companion?.day?.updateClock(stamp)
    }
    mutating func together(_ toy: Invitation) {
        guard !covering else { return }
        // A reminder owns the stage until it finishes. Keep the latest
        // explicit request pending instead of dropping the menu action.
        endVisit()
        wakeRoamer()
        leaveBreak()
        stopApproach()
        if onTop || topStage.requested { topStage.reset() }
        companion?.together(toy,now:time)
        arouse()
    }

    mutating func announce(_ action: ReminderAction? = nil, script: ActionScript? = nil) {
        wakeRoamer()
        // A reminder can take the stage halfway through a celebration.
        // Returning to the same status must not start the first hop again.
        if (action != nil || script != nil) && delivery.state == .done && delivery.age > 0 {
            agentPresence.celebrated = true
        }
        if !onTop { stopApproach() }
        leaveBreak()
        let previous = delivery, panel = pose.activity.workPanel
        if delivery.active { pose.activity = ActivityPose() }
        companion?.startDelivery(at:time,work:agentPresence.state == .working && action == nil && script == nil)
        delivery = Delivery()
        if let script { delivery.runner.play(script) }
        else if let action { delivery.action = action }
        else {
            delivery.state = agentPresence.deliveryState
            delivery.workmate = agentPresence.workmate
            delivery.office.begin(agentPresence,from:previous,panel:panel)
            if delivery.state == .done {
                var random = ActivityRandom(seed:UInt64(time.bitPattern))
                delivery.completionHops = 3 + Int(random.next(0,3))
            }
            if delivery.state == .working { delivery.codeTaps = .init(seed:UInt64(time.bitPattern)) }
        }
        if delivery.active && !onTop && pose.sleep > 0.35 && !waking { arouse() }
    }

    mutating func announceApproval() {
        if delivery.state != .waitingApproval || delivery.workmate != agentPresence.workmate { announce() }
        // Keep the card's alert lifetime independent of the status TTL.
        // Binding it to the existing performance preserves the visit clock.
        delivery.action = .alert
    }

    mutating func setPresence(_ value: AgentPresence) {
        var value = value
        if value.state == .idle {
            recalledUpdates.removeAll(keepingCapacity:true)
        } else if let id = value.updateID, recalledUpdates[value.task] == id {
            // Stop the outgoing task without restarting the recalled one.
            value = AgentPresence()
        } else {
            recalledUpdates[value.task] = nil
        }
        if value.celebrated && agentPresence.state == .done && agentPresence.task == value.task {
            // 恢复同一次庆祝时只同步剩余时间，保留已经完成的跳数。
            agentPresence.ttl = value.ttl
            return
        }
        value.selectWorkmate(after:agentPresence)
        // Other working tasks join or leave the same panel. Keep its age
        // and tapping rhythm; approvals still have one entrance per task.
        let same = value.task == agentPresence.task && value.workmate == agentPresence.workmate
        if value.state != .done, same || value.state == .working, value.state == agentPresence.state,
           delivery.state == value.state, delivery.active, delivery.action == nil, !delivery.scripted {
            agentPresence = value
            delivery.workmate = value.workmate
            delivery.office.follow(value.task)
            return
        }
        let newApproval = !same && value.state == .waitingApproval &&
            delivery.state == .waitingApproval && delivery.action == .alert
        agentPresence = value
        if !delivery.scripted && (delivery.action == nil || newApproval) &&
            (delivery.active || value.deliveryState != .idle) { announce() }
    }

    mutating func cancelDelivery() {
        delivery = Delivery()
        agentPresence = AgentPresence()
        pose.activity = ActivityPose()
    }
    private var restPlanner: RestPlanner
    private var homeSpot = RestSpot.classic(-0.67)
    private var mode = Company.follow
    private var nearRadius: Float = 60
    private var attention = Curiosity()
    private var stroke = SleepStroke()
    private var patience = ChasePatience()
    private var breakRandom: ActivityRandom
    private var chaseBreak: ChaseBreak?
    var breakPart: ChaseBreak.Part? { chaseBreak?.part }
    private mutating func leaveBreak() {
        patience.reset()
        chaseBreak?.end()
    }
    private var pointerButtons = 0
    private var brushAfter: Float = 0
    private var pointerSpace: PointerSpace
    private var tilt: Float = 0
    private var nextClick: Float = 0
    private var chatterAfter: Float = 0
    var context = DesktopContext()
    init(companionSeed: UInt64? = nil, live: Bool = false, projectTail: ((Pose,Options) -> TailSample)? = nil) {
        self.projectTail = live ? projectTail : nil
        companion = companionSeed.map { Companion(seed:$0, live:live) }
        if live { living = LivingMotion(seed:companionSeed ?? 1) }
        wheel = WheelPlay(seed:companionSeed ?? 0)
        breakRandom = ActivityRandom(seed:(companionSeed ?? 1) ^ 0xB9D4427)
        topStage = TopStage(seed:companionSeed ?? 1,live:live)
        restPlanner = RestPlanner(companionSeed)
        pointerSpace = PointerSpace(companionSeed)
    }
    private(set) var crossing: DisplayCrossing?
    private var entering = false

    mutating func route(from source: V4, to destination: V4?, toward mouse: V2, options: Options,
                        walkable: V4? = nil) {
        guard let destination, !independent, !detached, !topStage.requested,
              options.top.scope != .topOnly else {
            if crossing != nil { entering=true }
            crossing=nil
            return
        }
        if let crossing, crossing.source == source && crossing.destination == destination &&
            crossing.unit == options.unit && crossing.walkable == (walkable ?? source) { return }
        crossing = DisplayCrossing(source:source,destination:destination,center:center,
                                   mouse:mouse,unit:options.unit,walkable:walkable)
        if crossing != nil {
            attention = Curiosity()
            stroke = SleepStroke()
            pointerSpace.reset()
            arouse()
        }
    }

    // Only a change of coordinate space. Do not reset yaw, foot phase, speed,
    // tail inertia or the landing anchors as place(at:) would on launch.
    mutating func enterDisplay(at point: V2, mouse: V2) {
        let delta = point-center
        // Two displays can have the same bounds in host-local coordinates.
        companion?.day?.relocate(now:time)
        center = point
        feet.translate(delta)
        pose.gallop.translate(delta)
        crossing = nil
        entering = true
        intentMouse = mouse
        lastMouse = mouse
        if let pressAt { self.pressAt = pressAt+delta }
        departure = nil
        turnOrigin = nil
        pointerSpace.reset()
        stillFor = 0
        changes.removeAll(keepingCapacity:true)
        shakePath = 0
        lastDirection = .zero
        context = DesktopContext(localHour:context.localHour)
    }

    private var trip: BarTrip?
    // Only a visible, cat-relative message may bring a visitor down.
    // Presence alone, pinned cards and a user-pinned shelf stay put.
    var followingMessage = false
    var landingForMessage: Bool { followingMessage && trip?.jumping == true }
    private var automaticBar = false
    private var protectedInput = false
    private var covering: Bool { protectedInput || pose.coverEyes > 0 }
    var tugging: Bool { companion?.tugging == true }
    var currentLure: Lure? { companion?.currentLure }
    var independent: Bool { guestRole || visiting != nil || delivery.active || onTop || trip != nil || covering || companion?.busy == true || companion?.inStory == true || currentLure != nil || chaseBreak != nil }
    // The menu closes any invitation, including a game parked behind
    // work. A routine pointer release only retires the current lure.
    mutating func putToysAway() { companion?.putToysAway(at:time) }
    mutating func lure(_ kind: Lure?) {
        guard !covering else { return }
        if kind != nil {
            endVisit()
            companion?.cancelStory(at:time)
            stopApproach()
            wakeRoamer()
            leaveBreak()
            if onTop || topStage.requested { topStage.reset() }
        }
        companion?.lure(kind)
    }
    var detached: Bool { mode != .follow && companion?.visiting != true }
    var restingInRoam: Bool { companion?.roamSleep.started != nil }
    private mutating func wakeRoamer() {
        if restingInRoam { arouse() }
    }
    mutating func triggerTop(_ scenario: TopScenario) {
        guard !covering else { return }
        endVisit()
        companion?.cancelStory(at:time)
        chaseBreak = nil
        patience.reset()
        companion?.retirePlay()
        trip = nil
        automaticBar = false
        topStage.trigger(scenario)
    }
    private mutating func stopApproach() {
        trip?.afterLitter = false
        if trip?.jumping == false {
            companion?.deferAfterTopVisit(at:time)
            trip = nil
        }
        automaticBar = false
    }
    var ambushCount: Int { onTop ? topStage.ambushCount : companion?.ambushCount ?? 0 }
    var rallyCount: Int { companion?.rallyCount ?? 0 }
    var pastime: Pastime? { companion?.action }
    var ledgeActivity: Pastime? { companion?.ledgeActivity }
    var invited: Bool { companion?.invited == true }
    func needsWindow(_ options: Options) -> Bool {
        companion?.needsWindow(at:time,automatic:options.habits.canPlay && idle > 3) == true
    }
    mutating func invite(_ value: Bool) { companion?.invite(value) }
    var wantsKeys: Bool { !onTop && !covering && companion?.wantsKeys == true }

    // The host sends a focus flag, never a password or a keystroke count.
    mutating func protectInput(_ enabled: Bool) {
        guard enabled != protectedInput else { return }
        protectedInput = enabled
        guard enabled else { return }
        endVisit()
        // Lock input immediately, but gather the legs from the pose that
        // was on screen before the paws take over to cover the eyes.
        if !onTop && pose.sleep > 0.35 && !waking { arouse() }
        else { wakeRoamer() }
        leaveBreak()
        stopApproach()
        held = 0
        pressAt = nil
        dragging = false
        pendingPawSound = nil
        companion?.cancelStory(at:time)
        companion?.protectInput()
        if !onTop && topStage.requested { topStage.reset() }
        topStage.endInput()
        pose.activity.keyboard.clearBubbles()
    }
    mutating func recall() {
        living?.called()
        endVisit()
        companion?.cancelStory(at:time)
        wakeRoamer()
        if delivery.active {
            // 仅用户叫回会拒绝同一次上报，普通取消仍允许下一帧重新接手。
            if let id = agentPresence.updateID { recalledUpdates[agentPresence.task] = id }
            cancelDelivery()
        }
        leaveBreak()
        stopApproach()
        topStage.reset()
        companion?.recall()
    }
    mutating func play(_ action: Pastime) {
        guard !covering else { return }
        endVisit()
        companion?.cancelStory(at:time)
        wakeRoamer()
        leaveBreak()
        if onTop, let scene = action.topScene {
            companion?.retirePlay()
            topStage.trigger(scene)
            return
        }
        stopApproach()
        if onTop || topStage.requested { topStage.reset() }
        companion?.request(action)
    }
    mutating func key(caret: V2?, glyph: UInt8 = 0, shifted: Bool = false) {
        guard !protectedInput else { return }
        leaveBreak()
        living?.heardSomething()
        if onTop { topStage.onKeyBeat(); return }
        stopApproach()
        companion?.key(at:time,caret:caret,glyph:glyph,shifted:shifted)
    }
    mutating func endInput() { companion?.endInput(); topStage.endInput(); hideLetters() }
    mutating func hideLetters() {
        companion?.hideLetters()
        pose.activity.keyboard.anonymize()
    }

    var center = V2.zero
    var velocity = V2.zero
    private var lastMouse: V2?
    private var intentMouse: V2?
    private var retreating = false
    private var retreatAge: Float = 0
    private var backWeight: Float = 0
    private var backStride = V2.zero
    private var lastDirection = V2.zero
    private var shakePath: Float = 0
    private var changes: [Float] = []
    private var nextShake: Float = 0
    private var pressAt: V2?
    private var held = 0
    private var dragging = false
    private var leftAt: Float = -20
    private var rightAt: Float = -20
    private var hopAt: Float = -20
    private var fallAt: Float = -20
    private var fallHeading: Float = 0
    private var wakeAt: Float = -20
    private var wakeDepth: Float = 0
    private var wakeSprawl: Float = 0
    private var sleepPosture = RestDetails()
    private var riseUntil: Float = -20
    private var wakeOrigin = V2.zero
    private var pendingPawSound: Float?
    private var quietWake = false
    private var wakeLength: Float { quietWake ? 0.34 : 0.96 }
    private var waking: Bool { time < wakeAt + wakeLength }
    private var wheel: WheelPlay
    private var speed: Float = 0
    private var yawSpeed: Float = 0
    private var aim: Float = 0
    private var walk: Float = 0
    private var look: Float = 0
    private var stillFor: Float = 0
    private var runningToStop = false
    private var carryIntoTurn = false
    private var bearing = V2.zero
    private var driveSpeed: Float = 0
    private var pelvisAngle: Float = 0
    private var landingAngle: Float = 0
    private var stepScale: Float = 1
    private var stride: Float = 1.5
    private var braking: Float = 0
    private var tail = TailDynamics()
    private var feet = Footsteps()
    private var turnOrigin: V2?
    private var departure: (pointer: V2, offset: V2)?
    private var pathAngle: Float = 0
    private var pathSweep: Float = 0
    private var pathDuration: Float = 0
    private var pathStart: Float = 0
    private var run: Float = 0
    private var travel: Float = 0
    private(set) var time: Float = 0
    private(set) var idle: Float = 0
    private(set) var yaw: Float = -0.58
    var cue: Cue?
    var pose = Pose()

    // ProMotion-ready adaptive target frame rate (Desktop caps to display max FPS).
    var fps: Int {
        if onTop { return topStage.fps }
        if protectedInput && pose.coverEyes == 1 { return 24 }
        if dailyScene?.resting == true { return 18 }
        if visitPart == .nap && pose.sleep > 0.99 && (guestFrame?.pose.sleep ?? 0) > 0.99 { return 18 }
        if independent && companion?.resting != true || stroke.responding(time) { return 60 }
        if pose.sleep > 0.999 && idle > 2 { return 12 }
        return idle > 3.2 && simd_length(velocity) < 0.5 && time - fallAt > 3.5 ? 30 : 120
    }

    mutating func place(at mouse: V2, _ opts: Options) {
        handGames = PointerGames()
        pose.expression = Expression()
        sleepPosture = RestDetails()
        wheel.cancel(at:time,immediate:true)
        pose.wheelPaw = WheelPaw()
        crossing=nil
        patience.reset()
        chaseBreak = nil
        entering=false
        trip = nil
        automaticBar = false
        effectiveSize = opts.size
        stepScale = opts.strideFactor
        companion?.relocate(at:time)
        attention = Curiosity()
        stroke = SleepStroke()
        pointerButtons = 0
        mode = opts.habits.mode
        nearRadius = 2.48 * opts.unit
        restPlanner.reset()
        pointerSpace.reset()
        tilt=0
        homeSpot = .classic(-0.67)
        held = 0
        dragging = false
        pressAt = nil
        pose.activity = ActivityPose()
        center = mouse + V2(1.04, 1.79) * opts.unit
        lastMouse = mouse
        intentMouse = mouse
        retreating = false
        retreatAge = 0
        backWeight = 0
        backStride = .zero
        if waking { wakeOrigin = mouse }
        yaw = -0.67
        look = 0
        stillFor = 1.5
        runningToStop = false
        bearing = .zero
        driveSpeed = 0
        speed = 0
        walk = 0
        run = 0
        yawSpeed = 0
        pelvisAngle = yaw
        aim = yaw
        landingAngle = yaw
        tail = TailDynamics(heading: yaw)
        feet = Footsteps()
        departure = nil
        turnOrigin = nil
        velocity = .zero
        lastDirection = .zero
        changes.removeAll()
        shakePath = 0
    }

    mutating func arouse() {
        companion?.endRoamSleep(at:time)
        if pose.sleep > 0.35 && idle > 1 && !waking {
            wakeAt = time
            wakeDepth = pose.sleep
            wakeSprawl = max(pose.sprawl,sleepPosture.side)
            wakeOrigin = lastMouse ?? center
            quietWake = protectedInput
            riseUntil = time + wakeLength
            if !quietWake { cue = .wake }
            changes.removeAll()
            shakePath = 0
            lastDirection = .zero
        } else if pose.sit > 0.65 && idle > 1 {
            riseUntil = time + 0.105
        }
        idle = 0
    }

    mutating func button(_ n: Int, down: Bool, at mouse: V2) {
        guard (0...2).contains(n) else { return }
        // Keep a separate passive mask even during an independent outing.
        // A drag in another app must not play with a toy under the pointer.
        if down { pointerButtons |= 1 << n } else { pointerButtons &= ~(1 << n) }
        brushAfter = time+0.18
        guard down || held & (1 << n) != 0 else { return }
        if down { wheel.cancel(at:time); pointerSpace.press(at:time); companion?.lure(nil) }
        if down && (context.pointer.needsSpace ||
            (detached && (mode == .quiet || simd_distance(center,mouse)>nearRadius))) { return }
        if independent {
            if down { companion?.pointerRequest(at:time) }
            return
        }
        arouse()
        let mask = 1 << n
        if down {
            if held == 0 {
                pressAt = mouse
                stillFor = 0
                landingAngle = yaw
                aim = yaw
            }
            held |= mask
            let when = max(time, wakeAt + wakeLength)
            if n != 1 { leftAt = when }
            if n != 0 { rightAt = when }
            if n == 2 {
                hopAt = when
                pendingPawSound = nil
                if !waking { cue = .hop }
            } else {
                pendingPawSound = when + PawBeat.contact
            }
        } else {
            held &= ~mask
            if held == 0 { pressAt = nil; dragging = false }
        }
    }

    mutating func drag(to mouse: V2) {
        guard !independent else { return }
        if let p = pressAt, simd_distance(mouse, p) > 3 { dragging = true; arouse() }
    }

    mutating func scroll(_ delta: Float, horizontal dx: Float = 0, enabled: Bool) {
        guard enabled, !context.pointer.needsSpace, !detached, pointerButtons == 0, held == 0, !dragging,
              time - fallAt > 3, time >= (companion?.ignoreWheelUntil ?? 0),
              delta.isFinite, dx.isFinite, max(abs(delta),abs(dx)) > 0.01 else { return }
        if independent { companion?.pointerRequest(at:time); return }
        arouse()
        wheel.receive(delta,horizontal:dx,now:time)
    }

    // Measure reversals rather than absolute cursor speed so a one-way fling never trips her.
    private mutating func sense(_ delta: V2, dt: Float, enabled: Bool, seated: Bool = false) {
        let len = simd_length(delta)
        guard len > 0.25 else { return }
        if !seated { arouse() }
        guard enabled, !waking, held == 0, time >= nextShake, len < 540 else {
            changes.removeAll(); lastDirection = .zero; shakePath = 0
            return
        }
        if len > max(2, dt * 260) {
            let dir = delta / len
            if simd_dot(dir, lastDirection) < -0.48 {
                changes.removeAll { time - $0 > 0.66 }
                if shakePath > 32 { changes.append(time) }
                shakePath = 0
                if changes.count >= 4 {
                    fallAt = time
                    fallHeading = yaw
                    nextShake = time + 3.6
                    wheel.cancel(at:time,immediate:true)
                    cue = .dazed
                    changes.removeAll()
                }
            }
            lastDirection = dir
            shakePath += len
        }
    }

    mutating func step(_ seconds: Float, mouse: V2, bounds: V4, options o: Options, perch: PerchZones? = nil,
                       partner: VisitBeat? = nil, guestPressed: Bool = false) {
        if projectTail != nil {
            let identity = TailIdentity(o.resolvedAppearance)
            if identity != tailIdentity {
                tailIdentity = identity
                handGames = PointerGames()
                pose.expression.guardTail = .zero
                pose.expression.offered = 0
                pose.expression.release = nil
            }
        }
        if seconds > 1.0 / 38 {
            let total = min(seconds, 0.12)
            visiting?.tick(seconds-total)
            if seconds > total {
                companion?.day?.skip(seconds-total)
                // Interpolate locomotion, but never manufacture a stroke
                // out of the two samples on either side of a long pause.
                brushAfter = max(brushAfter,time+total+0.001)
            }
            let n = Int(ceil(total * 60))
            // 顶部剧本首次移动会锁定指针。长帧拆步时使用真实采样，避免锁到两帧之间的虚拟坐标。
            let topScript = delivery.scripted && (onTop || o.top.scope == .topOnly)
            let start = topScript ? mouse : lastMouse ?? mouse
            for i in 1...n {
                stepOnce(total/Float(n),mouse:start+(mouse-start)*(Float(i)/Float(n)),
                         bounds:bounds,options:o,perch:perch,partner:partner,guestPressed:guestPressed)
            }
            return
        }
        stepOnce(seconds,mouse:mouse,bounds:bounds,options:o,perch:perch,partner:partner,guestPressed:guestPressed)
    }

    // Long display frames and the visitor must not nest *three* complete
    // simulation frames on the WASI stack. Only this function owns the
    // large pose temporaries. The frame splitter above stays lightweight.
    @inline(never)
    private mutating func stepOnce(_ seconds: Float, mouse: V2, bounds: V4, options o: Options,
                                   perch: PerchZones?, partner: VisitBeat?, guestPressed: Bool) {
        let dt = max(seconds, 0.001)
        if lastMouse == nil { place(at: mouse, o) }
        let shown = pose.expression
        let guarded = shown.guarding ? pose : nil
        pose.expression = Expression()
        let pointerStep = mouse - (lastMouse ?? mouse)
        let dtMouse = max(dt, stillFor + dt)
        let delta = mouse - (intentMouse ?? mouse)
        let distanceMoved = simd_length(delta)
        let settled = companion != nil && turnOrigin != nil && held == 0 && !waking
        // Accumulate small corrections against the last intentional stop. Do
        // not chase trackpad noise, or rebase a seated cat to the front paws.
        let tolerance: Float = settled ? max(3,o.unit * 0.20) : 0.48
        var moved = distanceMoved >= tolerance
        let stop = settled && !moved ? intentMouse ?? mouse : mouse
        if settled && moved, let point = intentMouse {
            departure = (point,(center-point)/o.unit)
        }
        let wasWaking = waking
        time += dt
        idle += dt
        visiting?.tick(dt)
        if let visit = visiting {
            if visit.remaining <= 0 || visit.residentID != o.appearanceIdentity || o.top.scope == .topOnly {
                endVisit()
            } else if delivery.active || followingMessage || covering || onTop || trip != nil ||
                        companion?.readyForVisit != true {
                visiting?.pause()
            }
        }
        let unit = o.unit
        nearRadius = 2.48 * unit
        if o.habits.mode != .roam { wakeRoamer() }
        mode = o.habits.mode
        if !o.rolls || independent || detached || context.pointer.needsSpace {
            wheel.cancel(at:time)
            pose.wheelPaw = WheelPaw()
        }
        let canRespond = held == 0 && !dragging && !waking && !wheel.busy(time) &&
                   time - fallAt > 3.25 && time - max(leftAt,rightAt) > 0.58
        let safe = canRespond && speed < 0.38 && !moved && stillFor > 0.2
        if !o.habits.canType || o.top.scope == .topOnly { protectInput(false) }
        let canVisit = visiting == nil && crossing == nil && chaseBreak == nil && o.habits.canPlay && o.top.scope == .both && o.top.hasZone && perch != nil &&
                       !(o.top.hideInFullscreen && perch?.menuBarHidden == true)
        let mayDescend = o.top.scope == .both && perch != nil &&
                         !(o.top.hideInFullscreen && perch?.menuBarHidden == true)
        if let path = trip, !(path.forMessage ? mayDescend : canVisit) || path.bounds != bounds || path.large != o.size ||
           path.zones.barMinY != perch?.barMinY || path.zones.barMaxY != perch?.barMaxY {
            trip = nil
            automaticBar = false
        }
        if followingMessage && onTop && mayDescend && !covering, let perch {
            let fromSize = effectiveSize
            topStage.reset(keepRequest:true)
            onTop = false
            automaticBar = false
            companion?.deferAfterTopVisit(at:time)
            trip = BarTrip(entering:false,origin:center,bounds:bounds,zones:perch,
                           options:o,bar:center,size:fromSize)
            trip?.forMessage = true
        }
        if !delivery.active && delivery.age > 0 {
            if delivery.state == .done { agentPresence.celebrated = true }
            delivery = Delivery()
            pose.activity = ActivityPose()
        }
        agentPresence.advance(dt)
        let caret = companion?.deliveryCaret
        companion?.day?.afterWork(now:time,busy:delivery.active,bounds:bounds,unit:o.unit,
                                  dt:dt,mouse:mouse,caret:caret)
        let restingAtHome = !onTop && !delivery.active && !covering && trip == nil
        companion?.day?.rest(at:time,center:center,bounds:bounds,asleep:restingAtHome && pose.sleep > 0.91)
        if delivery.scripted && ((onTop && perch?.protects(mouse) == true) ||
            (!onTop && moved && simd_distance(center,mouse) < 2.15*unit)) { cancelDelivery() }
        if !delivery.scripted && delivery.action == nil && delivery.state != agentPresence.deliveryState {
            announce()
        }
        if delivery.active {
            delivery.workmateMode = o.workmateMode
            delivery.workingMask = agentPresence.workingMask
            delivery.office.parallel = agentPresence.parallelWork
            delivery.prepare(dt)
        }
        if !delivery.active, !followingMessage, canVisit, let perch, !covering, !onTop, !topStage.requested, trip == nil,
           !handGames.watching,
           safe || (detached && canRespond && speed < 0.38),
           companion?.wantsTopVisit(now:time,idle:idle) == true {
            let (end,size) = topStage.entry(near:center,options:o,zones:perch)
            trip = BarTrip(entering:true,origin:center,bounds:bounds,zones:perch,options:o,bar:end,size:size)
            automaticBar = true
        }
        let previousSize = effectiveSize
        effectiveSize = o.size
        var visit = false
        if var path = trip, path.jumping {
            let old = center
            path.jump(dt,time:time,pose:&pose,center:&center,size:&effectiveSize,cue:&cue)
            velocity = (center-old)/dt
            lastMouse = mouse
            intentMouse = mouse
            yaw = pose.yaw
            trip = path
            if !path.finished { return }
            trip = nil
            if path.entering && automaticBar {
                visit = true
            } else {
                let here = center, facing = yaw
                // A recall or keystroke during flight finishes the landing.
                // Walk from the edge, without snapping to the latest pointer.
                if path.entering {
                    trip = BarTrip(entering:false,origin:here,bounds:bounds,zones:path.zones,
                                   options:o,bar:here,size:effectiveSize)
                    return
                }
                place(at:mouse,o)
                center = here
                yaw = facing
                aim = facing
                landingAngle = facing
                pelvisAngle = facing
                tail = TailDynamics(heading:facing)
                if path.forMessage && followingMessage && delivery.side == "pointer" {
                    // Speak at the first safe landing. The normal guide will
                    // move aside if either the cursor or the caret is too close.
                    delivery.destination = here
                }
                if path.afterLitter && !covering {
                    companion?.runAfterLanding(mode:mode)
                }
                stillFor = 0
                idle = 0
                return
            }
        }
        let leavingTray = onTop && topStage.leavingTray && canVisit && !covering && companion != nil && !delivery.active
        if leavingTray { topStage.reset() }
        let deliveringOnTop = delivery.active && (onTop || o.top.scope == .topOnly) &&
            o.top.scope != .desktopOnly && o.top.hasZone && perch != nil &&
            !(o.top.hideInFullscreen && perch?.menuBarHidden == true)
        if deliveringOnTop, let perch {
            topStage.deliver(dt,&delivery,mouse:mouse,startX:center.x,options:o,perch:perch,pose:&pose,cue:&cue)
        }
        topStage.allowsBrush = context.pointer == .arrow && pointerButtons == 0 && !covering && time > brushAfter
        // A queued top game must not take the message up to the bar
        // and lose its own first frame when the delivery takes over.
        let holdTop = (delivery.active || followingMessage || covering) && !onTop && o.top.scope == .both
        if deliveringOnTop || !holdTop && topStage.step(dt,mouse:mouse,startX:center.x,options:o,perch:perch,visit:visit,pose:&pose,cue:&cue) {
            if !onTop {
                companion?.relocate(at:time)
                held = 0
                pressAt = nil
                dragging = false
                pendingPawSound = nil
            }
            if !topStage.paused {
                velocity = onTop ? (topStage.center-center)/dt : .zero
                center = topStage.center
            }
            onTop = true
            effectiveSize = pose.renderSize > 0 ? pose.renderSize : o.size
            pose.time = time
            let barUnit = max(1,effectiveSize/3.55)
            let locked = deliveringOnTop || covering || topStage.paused
            living?.advance(dt,pose:&pose,local:(mouse-center)/barUnit,step:pointerStep/barUnit,options:o,
                idle:topStage.scene == .topSleep,available:perch?.protects(mouse) != true && pointerButtons == 0,
                active:topStage.scene?.pastime,protected:locked,time:time)
            yaw = pose.yaw
            lastMouse = mouse
            intentMouse = mouse
            idle = 0
            return
        }
        if onTop {
            onTop = false
            companion?.deferAfterTopVisit(at:time)
            if (automaticBar || leavingTray) && canVisit, let perch {
                automaticBar = false
                effectiveSize = previousSize
                trip = BarTrip(entering:false,origin:center,bounds:bounds,zones:perch,options:o,
                               bar:center,size:previousSize)
                trip?.afterLitter = leavingTray
                return
            }
            pose = Pose()
            place(at:mouse,o)
            moved = false
        }
        let brush = Brush(mouse,from:lastMouse ?? mouse,center:center,unit:unit,dt:dt,
                          enabled:canRespond && pointerButtons == 0 && time>brushAfter &&
                          !covering && context.pointer == .arrow && trip == nil &&
                          companion?.acceptsBrush(at:time) == true)
        let soothed = stroke.update(brush,asleep:pose.sleep > 0.82 && !waking,time:time)
        if soothed {
            companion?.petWhileAsleep()
            cue = .purr
        }
        let interactive = canRespond && companion?.readyForGesture == true && o.habits.canPlay
            && context.pointer == .arrow && !independent
        let relaxed = pastime == .loaf && pose.activity.loaf > 0.88
        if let projectTail {
            var previous = pose
            previous.expression = shown
            let open = (interactive || relaxed) && o.habits.canPlay && !entering && crossing == nil &&
                       canRespond && !invited && pointerButtons == 0 && !covering && context.pointer == .arrow &&
                       companion?.acceptsBrush(at:time) == true && time > brushAfter && !stroke.cradled &&
                       !topStage.requested && !delivery.active && visiting == nil
            if handGames.observe(brush,now:time,enabled:open,pose:previous,options:o,tip:{ projectTail($0,$1).point }),
               interactive { play(.tail) }
        }
        let absorbed = handGames.watching
        let wasWaiting = attention.pause.waiting
        let request = attention.observe(mouse:mouse,previous:lastMouse ?? mouse,center:center,
            unit:unit,time:time,dt:dt,enabled:interactive && !handGames.responding && time > brushAfter,
            asleep:pose.sleep > 0.6,forehead:pose.foreheadX,
            canPause:!detached && !entering && crossing == nil && pointerButtons == 0 && time > brushAfter &&
                pose.sleep < 0.12 && simd_length(velocity) < 1.55*unit,intentional:!settled || moved)
        if let request { play(request) }
        let midStretch = waking
        let chasing = interactive && !absorbed && !detached && crossing == nil && !entering && !attention.watching &&
            !stroke.cradled && pointerButtons == 0 && !invited && !topStage.requested &&
            pose.sleep < 0.05 && companion?.acceptsBrush(at:time) == true
        if patience.observe(dt,now:time,allowed:chasing,
                            pointerMove:simd_distance(lastMouse ?? mouse,mouse),
                            gap:simd_distance(center,mouse),speed:simd_length(velocity),options:o) {
            chaseBreak = ChaseBreak(center:center,velocity:velocity,yaw:yaw,pointer:mouse,
                                    bounds:bounds,options:o,random:&breakRandom)
            attention = Curiosity()
        }
        let wasIndependent = independent
        let shield = covering
        var guide: Excursion?
        var breakArt: ActivityPose?
        var performance = partner
        if performance == nil && visiting != nil && !delivery.active && !followingMessage && !shield &&
           crossing == nil && trip == nil && companion?.readyForVisit == true {
            var sound: Cue?
            var tailMark: V2?
            if visiting?.observingTip == true, let projectTail {
                var last = pose
                last.expression = shown
                tailMark = projectTail(last,o).point
            }
            performance = visiting?.advance(dt,center:center,yaw:yaw,bounds:bounds,mouse:mouse,brush:brush,
                                            options:o,context:context,pressed:pointerButtons != 0,tip:tailMark,cue:&sound)
            if let sound { cue = sound }
        }
        let yieldingTail = companion?.yieldingTail == true
        var turningForMessage = false
        if let performance {
            guide = performance.guide
            breakArt = performance.art
        } else if var trip = chaseBreak {
            guide = trip.advance(dt,center:center,yaw:yaw,bounds:bounds,options:o)
            if trip.sigh { cue = .huff }
            breakArt = trip.art
            if trip.done {
                chaseBreak = nil
                companion?.afterChaseBreak(at:time)
            } else { chaseBreak = trip }
        } else if let crossing, !covering {
            guide = crossing.approach(center:center,yaw:yaw,limit:o.topSpeed)
        } else if trip != nil {
            guide = trip?.approach(dt,center:center,yaw:yaw,ready:!midStretch && pose.sleep<0.1,options:o)
        } else if delivery.active && !shield && !yieldingTail {
            guide = Companion.deliveryGuide(&delivery,mouse:mouse,caret:companion?.deliveryCaret,center:center,
                                             bounds:bounds,unit:unit)
            // Finish a standing turn before planting the haunches and
            // raising the panel. A seated delivery can continue in place.
            if living != nil, delivery.state == .working, delivery.age == 0, let arrival = guide,
               arrival.pace == 0, pose.sit < 0.1, abs(wrap(arrival.heading-yaw)) > 0.22 {
                turningForMessage = true
                guide?.rest = 0
            }
        } else {
            guide = companion?.guide(dt,now:time,mouse:mouse,center:center,yaw:yaw,
                                     bounds:bounds,options:o,idle:idle,safe:safe,
                                     sleeping:pose.sleep > 0.65,waking:midStretch,home:homeSpot,
                                     context:context,canRespond:canRespond,covering:shield,brush:brush,engaged:absorbed,
                                     running:pose.run*pose.walk > 0.56 && !entering && !stroke.cradled)
        }
        if stroke.cradled && guide == nil {
            guide = Excursion(goal:center,heading:yaw,rest:idle)
        }
        let watching = guide == nil && (absorbed || attention.watching || attention.pause.waiting) && interactive && !waking
        if watching {
            if moved && distanceMoved > unit * 0.25 {
                sense(delta,dt:dtMouse,enabled:o.stumbles,seated:absorbed)
            }
            // Keep the paws planted. Let the face follow the hand through
            // the same damped glance as a normal turn.
            let side = simd_dot(mouse-center,V2(cos(yaw),sin(yaw)))/unit
            let glance = max(-0.36,min(0.36,side*0.38))
            yawSpeed *= exp(-38*dt)
            guide = Excursion(goal:center,heading:yaw,rest:absorbed ? min(idle,2.91) : idle,look:glance)
        } else if wasWaiting && !moved && guide == nil && interactive {
            // Start the settling arc here, without first snapping back to
            // the ordinary following offset under the stationary pointer.
            stillFor = 0.61
        }
        let toPointer = mouse-center
        let distanceFromPointer = simd_length(toPointer)/unit
        let pursuing = guide == nil && !waking && distanceFromPointer > 4.45
        if let guide {
            if guide.rest == 0 && idle > 1 { arouse() }
            idle = guide.rest
            moved = false
            intentMouse = mouse
            if !watching {
                lastDirection = .zero
                shakePath = 0
                changes.removeAll(keepingCapacity:true)
            }
            let wasCalling = pose.activity.calling
            let previous = pose.activity.performance
            let pressed = pose.activity.keyboard.press
            pose.activity = breakArt ?? companion?.art ?? ActivityPose()
            let performance = pose.activity.performance
            if !wasCalling && pose.activity.calling { cue = .yowl }
            if pose.activity.chew > 0.24 && worldActor?.kind == .bird && time>chatterAfter {
                cue = .chatter
                chatterAfter = time+3
            }
            if let sound = performance.cue(after:previous) { cue = sound }
            if time > nextClick && pose.activity.keyboard.reveal > 0.84 {
                let strike = pose.activity.keyboard.press
                if (strike.x > 0.62 && pressed.x <= 0.62) || (strike.y > 0.62 && pressed.y <= 0.62) {
                    cue = .click
                    nextClick = time+0.14
                }
            }
        }
        // First make room. A glance is visible once the face is away from
        // the protected area and all four feet have finished the turn.
        let canGlance = pose.sit>0.52 && pose.sleep<0.1 && pose.walk<0.28 && distanceFromPointer>2.15
        if living != nil && guide == nil { pose.activity = ActivityPose() }
        let playing = absorbed || attention.watching || stroke.cradled || pose.activity.performance.embrace > 0 ||
            pastime == .caress || pastime == .beg || pastime == .nuzzle || companion?.greeting == true
        pointerSpace.observe(dt,time:time,cursor:mouse,center:center,bounds:bounds,unit:unit,
            role:context.pointer,react:canGlance && canRespond && !independent && !detached && o.habits.canPlay,
            style:o.hoverStyle,delay:o.hoverDelay,interacting:pointerButtons != 0 || held != 0 || playing || covering)
        pose.opacity = companion?.opacity ?? 1
        pose.flinch = attention.flinch
        let curious = context.pointer == .hand || context.pointer == .forbidden
        let hint: Float = curious && distanceFromPointer < 4.15 && !independent ? 1 : 0
        tilt += (hint-tilt)*damp(7,dt)
        pose.tilt=tilt
        pose.peekOffset = .zero
        pose.interest = max(attention.attention,tilt*0.46)
        if moved {
            sense(delta, dt: dtMouse, enabled: o.stumbles)
            intentMouse = mouse
        }
        lastMouse = mouse
        drag(to: mouse)
        // For a protected field the cat rolls straight into a sit.
        // Keep that seat target through the turn instead of standing first.
        if held != 0 || (waking && !(quietWake && shield)) || pursuing { idle = 0 }
        let cursorRate = moved ? distanceMoved / (dt * unit) : 0
        driveSpeed += (min(46, cursorRate) - driveSpeed) * damp(14, dt)

        if let guide {
            stillFor = 0
            departure = nil
            // A finished visit is already at its spot. Start the settling
            // arc here instead of taking a step toward the old foot target.
            if wasIndependent && !independent && !detached && distanceFromPointer < 4.45 {
                stillFor = 0.61
            }
            retreating = guide.backing
            bearing = .zero
            aim = guide.heading
            landingAngle = aim
            turnOrigin = nil
        } else if waking {
            // Keep the sleeping spot fixed while gathering input. Use only the
            // final destination when the paws come back under the body.
            stillFor = 0
            retreating = false
            aim = yaw
            landingAngle = yaw
            bearing = .zero
        } else if wasWaking {
            let target = mouse - center
            if simd_length(target) > 2.8 * unit && simd_distance(mouse, wakeOrigin) > 0.85 * unit {
                aim = atan2(target.x, -target.y)
            } else if simd_length(target) < 1.54 * unit ||
                        simd_dot(mouse - wakeOrigin, V2(sin(yaw), -cos(yaw))) < -0.18 * unit {
                retreating = true
            }
            landingAngle = aim
            stillFor = 0
            if hopAt == wakeAt + wakeLength { cue = .hop }
        } else if moved {
            if stillFor > 0.12 {
                bearing = .zero
                aim = yaw
            }
            let move = delta / distanceMoved
            bearing += (move - bearing) * damp(28, min(dtMouse, 0.05))
            let length = simd_length(bearing)
            let direction = length > 0.12 ? bearing / length : move
            let forward = V2(sin(yaw), -cos(yaw))
            let alignment = simd_dot(forward, direction)
            let separation = simd_distance(center, mouse) / unit
            // An approaching pointer is a request for space. Retain the current
            // heading until it actually leaves, even with noisy trackpad samples.
            let slow = driveSpeed < (retreating ? 5.6 : 4.45) && distanceMoved < unit * 0.39
            let touching = separation < (retreating ? 1.86 : 1.42)
            // A last quick correction onto a nearby button shouldn't
            // spin a seated cat around and put its face over the target.
            let beginningToYield = settled || (retreating && retreatAge < 0.19)
            let targeting = beginningToYield && pose.sit>0.52 && !dragging && pointerButtons == 0 &&
                context.pointer != .arrow && context.pointer != .drag && touching && distanceMoved<5*unit
            if targeting {
                retreating = true
                aim = yaw
                yawSpeed *= 0.15
            } else if !slow || dragging || separation > 3.25 || (!touching && alignment > 0.34) {
                retreating = false
            } else if (alignment < -0.16 || (touching && alignment < 0.16)) && !retreating {
                retreating = true
                aim = yaw
                yawSpeed *= 0.15
            }
            if !retreating && length > 0.12 {
                let wanted = atan2(direction.x, -direction.y)
                let weight = 1 - exp(-distanceMoved / max(9, 0.47 * unit))
                // At walking speed only steer into the front half-plane.
                let steer = slow && separation < 2.9 ? smooth(-0.16, 0.25, alignment) : 1
                aim = wrap(aim + wrap(wanted - aim) * weight * steer)
            }
            landingAngle = aim
            stillFor = 0
        } else {
            stillFor += dt
            if stillFor > 1.84 { retreating = false }
        }
        // The cursor can stop long before the runner arrives. Finish the
        // pursuit first. Starting the orbit from half a screen away would
        // swing the whole body sideways and inflate the final step.
        if moved || guide != nil || waking { runningToStop = false }
        if pursuing {
            if !moved && stillFor > 0.35 { runningToStop = true }
            stillFor = min(stillFor,0.60)
            let heading = atan2(toPointer.x,-toPointer.y/floorProjection)
            aim = wrap(aim+wrap(heading-aim)*damp(24,dt))
            landingAngle = aim
            retreating = false
        }
        retreatAge = retreating ? retreatAge + dt : 0
        if let soundTime = pendingPawSound, time >= soundTime {
            if !dragging && time - fallAt > 3 { cue = .pat }
            pendingPawSound = nil
        }

        let t = time - fallAt
        let down = window(t, 0.35, 0.84, 2.10, 2.84)
        let dazed = window(t, 0, 0.25, 2.28, 3.05)
        let chaseFirst = pursuing || (stillFor < 0.11 && driveSpeed > 5.5)
        if chaseFirst { wheel.yieldToPursuit(at:time) }
        let wheelWaiting = waking || chaseFirst
        let wheelFacing = wheelWaiting ? nil : wheel.heading(at:time)
        if wheel.advance(at:time,waiting:wheelWaiting,yaw:yaw) { cue = .rumble }
        let rollT = sat((time - wheel.rollAt) / 0.64)
        let tuck = window(rollT, 0, 0.20, 0.78, 1)
        let leftAge = time - leftAt
        let rightAge = time - rightAt
        let tapL = PawBeat.amount(leftAge)
        let tapR = PawBeat.amount(rightAge)
        let hopT = sat((time - hopAt) / 0.50)
        let jump = sin(.pi * sat((time - hopAt - 0.045) / 0.405))
        let hopPrep = window(hopT, 0, 0.09, 0.13, 0.22)
        let hopLand = window(hopT, 0.78, 0.86, 0.90, 1.0)
        let ready = (1 - dazed) * (1 - tuck)
        let rest = smooth(1.84, 2.44, idle)
        // In free mode a short pause or a temporary visit is just a sit.
        // Explicit typing and window scenes have their own sleep timelines.
        let planned = performance == nil && mode == .roam && companion != nil && pastime != .nap && ledgeActivity != .nap
        let bedtime = planned ? (companion?.roamSleep.age(at:time) ?? -10) : idle-o.sleepDelay
        let lay: Float = shield ? 0 : smooth(-1.7, 0, bedtime)
        pose.sleep = max(lay, pose.sleep * exp(-dt * (waking ? 12 : 6.8)))
        let beforeSleep = window(bedtime,-4.8,-4.16,-2.23,-1.74)
        let biscuits = !independent && o.habits.canPlay && o.sleepDelay > 7 ? beforeSleep : 0
        pose.bedtime += (biscuits-pose.bedtime)*damp(12,dt)
        pose.slowBlink = window(idle,3.6,3.96,4.10,4.57)*(1-pose.sleep)
        let twitch = time.truncatingRemainder(dividingBy:15.3)
        pose.dream = pose.sleep*window(twitch,10.01,10.19,10.47,10.79)*sin(24*twitch)
        pose.sit += (rest * (1 - pose.sleep) - pose.sit) * damp(idle < 1 ? 15 : 6.5, dt)
        pose.grip += ((dragging && !waking ? 1 : 0) - pose.grip) * damp(17, dt)
        // The eyes open first. The torso stays low until the forepaws reach,
        // then the back rounds as the cat gathers her feet to depart.
        let wakeAge = time - wakeAt
        // From a side nap, gather the raised hind leg before reaching
        // full extension. Keep the ordinary loaf wake-up unchanged.
        let unfold = 0.056*wakeSprawl
        let wake: Float = quietWake ? 0 : window(wakeAge,0.066+unfold,0.326+unfold,0.545,0.852)
        let openEyes = quietWake ? smooth(0.055,0.41,wakeAge) : smooth(0.10,0.315,wakeAge)
        pose.drowsy = wakeDepth * (1 - openEyes) * ready
        pose.gather = quietWake ? 0 : window(wakeAge,0.555,0.784,0.813,wakeLength) * ready
        pose.tailRise = quietWake ? 1 : sat((wakeAge - 0.008) / 0.47)
        pose.tailCurl = wakeDepth * ready
        // Relax onto one side only after dozing off. A wake-up midway through
        // the roll starts at that exact pose and gathers the legs before launch.
        if restingInRoam || o.isLongHair || ledgeActivity == .nap || (waking && wakeSprawl>0) {
            // The visit clock pauses through a wake-up. A stale turnover
            // cue must not put an already awake cat back on her side.
            let asleep = smooth(0.71,0.98,pose.sleep)
            let relax: Float
            if restingInRoam {
                relax = companion?.roamSleep.side(at:time,longHair:o.isLongHair) ?? 0
            } else if ledgeActivity == .nap {
                relax = waking ? 0 : asleep*pose.activity.performance.turnOver
            } else {
                relax = o.isLongHair ? smooth(0.16,1.32,bedtime) : 0
            }
            pose.sprawl = max(relax, wakeSprawl * (1 - smooth(0, 0.32, wakeAge))) * ready
        } else {
            pose.sprawl = 0
        }
        let launch = smooth(riseUntil, riseUntil + (pursuing ? 0.092 : 0.18), time)

        // Plan the return once from the actual stop. Changing yaw no longer
        // drags the entire body along the projected offset of its forepaws.
        let wait: Float = retreating ? 0.73 : 0.61
        if moved || held != 0 || waking || stillFor < wait { turnOrigin = nil }
        if turnOrigin == nil && held == 0 && stillFor >= wait {
            departure = nil
            homeSpot = restPlanner.choose(mouse:stop,center:center,bounds:bounds,unit:unit,
                roomy:pointerSpace.roomy || context.pointer.needsSpace,longHair:o.isLongHair)
        }
        let home = homeSpot.heading
        let homeOffset = homeSpot.offset
        let sweep = wrap(home - landingAngle)
        if turnOrigin == nil && held == 0 && stillFor >= wait {
            let start = (center - stop) / unit
            turnOrigin = start
            pathStart = wait
            pathAngle = atan2(start.y,start.x)
            pathSweep = wrap(atan2(homeOffset.y,homeOffset.x) - pathAngle)
            let span = max(abs(sweep),abs(pathSweep))
            pathDuration = min(retreating ? 1.15 : 0.85, 0.385 + 0.171 * span + (retreating ? 0.365 : 0))
            carryIntoTurn = runningToStop
            if carryIntoTurn {
                // Carry the last bound into the curve without another pause.
                pathDuration = min(pathDuration,0.44 + 0.08*abs(pathSweep))
                runningToStop = false
            }
        }
        let elapsed = stillFor - pathStart
        let u = turnOrigin == nil ? 0 : sat(elapsed / max(0.001,pathDuration))
        // Ease into the arc, then transfer weight over each successive supporting pair.
        let progress = u - (pathDuration > 0.85 ? 0.38 : 0.205) * sin(u * tau) / tau
        let beats = max(2,round(pathDuration * (3.2 + abs(pathSweep)*1.3)))
        let pivot = progress - 0.18 * sin(progress*tau*beats) / (tau*beats)
        let onPath = turnOrigin != nil && u < 1
        if held == 0 && guide == nil {
            // Step out towards the open side before curling the spine back
            // towards the toy. Looking at the pointer for the whole turn
            // would make every step a sideways or backward one.
            let fromBelow = smooth(1.44,2.36,abs(sweep)) * smooth(1.1,2.2,abs(pathSweep))
            let out = window(u,0,0.215,0.27,0.565) * fromBelow
            let unwind = smooth(0.305 * fromBelow,1,u)
            aim = landingAngle + sweep * unwind - (pathSweep > 0 ? 0.82 : -0.82) * out
        }
        let angularError = wrap((wheelFacing ?? aim) - yaw)
        let settlingPaws = wheelFacing == nil && guide == nil && !moved && wheel.returning(time)
        let rateLimit: Float
        if wheelFacing != nil { rateLimit = 9.6 }
        else if settlingPaws { rateLimit = 7.2 }
        else if guide?.racing == true { rateLimit = 8.2 }
        // The chase can turn faster than an ordinary pair of planted
        // feet. On the way home use the regular walking turn again.
        else if pastime == .tail && (living == nil || pose.activity.performance.pursuit != nil) { rateLimit = 7.2 }
        else { rateLimit = guide != nil ? 4.35 : onPath ? 7.1 : 13 }
        let targetRate = max(-rateLimit, min(rateLimit, angularError * 17))
        yawSpeed += (targetRate - yawSpeed) * damp(25, dt)
        let turned = yawSpeed * dt * (1 - down) * launch
        yaw = wrap(yaw + turned)
        pelvisAngle = wrap(pelvisAngle + wrap(yaw - pelvisAngle) * damp(10.5, dt))
        let bend = max(-0.86, min(0.86, wrap(yaw - pelvisAngle)))
        let glance = max(-0.68, min(0.68, angularError * 0.66 + yawSpeed * 0.022))
        let returning = smooth(wait, wait + 0.46, stillFor)
        let nearby = (1 - smooth(0.65, 1.94, simd_distance(mouse, center) / unit)) * (1 - returning)
        pose.attention += ((retreating ? nearby : 0) - pose.attention) * damp(9, dt)
        let side = simd_dot(mouse - center, V2(cos(yaw), sin(yaw))) / unit
        let gaze = max(-0.49, min(0.49, side * 0.58)) * pose.attention
        let intent = guide?.look ?? (gaze - 0.23 * home * rest)
        look += (glance + intent - look) * damp(14, dt)

        // Leave room for the entire wake-up pose while asleep so that a
        // raised tail or extended foreleg never pushes the bed away mid-bow.
        // A side-sleeping longhair also needs room for the outer ear.
        let sideRoom: Float = o.isLongHair ? 2.96 : 2.40
        let margin = V2(min(unit * sideRoom, (bounds.z - bounds.x) * 0.45), min(unit * 2.24, (bounds.w - bounds.y) * 0.45))
        var low = V2(bounds.x, bounds.y) + margin
        let top = min(2.83 * unit, (bounds.w - bounds.y) * 0.45)
        var high = V2(bounds.z - margin.x, bounds.w - top)
        if guide?.atEdge == true { low.x = bounds.x; high.x = bounds.z }
        if let crossing {
            // Keep the transverse margins. Open only the chosen exit.
            let axis = crossing.direction.x == 0 ? 1 : 0
            if crossing.direction[axis]>0 { high[axis]=crossing.edge[axis]+5.4*unit }
            else { low[axis]=crossing.edge[axis]-5.4*unit }
        }
        let facing = yaw - bend * 0.22
        let backView = smooth(-0.38, 1.14, -cos(facing))
        let lateral = 1.66 + 0.46 * smooth(-0.49, 0.33, -cos(facing)) - pose.grip * 0.28
        let floorY = 1.17 + 0.68 * cos(facing) - pose.grip * 0.16 - 2.49 * backView
        var footOffset = V2(-sin(facing) * lateral, floorY)
        if let start = departure, !pursuing && held == 0 {
            // While backing away keep yielding along the axis of approach.
            // Blend toward a normal chase only as the pointer moves away.
            let mix = retreating ? 0 : smooth(0.34,3.15,simd_distance(start.pointer,mouse)/unit)
            footOffset = start.offset + (footOffset-start.offset)*mix
            if mix == 1 { departure = nil }
        } else { departure = nil }
        var goal = simd_clamp(mouse + footOffset * unit, low, high)
        if let start = turnOrigin {
            let angle = pathAngle + pathSweep * pivot
            let radius = lerp(simd_length(start),simd_length(homeOffset),pivot)
            let arc = V2(cos(angle),sin(angle)) * radius
            goal = simd_clamp(stop + arc * unit, low, high)
        }
        if let guide { goal = simd_clamp(guide.goal, low, high) }
        else if wheelFacing != nil { goal = center }
        if entering || crossing != nil {
            if simd_clamp(center,low,high) == center { entering=false }
            low=V2(min(low.x,center.x),min(low.y,center.y))
            high=V2(max(high.x,center.x),max(high.y,center.y))
        }
        let before = center
        let deltaToGoal = goal - center
        let distance = simd_length(deltaToGoal)
        let response = lerp(10.5, 18.5, o.energy)
        let limit = o.topSpeed
        let acceleration = unit * 138 * o.chaseSpeed.factor
        let runUp = simd_length(velocity) + acceleration*dt
        let brakeLimit = sqrt(2 * acceleration * distance)
        let alignment: Float = pursuing ? 1 - 0.82*smooth(0.62,2.4,abs(angularError)) : 1
        var step = min(runUp*dt,brakeLimit*dt,limit*alignment*dt,distance*damp(response,dt))
        if let guide {
            step = min(distance, unit * guide.pace * dt)
            if crossing != nil { step=min(step,runUp*dt) }
        } else if onPath {
            let curveLimit: Float = carryIntoTurn ? 12.8 : pathDuration > 0.85 ? 5.65 : 7.98
            step = min(distance,unit * dt * curveLimit)
        } else if retreating {
            // The toy can touch or pass over her. Give up some of the normal gap,
            // watch first, then take short steps at the cat's own pace.
            let intrusion = max(0, distance / unit - 0.87 * (1 - returning))
            let backPace = smooth(0.16, 0.42, retreatAge) * (0.65 + 0.32 * o.energy)
            let yieldSpeed = min(backPace, intrusion * 3.2)
            let rejoin = lerp(3.65, 9.1, smooth(0.1, 1.0, abs(sweep)))
            step = min(step, lerp(yieldSpeed, rejoin, returning) * unit * dt)
        }
        step = min(step,limit*dt*launch) * (1 - down) * (pursuing ? 1 : launch)
        if distance > 0.045 { center += deltaToGoal * (step / distance) }
        center = simd_clamp(center, low, high)
        velocity = (center - before) / dt
        let instant = min(45, simd_length(velocity) / unit)
        let oldSpeed = speed
        speed += (instant - speed) * damp(17, dt)
        let stopping = sat((oldSpeed - speed) / (dt * 48)) * smooth(1, 6, oldSpeed)
        braking += (stopping - braking) * damp(stopping > braking ? 18 : 7, dt)
        let turnSteps = smooth(0.34, 3.7, abs(yawSpeed))
        let reversing = retreating ? 1 - returning * smooth(0.12, 0.73, abs(sweep)) : 0
        backWeight += (reversing - backWeight) * damp(18, dt)
        let stepping = max(smooth(0.22, 1.27, speed), backWeight * smooth(0.06, 0.57, speed))
        let locomotion = max(stepping, turnSteps * 0.94) * launch
        let coast: Float = pivot >= 1 && instant < 0.14 ? 21 : 13
        walk += (locomotion - walk) * damp(locomotion > walk ? 19 : coast, dt)
        let chase = max(driveSpeed * 1.24 + 1.8, max(0, distance / unit - 1.34) * 9)
        // A hunting dash stays low and keeps changing support, even at
        // the speed where ordinary running would have a flight phase.
        let bounding = 1-pose.activity.performance.dart
        let gallop = onPath ? 0 : smooth(4.15, 8.9, min(speed, chase)) * (1 - pivot) * (1 - backWeight) * bounding
        run += (gallop - run) * damp(gallop > run ? 14.5 : 7.8, dt)

        let pace = max(speed, abs(yawSpeed) * 0.42)
        // A stride is one complete four-paw cycle. All three consumers
        // (phase, anchors and swing geometry) use this same stride.
        let stalk = pose.activity.performance.prowl
        stepScale += (o.strideFactor*(1-0.24*stalk)-stepScale)*damp(8,dt)
        let boundDistance = SprintContacts.stride(unit,scale:stepScale)
        pose.stepScale = stepScale
        let walkingRate = min(1.88, max(1.06, 1.12 + 0.135 * pace))
        let boundingRate = max(1.95,instant / boundDistance)
        // Convert screen velocity to the projected floor. During a reverse
        // step the planted paw travels FORWARD relative to the shoulders.
        let floorVelocity = V2(velocity.x, -velocity.y / floorProjection) / unit
        let localVelocity = V2(cos(yaw) * floorVelocity.x - sin(yaw) * floorVelocity.y,
                               sin(yaw) * floorVelocity.x + cos(yaw) * floorVelocity.y)
        let backRate = min(2.15, 0.92 + 0.41 * simd_length(backStride))
        let frequency = lerp(lerp(walkingRate, boundingRate, run), backRate, backWeight)
        let length = min(lerp(2.35, 4.1, run), max(0.62, pace / frequency))
        let desired = localVelocity / max(0.7, frequency)
        let reverse = desired * min(1, 2.30 / max(0.001, simd_length(desired)))
        backStride += (reverse - backStride) * damp(22, dt)
        pose.backing = backWeight
        pose.backwardStride = backStride
        stride += (length - stride) * damp(24, dt)
        let actualStride = simd_distance(center,before) / unit / boundDistance
        let phaseStep = lerp(frequency * dt * smooth(0, 0.8, walk),actualStride,smooth(0.48,0.90,run))
        travel = (travel + phaseStep).truncatingRemainder(dividingBy: 1)

        pose.time = time
        pose.energy = o.energy
        pose.turn = min(1, max(-1, yawSpeed * 0.11))
        if pose.activity.performance.pursuit != nil {
            pose.tailSide = pose.activity.side
        } else if pose.boxDepth <= 0.001 && max(pose.sit,pose.tailRest.x,pose.sleep) < 0.02 {
            // The hips turn first. Never flip the upright tail across
            // the box while it is still caught on the lip.
            pose.tailSide = sin(yaw) > 0 ? -1 : 1
        }
        pose.bend = bend
        pose.stride = stride
        pose.brake = braking
        pose.look = look
        if t < 0.75 {
            let spin = tau + wrap(0.35 - fallHeading)
            pose.yaw = fallHeading + spin * smooth(0, 0.75, t)
        } else if t < 3.02 {
            pose.yaw = 0.35 + wrap(yaw - 0.35) * smooth(2.30, 3.02, t)
        } else {
            pose.yaw = yaw
        }
        pose.look *= 1 - dazed
        pose.phase = travel
        pose.walk = walk * ready * (1 - pose.sleep) * (1 - pose.grip * 0.52)
        let act = pose.activity.performance
        if let anchor=guide?.ledgeAnchor {
            pose.activity.performance.landingOffset=(anchor-center)/unit
        }
        pose.walk *= 1-max(act.launch,act.leap,act.land,act.crouch)
        pose.run = run
        pose.left = tapL * ready * (1 - pose.grip)
        pose.right = tapR * ready * (1 - pose.grip)
        pose.hop = max(0, jump) * ready * (1 - pose.grip)
        pose.stretch = wake * ready
        pose.tuck = tuck
        pose.roll = rollT < 1 ? wheel.rollSign * tau * smooth(0.085, 0.92, rollT) : 0
        let freePaws = 1 - max(pose.grip,pose.hop,pose.left,pose.right,pose.sleep,pose.stretch)
        let planted = 1 - smooth(0.24,1.12,speed)
        pose.wheelPaw = wheel.paws(at:time,available:ready*freePaws*planted)
        // Set down the last turning foot during anticipation, before the other lifts.
        let pivotWeight = 1-smooth(0,0.60,pose.wheelPaw.focus)
        pose.walk *= pivotWeight
        pose.dazed = dazed
        pose.fall = down
        pose.leftAge = leftAt == hopAt ? leftAge - (0.45 - PawBeat.contact) : leftAge
        pose.rightAge = rightAt == hopAt ? rightAge - (0.45 - PawBeat.contact) : rightAge
        pose.happy = max(wake * 0.9, pose.sit * smooth(0.92, 1.0, sin(time * 0.75)) * 0.25)
        let yawn: Float = quietWake ? 0 : 0.83 * window(wakeAge,0.215,0.412,0.50,0.695) * ready
        pose.mouthOpen = max(yawn,pose.hop * 0.45)

        // Volume-preserving squash & stretch driven by motion energy.
        let gaitBounce = -cos(travel * tau * 2) * 0.026 * pose.walk * (1 - run)
            + sin(travel * tau - 0.35) * 0.075 * pose.walk * run
        let hopSquash = -0.14 * hopPrep + 0.14 * pose.hop - 0.13 * hopLand
        let rollSquash = -0.09 * tuck
        let napSquash = -0.075 * pose.sleep + 0.018 * sin(time * 2.04) * pose.sleep
        let brakeSquash = -0.065 * braking - 0.052 * pose.pawPress + 0.026 * pose.pawLift
        pose.squash = min(1.24, max(0.78, 1.0 + gaitBounce + hopSquash + rollSquash + napSquash + brakeSquash))

        if let performance {
            pose.expression = performance.face
            pose.slowBlink = max(pose.slowBlink,performance.blink)
        } else {
            companion?.dress(&pose,cue:&cue,options:o)
        }
        pose.touchedEar = .zero
        stroke.apply(&pose)
        if delivery.active && !yieldingTail && !turningForMessage && !shield && !waking &&
            guide?.pace == 0 && trip == nil {
            delivery.perform(dt,center:center,unit:unit,pose:&pose,cue:&cue,options:o)
        }
        if covering {
            // Settle first, close the eyes, then raise the two paws in
            // succession. Releasing focus reverses from the current frame.
            let ready = chaseBreak == nil && currentLure == nil && companion?.busy != true && pose.sit > 0.53 && abs(yaw) < 0.40 &&
                        pose.walk < 0.25 && max(pose.stretch,pose.dazed,pose.tuck,pose.hop) < 0.05
            pose.coverEyes = sat(pose.coverEyes + dt * (protectedInput && ready ? 1.78 : -2.34))
            pose.slowBlink = max(pose.slowBlink,smooth(0,0.29,pose.coverEyes))
        }
        feet.advance(dt, center:center, unit:unit, pivot:onPath || wheelFacing != nil,
                     settling:settlingPaws, pose:&pose)
        pose.plantWeight *= (1-act.brace)*pivotWeight
        pose.footBob *= pivotWeight
        pose.weightShift *= pivotWeight
        if act.leap+act.launch > 0 { pose.plantWeight *= 1-smooth(0.01,0.33,act.leap+act.launch) }
        pose.gallop.advance(center:center,unit:unit,phase:travel,yaw:yaw,velocity:velocity,stride:boundDistance,
            weight:pose.run*pose.walk*ready*(1-pose.grip)*(1-pose.hop))
        let previousSeat = pose.tailRest.x
        tail.advance(dt, heading: yaw, canter: pose.walk * run, pose: &pose)
        // A long plume takes longer to settle than the body. Rapid sits
        // (e.g. covering the eyes) should not pull it straight to the floor.
        if living != nil && o.resolvedAppearance.tailStyle == .long {
            pose.tailRest.x = min(previousSeat+1.78*dt,pose.tailRest.x)
        }
        let canLook = context.pointer == .arrow && pointerButtons == 0 && !dragging && !playing && !waking
        let unoccupied = !independent && crossing == nil && !entering
        let scene = pastime
        living?.advance(dt,pose:&pose,local:(mouse-center)/unit,step:pointerStep/unit,options:o,
            idle:unoccupied,available:canLook,
            active:scene,protected:shield || delivery.active || trip != nil,time:time)
        if waking && wakeAge < 0.33 && pose.coverEyes <= 0 {
            pose.expression.rest = sleepPosture.waking(at:wakeAge)
        } else if !waking {
            sleepPosture = pose.sleep > 0.05 ? pose.expression.rest : RestDetails()
        }
        if projectTail != nil && (unoccupied || relaxed) && !shield && !delivery.active && trip == nil {
            handGames.apply(time,pose:&pose,options:o)
        }
        // Input, a recall or a new scene takes priority immediately. Only
        // the free links of a displaced tail keep their old directions.
        if let projectTail, !pose.expression.guarding {
            if let guarded, pose.expression.guardTail == .zero, pose.expression.offered == 0 {
                pose.expression.release = TailRelease(links:projectTail(guarded,o).links,yaw:guarded.yaw,age:dt)
            } else if var release = shown.release, release.age+dt < TailRelease.duration {
                release.age += dt
                pose.expression.release = release
            }
        }
        pointerSpace.apply(to:&pose,cursor:mouse,center:center,unit:unit,role:context.pointer,
                           pressed:guestPressed || pointerButtons != 0 || held != 0,busy:independent || detached,teasing:playing)
    }
}
