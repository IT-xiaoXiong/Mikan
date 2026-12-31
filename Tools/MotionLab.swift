#if MIKAN_LAB
import Foundation
import simd

// Diagnostic model shared by Metal and Direct3D. All measurements are in
// the camera's model units. Frames advance at 60 Hz regardless of playback
// speed. Backwards seeks reconstruct physics from the original seed.
struct LabTake: Equatable {
    var action: Pastime = .tail
    var coat: Coat = .apricot
    var nature: Temperament = .curious
    var seed: Int = 64
    var fixed = true
    static let styles: [TailStyle] = [.long,.standard,.short]
    static let actions: [Pastime] = [.tail,.loaf,.lounge,.box,.wash,.knead,.belly,.chase,.sneeze,
                                      .yawn,.sploot,.tailTuck,.puff,.nap,.yarn,.birdHunt,.scratch,.shake]
    var last: Int {
        switch action {
        case .nap: return 90*60
        case .lounge,.loaf,.box,.yarn: return 18*60
        default: return max(11,Int(action.duration)+6)*60
        }
    }
}

struct LabFrame {
    // The rig uses the desktop's own projection. Padding is for inspection
    // only, so a link crossing the desktop crop can still be measured.
    static let span = canvasSpan+1.2
    static let count = 71
    static let trailIndex = 35
    let pose: Pose
    let options: Options
    let points: [V4]
    let item: WorldActor? // screen projection in model units, relative to the canvas
    var contactCount: Int { (0..<4).filter { points[7+$0*4].w > 0 }.count }
}

struct LabTrack {
    private var last: LabTake?
    private var lastStyle = TailStyle.original
    private var motion = Motion(companionSeed:0,live:true)
    private var options = Options()
    private var frame = -1
    private var trail: [V4] = []
    private let pointer = V2(730,462)
    private let area = V4(0,0,1512,982)

    private func posed(_ take: LabTake) -> Pose {
        var p = motion.pose
        if !take.fixed {
            // Keep the pelvis in the middle instead of fixing the ground.
            let rig = Rig(p,options:options)
            p.framingX -= rig.worldPt(rig.hip).x
        }
        return p
    }

    mutating func sample(_ take: LabTake, style: TailStyle, at target: Int) -> LabFrame {
        let index = max(0,min(target,take.last))
        if take != last || style != lastStyle || index < frame {
            last = take
            lastStyle = style
            trail.removeAll(keepingCapacity:true)
            options = Options()
            options.select(take.coat)
            options.nature = take.nature
            options.coatTail = style
            options.top.scope = .desktopOnly
            options.sleepDelay = take.action == .nap ? 3 : 35
            motion = Motion(companionSeed:UInt64(take.seed),live:true,projectTail:Rig.projectTail)
            motion.place(at:pointer,options)
            motion.context.window = V4(120,110,1290,485)
            motion.play(take.action)
            frame = -1
        }
        while frame < index {
            motion.step(1/60,mouse:pointer,bounds:area,options:options)
            frame += 1
            if frame > index-(LabFrame.count-LabFrame.trailIndex) {
                let tip = Rig(posed(take),options:options).projectedTailTip()
                trail.append(V4(tip.x,tip.y,0,1))
            }
        }
        let count = LabFrame.count-LabFrame.trailIndex
        if trail.count > count { trail.removeFirst(trail.count-count) }
        let pose = posed(take)
        let rig = Rig(pose,options:options)
        let pivot = TurningStride(pose,cat:rig.appearance)
        func mark(_ pt: V3, _ weight: Float = 1) -> V4 { V4(project3D(rig.worldPt(pt)),weight) }
        var joints = [mark(rig.hip),mark(rig.belly),mark(rig.chest),mark(rig.head)]
        for paw in rig.limbs {
            let plant = pivot?.step(front:paw.front,leg:paw.side)
            let contact = (pivot?.weight ?? 0) > 0.98 ? plant?.planted == true : rig.worldPt(paw.toe).y < 0.22
            joints += [mark(paw.socket),mark(paw.bend),mark(paw.ankle),mark(paw.toe,contact ? 1 : 0)]
        }
        for n in rig.tail { joints.append(mark(V3(n.x,n.y,n.z))) }
        // Anatomical estimate, not the centroid of the projected silhouette.
        let mass = (rig.hip*0.3 + rig.belly*0.28) + (rig.chest*0.22 + rig.head*0.2)
        let center = rig.worldPt(mass)
        joints.append(mark(mass))
        joints.append(V4(project3D(V3(center.x,0,center.z)),1))
        joints += Array(repeating:V4.zero,count:count-trail.count)+trail
        precondition(joints.count == LabFrame.count)
        let item = motion.worldActor.map { object -> WorldActor in
            var local = object
            local.position = (object.position-motion.center)/options.unit
            local.position.x += pose.framingX-motion.pose.framingX
            local.scale /= options.unit
            return local
        }
        return LabFrame(pose:pose,options:options,points:joints,item:item)
    }
}

#if os(WASI)
// Only the development binary exports this block. Keep PetFrame and
// CatParams untouched. Append just two vectors for the independent prop.
private var labTracks = [LabTrack(),LabTrack(),LabTrack()]
private let labBlock = UnsafeMutablePointer<V4>.allocate(capacity:Rig.uniformCount+LabFrame.count+2)

private let labText = UnsafeMutablePointer<UInt8>.allocate(capacity:128)

@_cdecl("pet_lab_name")
public func petLabName(_ kind: Int32, _ index: Int32) -> UnsafePointer<UInt8>? {
    let i = Int(index)
    guard i >= 0 else { return nil }
    let label: String
    switch kind {
    case 0 where LabTake.actions.indices.contains(i): label = LabTake.actions[i].name
    case 1 where Coat.allCases.indices.contains(i): label = Coat.allCases[i].name
    case 2 where Temperament.allCases.indices.contains(i): label = Temperament.allCases[i].name
    case 3 where LabTake.actions.indices.contains(i): label = String(LabTake(action:LabTake.actions[i]).last)
    default: return nil
    }
    var n = 0
    for byte in label.utf8.prefix(127) { labText[n] = byte; n += 1 }
    labText[n] = 0
    return UnsafePointer(labText)
}

@_cdecl("pet_lab")
public func petLab(_ action: Int32, _ coat: Int32, _ mood: Int32, _ seed: Int32,
                   _ fixed: Int32, _ slot: Int32, _ index: Int32, _ pixels: Int32) -> UnsafeRawPointer? {
    guard LabTake.actions.indices.contains(Int(action)), LabTake.styles.indices.contains(Int(slot)),
          let cat = Coat(rawValue:Int(coat)), let nature = Temperament(rawValue:Int(mood)),
          seed >= 0, pixels > 0 else { return nil }
    let take = LabTake(action:LabTake.actions[Int(action)],coat:cat,nature:nature,seed:Int(seed),fixed:fixed != 0)
    let f = labTracks[Int(slot)].sample(take,style:LabTake.styles[Int(slot)],at:Int(index))
    let packed = Rig(f.pose,options:f.options).pack(f.options,pixels:Float(pixels),span:LabFrame.span,fieldRes:160)
    packed.withUnsafeBufferPointer { labBlock.update(from:$0.baseAddress!,count:$0.count) }
    f.points.withUnsafeBufferPointer { (labBlock+Rig.uniformCount).update(from:$0.baseAddress!,count:$0.count) }
    let prop = labBlock + (Rig.uniformCount+LabFrame.count)
    prop[0] = V4(-1,0,0,0)
    prop[1] = .zero
    if let item = f.item, item.reveal > 0 {
        prop[0] = V4(Float(PropFrames.index(item)),item.position.x,item.position.y,
                     item.scale*item.pop*PropFrames.span)
        prop[1].x = item.reveal*item.opacity
    }
    return UnsafeRawPointer(labBlock)
}
#endif
#endif
