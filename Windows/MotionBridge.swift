// Single-threaded, private to the Win32 message loop. Points use the
// existing right/up coordinate system. No Windows handles cross this boundary.
private var motion = Motion()
private var options = Options()
private let frame = UnsafeMutablePointer<Float>.allocate(capacity: 16 + Rig.uniformCount * 4)
private var preview = ActivityPreview()
private var cycle = PreviewCycle()

@_cdecl("pet_init")
public func petInit(_ seed: UInt32) -> Int32 {
    motion = Motion(companionSeed: UInt64(seed) + 1)
    preview = ActivityPreview()
    options = Options()
    return Int32(Rig.uniformBytes)
}

@_cdecl("pet_config")
public func petConfig(_ size: Float, _ coat: Int32, _ flags: Int32, _ nap: Float, _ energy: Float) {
    options.size = size
    options.coatIndex = Int(coat)
    options.outline = flags & 1 != 0
    options.rolls = flags & 2 != 0
    options.stumbles = flags & 4 != 0
    options.habits = CompanionOptions(independent: flags & 8 != 0, typing: flags & 16 != 0)
    options.sleepDelay = nap
    options.energy = energy
}

@_cdecl("pet_event")
public func petEvent(_ kind: Int32, _ value: Int32, _ x: Float, _ y: Float) {
    let p = V2(x,y)
    switch kind {
    case 0: motion.place(at:p, options)
    case 1,2: motion.button(Int(value),down:kind == 1,at:p)
    case 3: motion.drag(to:p)
    case 4: motion.scroll(Float(value),enabled:options.rolls)
    case 5: motion.key(caret:p)  // Timing only. No text, key codes or modifiers.
    case 6: motion.endInput()
    case 7: motion.invite(value != 0)
    case 8: motion.recall()
    default: break
    }
}

@_cdecl("pet_frame")
public func petFrame(_ dt: Float, _ x: Float, _ y: Float, _ width: Float, _ height: Float,
                     _ pixels: Float, _ res: Float, _ demo: Int32, _ age: Float) -> UnsafePointer<Float> {
    motion.step(dt,mouse:V2(x,y),bounds:V4(0,0,width,height),options:options)
    var pose = motion.pose
    if demo > 0, demo <= Pastime.allCases.count {
        pose = preview.sample(Pastime.allCases[Int(demo)-1],time:age)
    }
    let packed = Rig(pose,coat:options.coat).pack(options,pixels:pixels,fieldRes:res)
    frame[0] = motion.center.x
    frame[1] = motion.center.y
    frame[2] = Float(motion.fps)
    frame[3] = motion.independent ? 1 : 0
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
    return copyUniforms(packed)
}

private func copyUniforms(_ packed: [V4]) -> UnsafePointer<Float> {
    precondition(packed.count == Rig.uniformCount)
    packed.withUnsafeBytes { src in
        UnsafeMutableRawPointer(frame+16).copyMemory(from:src.baseAddress!,byteCount:src.count)
    }
    return UnsafePointer(frame)
}

@_cdecl("pet_preview")
public func petPreview(_ demo: Int32, _ elapsed: Float, _ pixels: Float) -> UnsafePointer<Float> {
    let selected = Demo(rawValue:Int(demo)) ?? .play
    if selected != cycle.demo || cycle.options.coat != options.coat || elapsed == 0 {
        cycle = PreviewCycle(options:options,demo:selected)
    }
    cycle.options = options
    let pose = cycle.sample(elapsed)
    let span = canvasSpan - (options.size - Options().size)/160
    return copyUniforms(Rig(pose,coat:options.coat).pack(options,pixels:pixels,span:span,fieldRes:160))
}

@_cdecl("pet_cue")
public func petCue() -> Int32 {
    defer { motion.cue = nil }
    switch motion.cue {
    case .pat: return 1
    case .hop: return 2
    case .rumble: return 3
    case .dazed: return 4
    case .wake: return 5
    case .yowl: return 6
    case .munch: return 7
    case nil: return 0
    }
}
