import Foundation
import simd

// Coordinates in macOS points, y up. Ground plane in model space uses +z toward viewer.
struct Motion {
    private var companion: Companion?
    private(set) var topStage: TopStage
    private(set) var onTop = false
    private(set) var effectiveSize = Options().size
    var worldActor: WorldActor? { topStage.worldActor }
    init(companionSeed: UInt64? = nil) {
        companion = companionSeed.map { Companion(seed:$0) }
        topStage = TopStage(seed:companionSeed ?? 1)
    }
    mutating func triggerTop(_ scenario: TopScenario) { topStage.trigger(scenario) }
    var independent: Bool { onTop || companion?.busy == true }
    var pastime: Pastime? { companion?.action }
    var invited: Bool { companion?.invited == true }
    mutating func invite(_ value: Bool) { companion?.invite(value) }
    var wantsKeys: Bool { companion?.wantsKeys == true }
    mutating func recall() {
        topStage.reset()
        companion?.recall()
    }
    mutating func key(caret: V2?, glyph: UInt8 = 0, shifted: Bool = false) {
        if onTop { topStage.onKeyBeat(); return }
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
    private var riseUntil: Float = -20
    private var wakeOrigin = V2.zero
    private var pendingPawSound: Float?
    private static let wakeLength: Float = 0.96
    private var waking: Bool { time < wakeAt + Self.wakeLength }
    private var rollAt: Float = -20
    private var scrollUntil: Float = -20
    private var rollSign: Float = 1
    private var pendingSign: Float = 1
    private var lastScroll: Float = -20
    private var speed: Float = 0
    private var yawSpeed: Float = 0
    private var aim: Float = 0
    private var walk: Float = 0
    private var look: Float = 0
    private var stillFor: Float = 0
    private var bearing = V2.zero
    private var driveSpeed: Float = 0
    private var pelvisAngle: Float = 0
    private var landingAngle: Float = 0
    private var stride: Float = 1.5
    private var braking: Float = 0
    private var tail = TailDynamics()
    private var feet = Footsteps()
    private var turnOrigin: V2?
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
        if independent && companion?.resting != true { return 60 }
        if pose.sleep > 0.999 && idle > 2 { return 12 }
        return idle > 3.2 && simd_length(velocity) < 0.5 && time - fallAt > 3.5 ? 30 : 120
    }

    mutating func place(at mouse: V2, _ opts: Options) {
        effectiveSize = opts.size
        companion?.relocate(at:time)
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
        turnOrigin = nil
        velocity = .zero
        lastDirection = .zero
        changes.removeAll()
        shakePath = 0
    }

    mutating func arouse() {
        if pose.sleep > 0.35 && idle > 1 && !waking {
            wakeAt = time
            wakeDepth = pose.sleep
            wakeSprawl = pose.sprawl
            wakeOrigin = lastMouse ?? center
            riseUntil = time + Self.wakeLength
            cue = .wake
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
            let when = max(time, wakeAt + Self.wakeLength)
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

    mutating func scroll(_ delta: Float, enabled: Bool) {
        guard time >= (companion?.ignoreWheelUntil ?? 0), abs(delta) > 0.01 else { return }
        if independent { companion?.pointerRequest(at:time); return }
        arouse()
        guard enabled && time - fallAt > 3 && !dragging else { return }
        pendingSign = delta > 0 ? 1 : -1
        scrollUntil = max(time, wakeAt + Self.wakeLength) + 0.14
        if !waking && time - rollAt >= 0.64 {
            rollAt = time
            rollSign = pendingSign
            if time - lastScroll > 0.38 { cue = .rumble }
        }
        lastScroll = time
    }

    // Measure reversals rather than absolute cursor speed so a one-way fling never trips her.
    private mutating func sense(_ delta: V2, dt: Float, enabled: Bool) {
        let len = simd_length(delta)
        guard len > 0.25 else { return }
        arouse()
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
                    rollAt = -20
                    scrollUntil = -20
                    cue = .dazed
                    changes.removeAll()
                }
            }
            lastDirection = dir
            shakePath += len
        }
    }

    mutating func step(_ seconds: Float, mouse: V2, bounds: V4, options o: Options, perch: PerchZones? = nil) {
        if seconds > 1.0 / 38 {
            let total = min(seconds, 0.12)
            let n = Int(ceil(total * 60))
            let start = lastMouse ?? mouse
            for i in 1...n {
                step(total / Float(n), mouse: start + (mouse - start) * (Float(i) / Float(n)),
                     bounds:bounds,options:o,perch:perch)
            }
            return
        }
        let dt = max(seconds, 0.001)
        if lastMouse == nil { place(at: mouse, o) }
        let dtMouse = max(dt, stillFor + dt)
        let delta = mouse - (intentMouse ?? mouse)
        let distanceMoved = simd_length(delta)
        var moved = distanceMoved >= 0.48
        let wasWaking = waking
        time += dt
        idle += dt
        let unit = o.unit
        let safe = held == 0 && !dragging && !waking && time - rollAt > 0.85 &&
                   time - fallAt > 3.25 && time - max(leftAt,rightAt) > 0.58 &&
                   speed < 0.38 && !moved && stillFor > 0.2
        let visit = !onTop && safe && o.habits.independent && o.top.scope == .both && o.top.hasZone &&
                    perch != nil && !(o.top.hideInFullscreen && perch?.menuBarHidden == true) &&
                    companion?.wantsTopVisit(now:time,idle:idle) == true
        effectiveSize = o.size
        if topStage.step(dt,mouse:mouse,startX:center.x,options:o,perch:perch,visit:visit,pose:&pose,cue:&cue) {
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
            yaw = pose.yaw
            lastMouse = mouse
            intentMouse = mouse
            idle = 0
            return
        }
        if onTop {
            onTop = false
            pose = Pose()
            place(at:mouse,o)
            moved = false
        }
        let midStretch = waking
        let guide = companion?.guide(dt,now:time,mouse:mouse,center:center,yaw:yaw,
                                     bounds:bounds,options:o,idle:idle,safe:safe,
                                     sleeping:pose.sleep > 0.65,waking:midStretch)
        if let guide {
            if guide.rest == 0 && idle > 1 { arouse() }
            idle = guide.rest
            moved = false
            intentMouse = mouse
            lastDirection = .zero
            shakePath = 0
            changes.removeAll(keepingCapacity:true)
            let wasCalling = pose.activity.calling
            pose.activity = companion?.art ?? ActivityPose()
            if !wasCalling && pose.activity.calling { cue = .yowl }
        }
        pose.opacity = companion?.opacity ?? 1
        if moved {
            sense(delta, dt: dtMouse, enabled: o.stumbles)
            intentMouse = mouse
        }
        lastMouse = mouse
        drag(to: mouse)
        if held != 0 || waking { idle = 0 }
        let cursorRate = moved ? distanceMoved / (dt * unit) : 0
        driveSpeed += (min(46, cursorRate) - driveSpeed) * damp(14, dt)

        if let guide {
            stillFor = 0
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
            if hopAt == wakeAt + Self.wakeLength { cue = .hop }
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
            if !slow || dragging || separation > 3.25 || (!touching && alignment > 0.34) {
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
        retreatAge = retreating ? retreatAge + dt : 0
        if let soundTime = pendingPawSound, time >= soundTime {
            if !dragging && time - fallAt > 3 { cue = .pat }
            pendingPawSound = nil
        }

        let t = time - fallAt
        let down = window(t, 0.35, 0.84, 2.10, 2.84)
        let dazed = window(t, 0, 0.25, 2.28, 3.05)
        if !waking && time - rollAt >= 0.64 && time < scrollUntil && o.rolls {
            if wasWaking { cue = .rumble }
            rollAt = time
            rollSign = pendingSign
        }
        let rollT = sat((time - rollAt) / 0.64)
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
        let lay = smooth(o.sleepDelay - 1.7, o.sleepDelay, idle)
        pose.sleep = max(lay, pose.sleep * exp(-dt * (waking ? 12 : 6.8)))
        pose.sit += (rest * (1 - pose.sleep) - pose.sit) * damp(idle < 1 ? 15 : 6.5, dt)
        pose.grip += ((dragging && !waking ? 1 : 0) - pose.grip) * damp(17, dt)
        // The eyes open first. The torso stays low until the forepaws reach,
        // then the back rounds as the cat gathers her feet to depart.
        let wakeAge = time - wakeAt
        let wake = window(wakeAge, 0.066, 0.326, 0.545, 0.852)
        pose.drowsy = wakeDepth * (1 - smooth(0.10,0.315,wakeAge)) * ready
        pose.gather = window(wakeAge,0.555,0.784,0.813,Self.wakeLength) * ready
        pose.tailRise = sat((wakeAge - 0.008) / 0.47)
        pose.tailCurl = wakeDepth * ready
        // Relax onto one side only after dozing off. A wake-up midway through
        // the roll starts at that exact pose and gathers the legs before launch.
        if o.coat.longHair {
            let relax = smooth(o.sleepDelay + 0.16, o.sleepDelay + 1.32, idle)
            pose.sprawl = max(relax, wakeSprawl * (1 - smooth(0, 0.32, wakeAge))) * ready
        } else {
            pose.sprawl = 0
        }
        let launch = smooth(riseUntil, riseUntil + 0.18, time)

        let roomRight = (bounds.z - mouse.x) / unit
        let home: Float = roomRight < 2.76 ? 0.67 : -0.67
        let sweep = wrap(home - landingAngle)
        // Plan the return once from the actual stop. Changing yaw no longer
        // drags the entire body along the projected offset of its forepaws.
        let wait: Float = retreating ? 0.73 : 0.61
        let homeOffset = V2(-sin(home)*1.66,1.17+0.68*cos(home))
        if moved || held != 0 || waking || stillFor < wait { turnOrigin = nil }
        if turnOrigin == nil && held == 0 && stillFor >= wait {
            let start = (center - mouse) / unit
            turnOrigin = start
            pathStart = wait
            pathAngle = atan2(start.y,start.x)
            pathSweep = wrap(atan2(homeOffset.y,homeOffset.x) - pathAngle)
            let span = max(abs(sweep),abs(pathSweep))
            pathDuration = min(retreating ? 1.15 : 0.85, 0.385 + 0.171 * span + (retreating ? 0.365 : 0))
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
        let angularError = wrap(aim - yaw)
        let rateLimit: Float = guide != nil ? 4.35 : onPath ? 7.1 : 13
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
        let sideRoom: Float = o.coat.longHair ? 2.96 : 2.40
        let margin = V2(min(unit * sideRoom, (bounds.z - bounds.x) * 0.45), min(unit * 2.24, (bounds.w - bounds.y) * 0.45))
        let low = V2(bounds.x, bounds.y) + margin
        let top = min(2.83 * unit, (bounds.w - bounds.y) * 0.45)
        let high = V2(bounds.z - margin.x, bounds.w - top)
        let facing = yaw - bend * 0.22
        let backView = smooth(-0.38, 1.14, -cos(facing))
        let lateral = 1.66 + 0.46 * smooth(-0.49, 0.33, -cos(facing)) - pose.grip * 0.28
        let floorY = 1.17 + 0.68 * cos(facing) - pose.grip * 0.16 - 2.49 * backView
        let footOffset = V2(-sin(facing) * lateral, floorY)
        var goal = simd_clamp(mouse + footOffset * unit, low, high)
        if let start = turnOrigin {
            let angle = pathAngle + pathSweep * pivot
            let radius = lerp(simd_length(start),simd_length(homeOffset),pivot)
            let arc = V2(cos(angle),sin(angle)) * radius
            goal = simd_clamp(mouse + arc * unit, low, high)
        }
        if let guide { goal = simd_clamp(guide.goal, low, high) }
        let before = center
        let deltaToGoal = goal - center
        let distance = simd_length(deltaToGoal)
        let response = lerp(10.5, 18.5, o.energy)
        let limit = lerp(26, 48, o.energy) * unit + max(0, distance - unit * 7) * 4
        var step = min(limit * dt, distance * damp(response, dt))
        if let guide {
            step = min(distance, unit * guide.pace * dt)
        } else if onPath {
            step = min(distance,unit * dt * (pathDuration > 0.85 ? 5.65 : 7.98))
        } else if retreating {
            // The toy can touch or pass over her. Give up some of the normal gap,
            // watch first, then take short steps at the cat's own pace.
            let intrusion = max(0, distance / unit - 0.87 * (1 - returning))
            let backPace = smooth(0.16, 0.42, retreatAge) * (0.65 + 0.32 * o.energy)
            let yieldSpeed = min(backPace, intrusion * 3.2)
            let rejoin = lerp(3.65, 9.1, smooth(0.1, 1.0, abs(sweep)))
            step = min(step, lerp(yieldSpeed, rejoin, returning) * unit * dt)
        }
        step *= (1 - down) * launch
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
        walk += (locomotion - walk) * damp(locomotion > walk ? 19 : 13, dt)
        let chase = max(driveSpeed * 1.24 + 1.8, max(0, distance / unit - 1.34) * 9)
        let gallop = onPath ? 0 : smooth(4.15, 8.9, min(speed, chase)) * (1 - pivot) * (1 - backWeight)
        run += (gallop - run) * damp(gallop > run ? 12 : 7.8, dt)

        let pace = max(speed, abs(yawSpeed) * 0.42)
        // Snappy bouncy gait rates matching the playful sticker feel.
        let walkingRate = min(1.88, max(1.06, 1.12 + 0.135 * pace))
        let boundingRate = 2.18 + 0.48 * smooth(7, 24, pace)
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
        let phaseStep = frequency * dt * smooth(0, 0.8, walk)
        travel = (travel + phaseStep).truncatingRemainder(dividingBy: 1)

        pose.time = time
        pose.energy = o.energy
        pose.turn = min(1, max(-1, yawSpeed * 0.11))
        if max(pose.sit, pose.sleep) < 0.02 { pose.tailSide = sin(yaw) > 0 ? -1 : 1 }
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
        pose.run = run
        pose.left = tapL * ready * (1 - pose.grip)
        pose.right = tapR * ready * (1 - pose.grip)
        pose.hop = max(0, jump) * ready * (1 - pose.grip)
        pose.stretch = wake * ready
        pose.tuck = tuck
        pose.roll = rollT < 1 ? rollSign * tau * smooth(0.085, 0.92, rollT) : 0
        pose.dazed = dazed
        pose.fall = down
        pose.leftAge = leftAt == hopAt ? leftAge - (0.45 - PawBeat.contact) : leftAge
        pose.rightAge = rightAt == hopAt ? rightAge - (0.45 - PawBeat.contact) : rightAge
        pose.happy = max(wake * 0.9, pose.sit * smooth(0.92, 1.0, sin(time * 0.75)) * 0.25)
        pose.mouthOpen = max(0.83 * window(wakeAge,0.215,0.412,0.50,0.695) * ready, pose.hop * 0.45)

        // Volume-preserving squash & stretch driven by motion energy.
        let gaitBounce = -cos(travel * tau * 2) * 0.026 * pose.walk * (1 - run)
            + sin(travel * tau - 0.35) * 0.075 * pose.walk * run
        let hopSquash = -0.14 * hopPrep + 0.14 * pose.hop - 0.13 * hopLand
        let rollSquash = -0.09 * tuck
        let napSquash = -0.075 * pose.sleep + 0.018 * sin(time * 2.04) * pose.sleep
        let brakeSquash = -0.065 * braking - 0.052 * pose.pawPress + 0.026 * pose.pawLift
        pose.squash = min(1.24, max(0.78, 1.0 + gaitBounce + hopSquash + rollSquash + napSquash + brakeSquash))

        feet.advance(dt, center:center, unit:unit, pivot:onPath, pose:&pose)
        tail.advance(dt, heading: yaw, canter: pose.walk * run, pose: &pose)
    }
}
