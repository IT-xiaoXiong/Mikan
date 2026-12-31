#if !os(WASI)
import Foundation
#endif

// Single-threaded, private to the Win32 message loop. Points use the
// existing right/up coordinate system. No Windows handles cross this boundary.
private var motion = Motion()
private var options = Options()
private var desk = Workbench()

@_cdecl("pet_exchange")
public func petExchange(_ op: Int32, _ value: Int32, _ utc: Double) -> Int32 {
    desk.exchange(Int(op),value,Date(seconds:utc),motion:&motion,options:&options)
}
private let itemOffset = 16 + Rig.uniformCount * 4
private let frame = UnsafeMutablePointer<Float>.allocate(capacity:itemOffset + 17)
private var shelfHeight: Float = 0
private var shelfEdge = 0
private var preview = ActivityPreview()
private var cycle = PreviewCycle()
private let practice = KeyboardPractice()
private var lowerCorner = V2.zero
private var displayOrigin = V2.zero
private var destination: V4?
private var arrival: V2?

@_cdecl("pet_init")
public func petInit(_ seed: UInt32) -> Int32 {
    desk = Workbench()
    motion = Motion(companionSeed: UInt64(seed) + 1,live:true,projectTail:Rig.projectTail)
    preview = ActivityPreview()
    destination=nil
    arrival=nil
    shelfHeight = 0
    shelfEdge = 0
    practice.setActive(false)
    options = Options()
    return Int32(Rig.uniformBytes)
}

@_cdecl("pet_config")
public func petConfig(_ size: Float, _ coat: Int32, _ flags: Int32, _ nap: Float, _ energy: Float) -> Float {
    options.size = size
    options.coatIndex = Int(coat)
    options.coatTail = TailStyle(index:Int((flags >> 25) & 3))
    options.workmateMode = WorkmateMode(rawValue:Int((flags >> 27) & 3)) ?? .clean
    options.decoration = Accessory(rawValue:Int((flags >> 18) & 3)) ?? .none
    options.hoverStyle = HoverStyle(rawValue:Int((flags >> 20) & 3)) ?? .solid
    options.hoverDelay = HoverDelay(rawValue:Int((flags >> 22) & 3)) ?? .normal
    options.outline = flags & 1 != 0
    options.rolls = flags & 2 != 0
    options.stumbles = flags & 4 != 0
    options.habits = CompanionOptions(independent: flags & 8 != 0, typing: flags & 16 != 0)
    options.habits.mode = Company(rawValue:Int((flags >> 6) & 3)) ?? .follow
    options.habits.bubbles = flags & 256 != 0 ? .off : flags & (1 << 24) != 0 ? .letters : .hearts
    options.chaseSpeed = ChaseSpeed(rawValue:Int((flags >> 12) & 3)) ?? .brisk
    options.stepSize = StepSize(rawValue:Int((flags >> 14) & 3)) ?? .open
    options.nature = Temperament(rawValue:Int((flags >> 9) & 7)-1) ?? options.coat.traits.nature
    options.top.scope = ActivityScope(rawValue:Int((flags >> 16) & 3)) ?? .both
    options.sleepDelay = nap
    options.energy = energy
    return options.topSpeed
}

@_cdecl("pet_needs_surface")
public func petNeedsSurface() -> Int32 { motion.needsWindow(options) ? 1 : 0 }

@_cdecl("pet_wants_keys")
public func petWantsKeys() -> Int32 {
    options.habits.canType && options.habits.bubbles == .letters && motion.wantsKeys ? 1 : 0
}

// Menus, settings and autonomous selection consult the same Swift rules.
@_cdecl("pet_allowed")
public func petAllowed(_ id: Int32, _ pastime: Int32) -> Int32 {
    let scene = pastime == 0 ? TopScenario(rawValue:Int(id)) : Pastime(rawValue:Int(id))?.topScene
    guard let scene, TopScenario.activities.contains(scene) else { return 0 }
    return options.top.allows(scene) ? 1 : 0
}

@_cdecl("pet_event")
public func petEvent(_ kind: Int32, _ value: Int32, _ x: Float, _ y: Float) {
    let p = V2(x,y)
    switch kind {
    case 0: destination=nil; arrival=nil; motion.place(at:p, options)
    case 1,2: motion.button(Int(value),down:kind == 1,at:p)
    case 3: motion.drag(to:p)
    case 4: motion.scroll(Float(value),enabled:options.rolls)
    case 5:
        let key = petWantsKeys() == 1 ? UInt8(truncatingIfNeeded:value) : 0
        motion.key(caret:p,glyph:key,shifted:key != 0 && value & 256 != 0)
    case 6: motion.endInput()
    case 7: motion.invite(value != 0)
    case 8: motion.recall()
    case 9:
        if let action = Pastime(rawValue:Int(value)) { motion.play(action) }
    case 10: motion.context.pointer = PointerRole(rawValue:Int(value)) ?? .arrow
    case 11:
        lowerCorner = p
        if value == 1 { motion.context.editor = nil } else { motion.context.window = nil }
    case 12:
        if x > lowerCorner.x && y > lowerCorner.y {
            let rect = V4(lowerCorner.x,lowerCorner.y,x,y)
            if value == 1 { motion.context.editor = rect } else { motion.context.window = rect }
        }
    case 13: practice.setActive(value != 0)
    case 14: practice.press(UInt8(clamping:value),shifted:x != 0)
    case 15:
        shelfHeight = max(0,y)
        shelfEdge = Int(value)
    case 16:
        if let scene = TopScenario(rawValue:Int(value)), petAllowed(value,0) != 0 {
            motion.triggerTop(scene)
        }
    case 17: motion.protectInput(value != 0)
    case 18:
        if value == 0 { motion.putToysAway() }
        else if let kind = Lure(rawValue:Int(value)) { motion.lure(kind) }
    case 19: displayOrigin=p; destination=nil
    case 20: destination=V4(displayOrigin.x,displayOrigin.y,x,y)
    case 21: arrival=p; destination=nil
    case 22:
        options.top = TopPlayOptions(scope:options.top.scope,
            sizeMode:TopSizeMode(rawValue:Int(x)) ?? .fitNotch,
            avoidance:TopAvoidanceMode(rawValue:Int(y)) ?? .dodgeOpposite,
            hideInNotchOnChase:value & 32 == 0, freeRoam:value & 1 == 0,
            notchZone:value & 2 == 0, trayZone:value & 4 == 0, dailyLife:value & 8 == 0,
            chaseAndToys:value & 16 == 0, hideInFullscreen:value & 64 == 0)
    case 23: motion.hideLetters()
    case 24: motion.scroll(0,horizontal:Float(value),enabled:options.rolls)
    case 25: options.top.customSize = Float(value)
    case 26:
        if let game = Invitation(rawValue:Int(value)) { motion.together(game) }
    case 27: motion.restoreLife(UInt32(bitPattern:value),id:options.appearanceIdentity,stamp:Int(x))
    case 28: motion.clock(hour:Int(value),stamp:Int(x))
    default: break
    }
}

@_cdecl("pet_frame")
public func petFrame(_ dt: Float, _ x: Float, _ y: Float, _ width: Float, _ height: Float,
                     _ pixels: Float, _ res: Float, _ demo: Int32, _ age: Float) -> UnsafePointer<Float> {
    // Coordinates include the monitor, so moving across devices and mouse
    // hits share the same origin. Reserve the taskbar only in the walkable area.
    let shelf = PerchZones.taskbar(width:width,height:height,edge:shelfEdge,thickness:shelfHeight)
    let floor: Float = abs(shelfEdge) == 1 && shelf != nil ? shelfHeight : 0
    let ceiling: Float = abs(shelfEdge) == 2 && shelf != nil ? height-shelfHeight : height
    if let entry=arrival {
        motion.enterDisplay(at:entry*V2(width,height),mouse:V2(x,y))
        arrival=nil
    }
    let desktop=V4(0,floor,width,ceiling)
    motion.route(from:V4(0,0,width,height),to:destination,toward:V2(x,y),options:options,walkable:desktop)
    motion.step(dt,mouse:V2(x,y),bounds:desktop,options:options,perch:shelf)
    var pose = motion.pose
    if demo > 0, demo <= Pastime.allCases.count {
        let action = Pastime.allCases[Int(demo)-1]
        pose = preview.sample(action,time:age,bubbles:options.habits.bubbles,
                              tail:action == .tail ? options.resolvedAppearance : nil)
        // A tray demo is still drawn over real buttons. Only an isolated
        // settings preview gets to use the full canvas.
        pose.clearance = motion.pose.visibleClearance
        pose.opacity = motion.pose.opacity
    }
    let size = motion.effectiveSize
    let scale = pixels/(options.unit*canvasSpan).rounded()
    let side = size != options.size ? max(32,((size/3.55*canvasSpan).rounded()*scale).rounded()) : pixels
    let packed = Rig(pose,options:options).pack(options,pixels:side,fieldRes:res)
    frame[0] = motion.center.x
    frame[1] = motion.center.y
    frame[2] = Float(motion.fps)
    frame[3] = motion.independent || motion.detached ? 1 : 0
    frame[4] = pose.walk
    frame[5] = pose.run
    frame[6] = pose.sleep
    frame[7] = pose.stretch
    frame[8] = pose.left
    frame[9] = pose.right
    frame[10] = pose.hop
    frame[11] = pose.grip
    frame[12] = pose.tuck
    frame[13] = pose.dazed
    frame[14] = pose.activity.keyboard.reveal
    frame[15] = motion.invited ? 1 : 0
    describe(demo == 0 ? motion.worldActor : nil,side:side,scene:motion.onTop ? motion.topStage.scenario : nil,
             extra:demo == 0 ? motion.extraActor : nil)
    return copyUniforms(packed)
}

private func describe(_ item: WorldActor?, side: Float, scene: TopScenario? = nil, extra: WorldActor? = nil) {
    let p = frame + itemOffset
    describeItem(item,p)
    describeItem(extra,p+11)
    p[16] = Float(bitPattern:motion.lifeNote)
    p[5] = side
    p[6] = scene.map { Float($0.rawValue) } ?? -1
    p[7] = Float(motion.pastime?.rawValue ?? -1)
    p[8]=0
    p[9]=0
    p[10]=0
    if let path=motion.crossing {
        let point=path.positionInDestination(motion.center)
        p[8]=path.signedDistance(motion.center)>=0 ? 2 : 1
        p[9]=point.x
        p[10]=point.y
    }
}

private func describeItem(_ item: WorldActor?, _ p: UnsafeMutablePointer<Float>) {
    p[0] = -1
    for i in 1...4 { p[i] = 0 }
    guard let item, item.reveal > 0 && item.opacity > 0 else { return }
    p[0] = Float(PropFrames.index(item))
    p[1] = item.position.x
    p[2] = item.position.y
    p[3] = PropFrames.span*item.scale*item.pop
    p[4] = sat(item.reveal*item.opacity)
}

private func copyUniforms(_ packed: [V4]) -> UnsafePointer<Float> {
    precondition(packed.count == Rig.uniformCount)
    packed.withUnsafeBytes { src in
        UnsafeMutableRawPointer(frame+16).copyMemory(from:src.baseAddress!,byteCount:src.count)
    }
    return UnsafePointer(frame)
}

// Reuse the scratch frame after the host has presented the first cat.
// No second render or persistent texture allocation on ordinary frames.
@_cdecl("pet_guest")
public func petGuest(_ pixels: Float, _ res: Float) -> UnsafePointer<Float>? {
    guard let visitor = motion.guestFrame else { return nil }
    let cat = visitor.pose, o = visitor.options
    for i in 0..<16 { frame[i] = 0 }
    frame[0] = visitor.center.x
    frame[1] = visitor.center.y
    frame[2] = Float(motion.fps)
    frame[3] = 1
    frame[4] = cat.walk
    frame[5] = cat.run
    frame[6] = cat.sleep
    frame[7] = cat.stretch
    describe(nil,side:pixels)
    return copyUniforms(Rig(cat,options:o).pack(o,pixels:pixels,fieldRes:res))
}

@_cdecl("pet_preview")
public func petPreview(_ demo: Int32, _ elapsed: Float, _ pixels: Float) -> UnsafePointer<Float> {
    var options = options
    if let draft = desk.draft { options.activeCustomCat = draft }
    let id = Int(demo)
    if ReminderAction.allCases.indices.contains(id-100) {
        let (pose, actor) = desk.preview(action:id-100,time:elapsed,options:options)
        return drawStage(pose,actor:actor,span:6.1,pixels:pixels,options:options)
    }
    let guide = id-Demo.desktop.count
    let index = -id-1
    let top = TopScenario.activities.indices.contains(index) ? TopScenario.activities[index] : nil
    let selected = Demo.desktop.indices.contains(id) ? Demo.desktop[id] :
        Demo.guides.indices.contains(guide) ? Demo.guides[guide] : .play
    if selected != cycle.demo || cycle.topPreview != top || cycle.options.coat != options.coat ||
        cycle.customTopPreview != (top != nil && options.top.sizeMode == .custom) ||
        cycle.options.habits.bubbles != options.habits.bubbles || elapsed == 0 {
        cycle = PreviewCycle(options:options,demo:selected,topPreview:top)
    }
    cycle.options = options
    let pose = selected == .keyboard && practice.active ? practice.sample(elapsed) : cycle.sample(elapsed,live:true)
    // 自定义档按左侧 322 pt 预览画布换算，猫咪和道具保持同一比例。
    let span = cycle.customTopPreview ? 322*3.55/options.top.customSize : top == nil ? cycle.span : max(7.1,cycle.span)
    var actor = top == nil ? cycle.previewItem : cycle.motion.worldActor
    if var item = actor {
        if top != nil {
            let unit = max(1,cycle.motion.effectiveSize/3.55)
            item.position = (item.position-cycle.motion.center)/unit
            item.scale /= unit
        }
        actor = item
    }
    return drawStage(pose,actor:actor,span:span,pixels:pixels,options:options)
}

private func drawStage(_ pose: Pose, actor: WorldActor?, span: Float, pixels: Float,
                       options: Options) -> UnsafePointer<Float> {
    var actor = actor
    if var item = actor {
        item.position = V2(repeating:0.5) + item.position/span
        item.scale /= span
        actor = item
    }
    describe(actor,side:pixels)
    return copyUniforms(Rig(pose,options:options).pack(options,pixels:pixels,span:span,fieldRes:160))
}

@_cdecl("pet_cue")
public func petCue() -> Int32 {
    defer { motion.cue = nil }
    return motion.cue?.rawValue ?? 0
}
