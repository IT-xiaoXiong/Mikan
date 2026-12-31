import AppKit
import QuartzCore

private final class Overlay: NSPanel {
    init(size: CGFloat) {
        super.init(contentRect: NSRect(x:0,y:0,width:size,height:size),
                   styleMask:[.borderless,.nonactivatingPanel], backing:.buffered,defer:false)
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        isMovable = false
        animationBehavior = .none
        level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue + 2)
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        isExcludedFromWindowsMenu = true
        isRestorable = false
        acceptsMouseMovedEvents = false
        setAccessibilityElement(false)
    }
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class Pointer {
    private var marker: CALayer?
    private var hiddenByUs = false
    private var style = 0
    private var last = NSPoint(x:-99999,y:-99999)
    private(set) var fallback = false

    func reset() {
        if hiddenByUs { CGDisplayShowCursor(CGMainDisplayID()); hiddenByUs = false }
        marker?.removeFromSuperlayer()
        marker = nil
        style = 0
        fallback = false
        last = NSPoint(x:-99999,y:-99999)
    }

    func track(_ p: NSPoint, _ cursor: Int, in host: NSPanel) {
        guard cursor != 0 || style != 0 else { return }
        let local = NSPoint(x: p.x - host.frame.minX, y: p.y - host.frame.minY)
        if style != cursor {
            reset()
            guard cursor != 0 else { return }
            let image = NSImage(size:NSSize(width:48,height:48),flipped:false) { _ in
                let dark = NSColor(red:0.20, green:0.12, blue:0.16, alpha:1)
                let orange = NSColor(red:1, green:0.53, blue:0.21, alpha:1)
                if cursor == 2, let icon = NSImage(systemSymbolName:"pawprint.fill", accessibilityDescription:nil) {
                    let rect=NSRect(x:30,y:30,width:16,height:16)
                    let config = NSImage.SymbolConfiguration(paletteColors:[dark])
                    let edge = NSImage.SymbolConfiguration(paletteColors:[.white])
                    for i in 0..<12 {
                        let a=CGFloat(i)*CGFloat.pi/6
                        icon.withSymbolConfiguration(edge)?.draw(in: rect.offsetBy(dx:1.5*cos(a),dy:1.5*sin(a)))
                    }
                    icon.withSymbolConfiguration(config)?.draw(in:rect)
                }
                // Only the thin ring surrounds the exact click point.
                // Its hollow center keeps a small close glyph legible.
                let ring=NSBezierPath(ovalIn:NSRect(x:18.5,y:18.5,width:11,height:11))
                for (width,color) in [(4.0,NSColor.white),(3.0,dark),(1.6,orange)] {
                    color.setStroke()
                    ring.lineWidth=width
                    ring.stroke()
                }
                return true
            }
            guard let root = host.contentView?.layer, host.isVisible else { return }
            let icon = CALayer()
            icon.contentsScale = host.backingScaleFactor
            icon.bounds = CGRect(origin:.zero,size:image.size)
            var rect = icon.bounds
            guard let cg = image.cgImage(forProposedRect:&rect,context:nil,hints:nil) else { return }
            icon.contents = cg
            icon.position = local
            icon.zPosition = 1
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            root.addSublayer(icon)
            CATransaction.commit()
            CATransaction.flush()
            marker = icon
            style = cursor
            if CGDisplayHideCursor(CGMainDisplayID()) == .success {
                hiddenByUs = true
            } else {
                fallback = true
            }
        }
        if cursor != 0 && local != last {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            marker?.position = local
            CATransaction.commit()
            last = local
        }
    }
    deinit { reset() }
}

private extension NSPoint {
    var vector: V2 { V2(Float(x),Float(y)) }
}

extension NSRect {
    var edges: V4 { V4(Float(minX),Float(minY),Float(maxX),Float(maxY)) }
}

private extension NSScreen {
    func perchZones(icon: NSRect?) -> PerchZones {
        let f = frame
        let menuH = max(0,f.maxY - visibleFrame.maxY)
        let inset = safeAreaInsets.top
        let left: NSRect? = auxiliaryTopLeftArea
        let right: NSRect? = auxiliaryTopRightArea
        let own = icon.flatMap { f.intersects($0) ? $0.edges : nil }
        if inset > 0, let left, let right, !left.isEmpty, !right.isEmpty {
            let notch = V4(Float(left.maxX),Float(left.minY),Float(right.minX),Float(f.maxY))
            return PerchZones(barMinY:Float(f.maxY-inset),barMaxY:Float(f.maxY),barHeight:Float(inset),
                              notch:notch,leftZone:left.edges,trayZone:right.edges,
                              ownStatusIcon:own,menuBarHidden:menuH < 1)
        }
        let split = Float(f.minX + 0.65*f.width)
        let bottom = Float(f.maxY-menuH), top = Float(f.maxY)
        return PerchZones(barMinY:bottom,barMaxY:top,barHeight:Float(menuH),notch:nil,
                          leftZone:V4(Float(f.minX),bottom,split,top),trayZone:V4(split,bottom,Float(f.maxX),top),
                          ownStatusIcon:own,menuBarHidden:menuH < 1)
    }
}

final class Desktop: NSObject {
    private let panel = Overlay(size:160)
    let reminders: ReminderCenter
    private let pet: PetView
    private let renderer: Renderer
    // A guest cannot cross displays. The same secondary surface serves
    // either the second cat or the continuation of a crossing on one Space.
    private var seam: (panel: Overlay, view: PetView, guest: Bool)?
    private let pointer = Pointer()
    private let typing = Typing()
    var hasOwnPlans: Bool { motion.independent }
    var statusIconFrame: (() -> NSRect?)?
    func triggerTop(_ scenario: TopScenario) {
        motion.triggerTop(scenario)
        if running { frame() }
    }
    func recall() { motion.recall() }
    func play(_ kind: Pastime) {
        if kind == .perch { hints.invalidate() }
        motion.play(kind)
        if motion.topStage.requested && running { frame() }
    }
    func lure(_ kind: Lure?) {
        if let kind { motion.lure(kind) } else { motion.putToysAway() }
    }
    func together(_ game: Invitation) { motion.together(game) }
    var guestID: String? { motion.guestID }
    @discardableResult func visit(_ guest: Options) -> Bool {
        guard running, motion.visit(guest,resident:options) else { return false }
        frame()
        return true
    }
    func endVisit() {
        motion.endVisit()
        if seam?.guest == true { retireSeam() }
    }
    var currentLure: Lure? { motion.currentLure }
    var reportTyping: ((LetterState) -> Void)?
    var reportTop: ((Bool) -> Void)?
    private var reportedTop = false
    private var hints = DesktopHints()
    var invited: Bool { motion.invited }
    func invite() { motion.invite(!motion.invited) }
    private var motion = Motion()
    private var lastNote: UInt32 = 0
    private var lifeID = ""
    private var clockDue: CFTimeInterval = 0

    private func syncDay(_ now: CFTimeInterval) {
        let id = options.appearanceIdentity
        let changed = id != lifeID
        guard changed || now >= clockDue else { return }
        clockDue = now+45
        let date = Date()
        let stamp = Int(date.timeIntervalSince1970/3600)
        if changed {
            lifeID = id
            #if MIKAN_QA
            lastNote = 0
            #else
            lastNote = UInt32(clamping:UserDefaults.standard.integer(forKey:LifeNote.storageKey(id)))
            #endif
            motion.restoreLife(lastNote,id:id,stamp:stamp)
        }
        motion.clock(hour:Calendar.autoupdatingCurrent.component(.hour,from:date),stamp:stamp)
    }

    private func rememberDay() {
        let current = motion.lifeNote
        guard current != lastNote, !lifeID.isEmpty else { return }
        lastNote = current
        #if !MIKAN_QA
        UserDefaults.standard.set(Int(current),forKey:LifeNote.storageKey(lifeID))
        #endif
    }
    private var lastFreePointer: V2?
    private let sounds = Foley()
    private let power = PowerMonitor()
    var lowPowerCap30 = false {
        didSet { if running && lowPowerCap30 != oldValue { schedule(motion.fps) } }
    }
    private var handlers = [Any]()
    private var clock: Timer?
    private var link: AnyObject?
    private var running: Bool { tickRate > 0 }
    private var tickRate = 0
    private var previous: CFTimeInterval = 0
    private var paused = false
    private var asleep = false
    private var display: NSScreen?
    private(set) var framesSubmitted = 0
    private(set) var options: Options
    var cursorFallback: Bool { pointer.fallback }

    init(_ renderer: Renderer, options: Options, reminders: ReminderCenter) {
        self.reminders = reminders
        self.options = options
        self.renderer = renderer
        pet = PetView(renderer, onDesktop:true)
        super.init()
        power.changed = { [weak self] in
            guard let self, self.running && self.lowPowerCap30 else { return }
            self.schedule(self.motion.fps)
        }
        panel.contentView = pet
        typing.beat = { [weak self] point,glyph,shifted in
            guard let self else { return }
            let localPoint = point.flatMap { p in
                self.display?.frame.contains(CGPoint(x:CGFloat(p.x),y:CGFloat(p.y))) == true ? p : nil
            }
            self.motion.key(caret:localPoint,glyph:glyph,shifted:shifted)
        }
        typing.protect = { [weak self] in self?.motion.protectInput($0) }
        typing.clear = { [weak self] in self?.motion.hideLetters() }
        typing.changed = { [weak self] in self?.reportTyping?($0) }
        typing.endInput = { [weak self] in self?.motion.endInput() }
        let hub=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            hub.addObserver(self,selector:#selector(suspend),name:name,object:nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            hub.addObserver(self,selector:#selector(wake),name:name,object:nil)
        }
        hub.addObserver(self,selector:#selector(spaceDidChange),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(reconfigure),
             name:NSApplication.didChangeScreenParametersNotification,object:nil)
    }

    func configure(_ new: Options) {
        if options.habits != new.habits { typing.stop() }
        options = new
        if !new.sounds { sounds.stop() }
        // Only start() installs the input monitors and seeds a companion.
        // An options change at launch must not bootstrap a bare frame loop.
        if running && !paused && !asleep { frame() }
    }

    func setPaused(_ value: Bool) {
        paused = value
        if value || asleep { stop() } else { start() }
    }
    @objc private func suspend() { asleep = true; stop() }
    @objc private func wake() { asleep = false; if !paused { start() } }
    @objc private func reconfigure() {
        retireSeam()
        pointer.reset()
        pet.discardPendingFrames()
        display = nil
        if running { frame() }
    }
    @objc private func spaceDidChange() {
        if running {
            panel.orderFrontRegardless()
            motion.context.window = nil
            motion.context.editor = nil
            hints.invalidate()
        }
    }

    func start() {
        guard !running && !asleep && !paused else { return }
        previous = CACurrentMediaTime() - 1.0/60
        reminders.resume()
        motion = Motion(companionSeed:UInt64.random(in:0...UInt64.max),live:true,projectTail:Rig.projectTail)
        lifeID = ""
        display = nil
        let events: NSEvent.EventTypeMask = [.leftMouseDown,.leftMouseUp,.rightMouseDown,.rightMouseUp,
            .otherMouseDown,.otherMouseUp,.scrollWheel,.leftMouseDragged,.rightMouseDragged,.otherMouseDragged,.mouseMoved]
        if let global = NSEvent.addGlobalMonitorForEvents(matching:events,handler:{ [weak self] e in
            #if MIKAN_QA
            // The AppKit input fixture owns its event stream. A real wheel
            // gesture must not consume the fixture's next random choice.
            if self?.checkInput == true { return }
            #endif
            self?.handle(e)
        }) { handlers.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching:events,handler:{ [weak self] e in
            self?.handle(e)
            return e
        }) { handlers.append(local) }
        schedule(60)
        frame()
    }

    func stop() {
        reminders.suspend()
        motion.endVisit()
        retireSeam()
        typing.stop()
        pointer.reset()
        pet.discardPendingFrames()
        panel.orderOut(nil)
        clock?.invalidate()
        clock = nil
        if #available(macOS 14, *) { (link as? CADisplayLink)?.invalidate() }
        link = nil
        tickRate = 0
        handlers.forEach { NSEvent.removeMonitor($0) }
        handlers.removeAll()
        sounds.stop()
    }

    @objc private func refresh() { frame() }
    private func schedule(_ targetFps: Int) {
        let maxFps = max(60, min(120, display?.maximumFramesPerSecond ?? 60))
        let fps = DeskRules.renderRate(min(targetFps,maxFps),cap:lowPowerCap30,conserving:power.conserving)
        guard tickRate != fps else { return }
        tickRate = fps
        if #available(macOS 14, *) {
            // Keep a single CADisplayLink alive and only adjust its rate range to avoid recreation hitches.
            let minFps = Float(fps >= 60 ? max(30, fps / 2) : fps)
            let range = CAFrameRateRange(minimum: minFps, maximum: Float(fps), preferred: Float(fps))
            if let existing = link as? CADisplayLink {
                existing.preferredFrameRateRange = range
                return
            }
            clock?.invalidate()
            clock = nil
            let displayLink = panel.displayLink(target: self, selector: #selector(refresh))
            displayLink.preferredFrameRateRange = range
            displayLink.add(to: .main, forMode: .common)
            link = displayLink
            return
        }
        clock?.invalidate()
        let timer = Timer(timeInterval: 1 / Double(fps), repeats: true) { [weak self] _ in self?.frame() }
        timer.tolerance = fps < 30 ? 0.005 : 0.0005
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func handle(_ event: NSEvent) {
        guard running, event.window !== reminders.panel else { return }
        #if MIKAN_QA
        if simulate || (testPointer != nil && !checkInput) { return }
        let p=testPointer ?? NSEvent.mouseLocation
        if checkInput {
            switch event.type {
            case .leftMouseDown,.rightMouseDown,.otherMouseDown: observed.insert(event.buttonNumber)
            case .scrollWheel:
                if event.scrollingDeltaY != 0 { observed.insert(event.scrollingDeltaY > 0 ? 3 : 4) }
                if event.scrollingDeltaX != 0 { observed.insert(event.scrollingDeltaX > 0 ? 5 : 6) }
            default: break
            }
        }
        #else
        let p=NSEvent.mouseLocation
        #endif
        switch event.type {
        case .leftMouseDown,.rightMouseDown,.otherMouseDown:
            motion.button(event.buttonNumber,down:true,at:p.vector)
        case .leftMouseUp,.rightMouseUp,.otherMouseUp:
            motion.button(event.buttonNumber,down:false,at:p.vector)
        case .scrollWheel:
            if event.momentumPhase.isEmpty {
                // AppKit reports a leftward scroll as positive X. The shared
                // motion model uses positive X to the right, like RAWINPUT.
                motion.scroll(Float(event.scrollingDeltaY),horizontal:-Float(event.scrollingDeltaX),
                              enabled:options.rolls)
            }
        case .leftMouseDragged,.rightMouseDragged,.otherMouseDragged:
            motion.drag(to:p.vector)
        default: break
        }
        if options.cursor != 0 && panel.frame.contains(p) {
            pointer.track(p,motion.context.pointer == .arrow ? options.cursor : 0,in:panel)
        }
        if tickRate < 60 {
            // The time since the last sleeping frame predates this gesture.
            // Never skip the first part of an eyelid opening or a paw lift.
            previous = max(previous, CACurrentMediaTime() - 1.0/60)
            frame()
        }
    }

    private func retireSeam() {
        seam?.view.discardPendingFrames()
        seam?.panel.orderOut(nil)
        seam = nil
    }

    // macOS can clip a borderless window to a single Space. Render the same
    // skeleton in the adjoining display only while it straddles the seam.
    private func drawSeam(_ target: NSScreen?, side: CGFloat) {
        guard let target, let path=motion.crossing,
              path.signedDistance(motion.center) > -Float(side)*0.5 else {
            if seam != nil { retireSeam() }
            return
        }
        drawSecondary(frame:target.frame,center:motion.center+path.translation,side:side,
                      pose:motion.pose,appearance:options,guest:false)
    }

    private func drawSecondary(frame f: CGRect, center: V2, side: CGFloat, pose: Pose, appearance: Options, guest: Bool) {
        if let seam, seam.guest != guest { retireSeam() }
        if seam == nil {
            let panel=Overlay(size:side)
            let view=PetView(renderer,onDesktop:true)
            panel.contentView=view
            seam=(panel,view,guest)
        }
        guard let seam else { return }
        if seam.panel.frame != f {
            seam.view.discardPendingFrames()
            seam.panel.setFrame(f,display:false)
        }
        let rect=CGRect(x:CGFloat(center.x)-f.minX-side/2,y:CGFloat(center.y)-f.minY-side/2,
                        width:side,height:side)
        if !seam.panel.isVisible {
            if guest { seam.panel.order(.below,relativeTo:panel.windowNumber) }
            else { seam.panel.orderFrontRegardless() }
        }
        seam.view.draw(pose,options:appearance,frame:rect)
    }

    private func frame() {
        let now=CACurrentMediaTime()
        let dt=Float(now-previous)
        previous=now
        var mouse=NSEvent.mouseLocation
        #if MIKAN_QA
        if let testPointer { mouse=testPointer }
        if simulate, let f=display?.frame {
            let elapsed = now - testStart
            if checkPatience {
                let t = CGFloat(elapsed)*CGFloat.pi
                mouse=NSPoint(x:f.midX+min(f.width*0.38,562)*cos(t),y:f.midY+min(f.height*0.36,348)*sin(t))
            } else {
                mouse=NSPoint(x:f.midX+280*sin(elapsed*2.1),y:f.midY+112*cos(elapsed*2.96))
            }
            callbackTimes.append(now)
        }
        callbacks += 1
        #endif
        // Let an outing finish on its original screen. Always return the
        // system pointer if the user's mouse has crossed to another display.
        var target: NSScreen?
        if display == nil {
            display = NSScreen.screens.first(where:{ $0.frame.contains(mouse) }) ?? NSScreen.main
            motion.place(at:mouse.vector,options)
        } else if let source=display {
            if !source.frame.contains(mouse), motion.onTop || (!motion.independent && !motion.detached) {
                target=NSScreen.screens.first(where:{ $0.frame.contains(mouse) })
            }
            motion.route(from:source.frame.edges,to:target?.frame.edges,toward:mouse.vector,options:options)
            if let target {
                if let path=motion.crossing {
                    if path.signedDistance(motion.center) >= 0.5*canvasSpan*options.unit {
                        let position=motion.center+path.translation
                        motion.enterDisplay(at:position,mouse:mouse.vector)
                        display=target
                        hints.invalidate()
                    }
                } else if motion.onTop || options.top.scope == .topOnly {
                    display=target
                    motion.place(at:mouse.vector,options)
                }
            }
        }
        guard let display else { pointer.reset(); panel.orderOut(nil); return }
        let f=display.frame
        let perch = options.top.scope == .desktopOnly ? nil : display.perchZones(icon:statusIconFrame?())
        #if !MIKAN_QA
        let habits = options.habits
        let onTop = motion.onTop || options.top.scope == .topOnly
        typing.poll(now:now,enabled:onTop ? habits.typing : habits.canType,
                    letters:!onTop && habits.bubbles == .letters,showing:!onTop && motion.wantsKeys,
                    beatsOnly:onTop,strictInput:habits.strictInput)
        if !onTop {
            hints.update(&motion.context,now:now,checkWindow:motion.needsWindow(options),
                         bounds:f.edges,options:options,typing:typing)
        }
        #endif
        syncDay(now)
        reminders.advance(&motion,now:Date())
        // 面板附近的指针只操作气泡。保留上一次运动输入，避免误触菜单栏引起换边或中断剧本。
        let hovering = reminders.panel.isNear(mouse)
        if !hovering { lastFreePointer = mouse.vector }
        var motionPointer = lastFreePointer ?? mouse.vector
        if hovering, motion.onTop, let perch {
            motionPointer.y = min(motionPointer.y,perch.barMinY-38)
        }
        motion.step(dt,mouse:motionPointer,bounds:f.edges,options:options,perch:perch)
        rememberDay()
        let hasHat = options.activeCustomCat.map { $0.hat != .none } ?? (options.decoration != .none)
        reminders.layout(motion,screen:display,hasHat:hasHat,hovering:hovering)
        if reportedTop != motion.onTop {
            reportedTop = motion.onTop
            reportTop?(reportedTop)
        }
        #if !MIKAN_QA
        if !onTop && motion.onTop { typing.stop() }
        #endif
        #if MIKAN_QA
        if checkInput {
            let p=motion.pose
            if p.left>0.5 && p.right==0 { responses.insert(0) }
            if p.right>0.5 && p.left==0 { responses.insert(1) }
            if p.hop>0.45 { responses.insert(2) }
            if p.tuck>0.6 { recordWheel(7) }
            if p.wheelPaw.weight>0.6 {
                switch p.wheelPaw.direction {
                case .up: recordWheel(3)
                case .down: recordWheel(4)
                case .left: recordWheel(5)
                case .right: recordWheel(6)
                }
            }
        }
        if simulate && checkPatience {
            if let part=motion.breakPart, patienceSteps.last != part {
                print("sulk",part,"at",now-testStart)
                patienceSteps.append(part)
            }
            if patienceSteps.last == .relax && motion.breakPart == nil && motion.pose.run>0.62 {
                resumedChase = true
            }
        }
        observedFps.insert(motion.fps)
        #endif
        // Use global coordinates for motion and screen-local points for the layer.
        let side = CGFloat((motion.effectiveSize / 3.55 * canvasSpan).rounded())
        let rect = CGRect(x:CGFloat(motion.center.x) - f.minX - side/2,
                          y:CGFloat(motion.center.y) - f.minY - side/2,
                          width:side,height:side)
        #if MIKAN_QA
        let positionStart = CACurrentMediaTime()
        #endif
        if panel.frame != f {
            #if MIKAN_QA
            repositionCount += 1
            #endif
            pointer.reset()
            pet.discardPendingFrames()
            panel.setFrame(f, display:false)
        }
        #if MIKAN_QA
        positionCost.append((CACurrentMediaTime() - positionStart) * 1000)
        #endif
        if !panel.isVisible { panel.orderFrontRegardless() }
        var clip: CGRect?
        // 舒适大号和原尺寸由骨架对齐顶边，保留下沿探出的脚掌和下巴。
        if motion.onTop, options.top.sizeMode == .fitNotch, let perch {
            let height = CGFloat(perch.corridorHeight)
            clip = CGRect(x:0,y:f.height-height,width:f.width,height:height)
        }
        var actor = motion.worldActor
        actor?.position -= f.origin.vector
        var extra = motion.extraActor
        extra?.position -= f.origin.vector
        if pet.draw(motion.pose,options:options,frame:rect,clip:clip,actor:actor,extra:extra) { framesSubmitted += 1 }
        if let guest = motion.guestFrame {
            drawSecondary(frame:f,center:guest.center,side:side,pose:guest.pose,appearance:guest.options,guest:true)
        } else if target != nil || seam != nil { drawSeam(target,side:side) }
        if f.contains(mouse) { pointer.track(mouse,motion.context.pointer == .arrow ? options.cursor : 0,in:panel) }
        else { pointer.reset() }
        if let cue=motion.cue {
            motion.cue=nil
            if options.sounds { sounds.play(cue,options.volume,coat:options.coat) }
        }
        schedule(motion.fps)
        #if MIKAN_QA
        if simulate { renderCost.append((CACurrentMediaTime()-now)*1000) }
        #endif
    }

    #if MIKAN_QA
    var topScene: TopScenario? { motion.topStage.scene }
    var topScenario: TopScenario? { motion.topStage.scenario }
    var topSize: Float { motion.effectiveSize }
    var qaCenter: V2 { motion.center }
    var qaScriptStep: ScriptStep? { motion.delivery.runner.current }
    var qaPose: Pose { motion.pose }
    var qaScriptElapsed: Float { motion.delivery.runner.elapsed }
    var qaProp: WorldActor? { motion.worldActor }
    var qaParkedToy: WorldActor? { motion.extraActor }
    var qaToyPresented: Bool { pet.presentingExtra }
    var qaAnyPropPresented: Bool { pet.presentingAnyProp }
    var qaPairPresented: Bool { pet.presentingPair }
    var qaKeyboard: Float { motion.pose.activity.keyboard.reveal }
    var qaWorkPanel: WorkPanel { motion.pose.activity.workPanel }
    var qaVisible: Bool { panel.isVisible }
    var qaHasVisitorWindow: Bool { seam?.guest == true }
    var qaGuestPresented: Bool {
        guard let seam, seam.guest else { return false }
        return seam.panel.isVisible && seam.panel.ignoresMouseEvents && !seam.panel.canBecomeKey &&
            !seam.panel.isKeyWindow && !seam.panel.isOpaque && seam.view.presented >= 3
    }
    func qaRate(_ target: Int, conserving: Bool) -> Int {
        power.simulate(conserving)
        schedule(target)
        return tickRate
    }
    var passesClicks: Bool { panel.ignoresMouseEvents && !panel.canBecomeKey }
    var checkPatience = false
    private var patienceSteps = [ChaseBreak.Part]()
    private var resumedChase = false
    var patiencePassed: Bool {
        patienceSteps == [.protest,.leave,.relax] && resumedChase && passesClicks
    }
    private var testStart = 0.0
    private var callbackTimes: [CFTimeInterval] = []
    private var positionCost: [Double] = []
    private var renderCost: [Double] = []
    private var repositionCount = 0
    var simulate = false {
        didSet {
            testStart = CACurrentMediaTime()
            repositionCount = 0
            pet.presentationTimes.removeAll()
            pet.acquireCosts.removeAll()
            pet.encodeCosts.removeAll()
            positionCost.removeAll()
        }
    }
    func reportPacing() {
        func profile(_ label: String, _ samples: [Double]) {
            let sorted = samples.sorted()
            guard !sorted.isEmpty else { return }
            func p(_ fraction: Double) -> Double { sorted[Int(Double(sorted.count-1)*fraction)] }
            print(String(format:"%@ n=%d p50=%.2f p95=%.2f p99=%.2f max=%.2f ms >20ms=%d >33ms=%d",
                         label,samples.count,p(0.50),p(0.95),p(0.99),p(1),samples.filter{$0>20}.count,samples.filter{$0>33.33}.count))
        }
        func intervals(_ ticks: [Double]) -> [Double] {
            let sorted = ticks.sorted()
            return zip(sorted.dropFirst(),sorted).map { ($0-$1)*1000 }
        }
        profile("present",intervals(pet.presentationTimes.filter { $0 >= testStart }))
        profile("callback",intervals(callbackTimes))
        profile("move",positionCost)
        profile("drawable wait",pet.acquireCosts)
        profile("encode",pet.encodeCosts)
        profile("main work",renderCost)
        print("window origin changes",repositionCount,"target",tickRate)
    }
    private var checkInput = false
    private(set) var wheelSequence=[Int]()
    private func recordWheel(_ code:Int) {
        responses.insert(code)
        if wheelSequence.last != code { wheelSequence.append(code) }
    }
    func beginInputCheck() {
        // The first four gestures rake, the fifth rolls.
        motion = Motion(companionSeed:13)
        if let f=NSScreen.main?.frame { testPointer=NSPoint(x:f.midX,y:f.midY) }
        display=nil
        checkInput = true
    }
    var testPointer: NSPoint?
    func hoverTarget() -> (NSPoint,CGRect) {
        let rect=panel.frame
        precondition(panel.ignoresMouseEvents && !panel.isKeyWindow && !panel.isOpaque)
        options.habits.mode = .roam
        let point=NSPoint(x:rect.midX,y:rect.midY)
        testPointer=point
        motion.context.pointer = .hand
        motion.place(at:point.vector,options)
        let p=motion.center+V2(0.14,0.29)*options.unit
        return (NSPoint(x:CGFloat(p.x),y:CGFloat(p.y)),rect)
    }
    var observed=Set<Int>()
    var responses=Set<Int>()
    var observedFps=Set<Int>()
    var callbacks = 0
    var previousFrames = 0
    func statistics() -> String {
        let summary = String(format:"ticks %d, queued %d, presented %d, drawable wait+encode %.2f ms, GPU %.2f ms",
                     callbacks,framesSubmitted-previousFrames,pet.presented,pet.waitTime*1000,pet.drawTime*1000)
        callbacks=0; previousFrames=framesSubmitted; pet.presented=0; pet.waitTime=0; pet.drawTime=0
        return summary
    }
    #endif
    var windowNumber: Int { panel.windowNumber }
    var diagnostics: String {
        "frames=\(framesSubmitted) visible=\(panel.isVisible) transparent=\(!panel.isOpaque) passThrough=\(panel.ignoresMouseEvents) key=\(panel.isKeyWindow) fps=\(tickRate) size=\(panel.frame.size) monitors=\(handlers.count)"
    }
}
