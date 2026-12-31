import Foundation

enum Demo: Int, CaseIterable {
    case play, reach, roll, nap, keyboard, grooming, hunt, puff, loaf, nuzzle
    case topPeek, topJump, topEat, topSleep
    case topLitter, topBird, topYarn
    case topButterfly, topFish, topBox
    case caress, knead, belly, beg, chase, yarn, box, edge, perch, shake, scratch, tail, blep, sneeze
    case pray, hiss, meal, drink, litter, fish
    case yawn, birdWatch, flutter, birdHunt
    case guideStroke, guideOverhead, guideLure, guideSurprise
    case guideCuddle, guideNap, guidePass, guidePatience
    case sploot, lounge, tailTuck
    case guideBox, guideStatue, guidePaper
    static let guides: [Demo] = [.guideStroke,.guideOverhead,.guideLure,.guideSurprise,.guideCuddle,.guideNap,.guidePass,.guidePatience,.guideBox,.guideStatue,.guidePaper]
    var lesson: PlayLesson? {
        Self.guides.firstIndex(of:self).flatMap(PlayLesson.init(rawValue:))
    }
    static let normal: [Demo] = [.play,.reach,.roll,.nap]
    static let activities = allCases.filter { $0.pastime != nil }
    // Append activities after the original 26 Windows menu IDs.
    static let desktop = normal + activities
    static let top: [Demo] = [.topPeek,.topEat,.topLitter,.topButterfly,.topFish,.topBox]
    var name: String {
        if let lesson { return lesson.title }
        if let action = pastime { return action.name }
        if topScene != nil {
            return ["偷看","跨刘海","干饭","蜷睡","如厕","追鸟","毛线球","蝴蝶","小鱼干","纸箱"][rawValue-Demo.topPeek.rawValue]
        }
        return ["追跑","拍爪","打滚","打盹"][rawValue]
    }
    var topScene: TopScenario? {
        switch self {
        case .topPeek: return .notchPeek
        case .topJump: return .vaultJump
        case .topEat: return .topEat
        case .topSleep: return .topSleep
        case .topLitter: return .litter
        case .topBird: return .bird
        case .topYarn: return .yarn
        case .topButterfly: return .butterfly
        case .topFish: return .fish
        case .topBox: return .boxHide
        default: return nil
        }
    }
    var pastime: Pastime? {
        switch self {
        case .keyboard: return .keyboard
        case .grooming: return .wash
        case .hunt: return .hunt
        case .puff: return .puff
        case .loaf: return .loaf
        case .nuzzle: return .nuzzle
        case .sploot: return .sploot
        case .lounge: return .lounge
        case .tailTuck: return .tailTuck
        case .caress: return .caress
        case .knead: return .knead
        case .belly: return .belly
        case .beg: return .beg
        case .chase: return .chase
        case .yarn: return .yarn
        case .box: return .box
        case .edge: return .edge
        case .perch: return .perch
        case .shake: return .shake
        case .scratch: return .scratch
        case .tail: return .tail
        case .blep: return .blep
        case .sneeze: return .sneeze
        case .pray: return .pray
        case .hiss: return .hiss
        case .meal: return .meal
        case .drink: return .drink
        case .litter: return .litter
        case .fish: return .fish
        case .yawn: return .yawn
        case .birdWatch: return .birdWatch
        case .flutter: return .flutter
        case .birdHunt: return .birdHunt
        default: return nil
        }
    }

    func pose(_ time: Float, energy: Float) -> Pose {
        var p=Pose()
        p.time=time
        p.energy=energy
        p.yaw = -0.52+0.111*sin(time*1.66)
        p.look = 0.105+0.134*sin(time*2.22)
        let t=time.truncatingRemainder(dividingBy: 3.32)
        switch self {
        case .reach:
            let both=window(t,1.88,2.02,2.21,2.48)
            p.leftAge = t - 0.15
            p.rightAge = t - 0.91
            p.left=max(both, PawBeat.amount(p.leftAge))
            p.right=max(both, PawBeat.amount(p.rightAge))
            p.squash = 1 - 0.052 * p.pawPress + 0.026 * p.pawLift
            p.hop=both
            p.mouthOpen = both * 0.45
        case .roll:
            let u=sat((t-0.46)/0.84)
            p.tuck=window(u,0,0.22,0.76,1)
            p.roll=tau*smooth(0.095,0.93,u)
            p.yaw=0.88
        default: break
        }
        return p
    }
}

// 两个预览页分别记住已看过的动作，手动点选的当前项也算一次。
struct PreviewShuffle<Item: Hashable> {
    private var seen = Set<Item>()

    mutating func next(after current: Item, in items: [Item]) -> Item {
        seen.insert(current)
        if items.allSatisfy(seen.contains) { seen.removeAll(keepingCapacity:true) }
        let next = items.filter { $0 != current && !seen.contains($0) }.randomElement() ?? current
        seen.insert(next)
        return next
    }
}

// Identical demo trajectories on the Mac and Windows settings pages.
struct PreviewCycle {
    static let notch = V4(136,168,176,200)
    static let pawIcon = V4(282,172,306,196)
    var options=Options()
    var demo=Demo.play
    // 设置页的完整顶部菜单复用场景本身，不追加或重排双端 Demo 编号。
    var topPreview: TopScenario?
    var previewScene: TopScenario? { topPreview ?? demo.topScene }
    // 固定的微型走廊容不下184 pt 的猫在刘海两侧落脚。自定义档使用宽舞台，滑动时只变体型。
    var customTopPreview: Bool { topPreview != nil && options.top.sizeMode == .custom }
    private var stageWidth: Float { customTopPreview ? 1248 : 312 }
    var stageNotch: V4 { customTopPreview ? V4(544,168,704,200) : Self.notch }
    var stageIcon: V4 { customTopPreview ? V4(1194,172,1218,196) : Self.pawIcon }
    var motion=Motion()
    var activity=ActivityPreview()
    var player=LessonPlayer()
    private(set) var previewItem: WorldActor?
    var lastSample:Float=0
    private(set) var framingX: Float = 0
    var span: Float {
        if demo == .guidePatience { return player.chaseSpan }
        if demo == .guideStatue || demo == .guidePaper { return 10.4 }
        if demo == .birdHunt { return canvasSpan+abs(framingX)*2 }
        let minimum: Float = demo == .lounge ? canvasSpan : demo == .yarn ? 6.18 : 0
        let normal = max(minimum,canvasSpan - (options.size - Options().size)/160)
        return normal + 1.86*abs(framingX)
    }
    // Follow a miniature, self-contained desktop with the real feet and
    // screen-anchored tray. The same preview runs in both settings windows.
    private mutating func trayPreview(_ t: Float) -> Pose {
        let area = V4(0,0,534,290), pointer = V2(242,132)
        var o = options
        o.size = 86
        o.habits.mode = .follow
        let dt = min(0.10,max(0,t-lastSample))
        if t < lastSample || motion.pastime != .litter {
            framingX = 0
            motion = Motion(companionSeed:11)
            motion.place(at:pointer,o)
            motion.play(.litter)
        }
        lastSample = t
        motion.step(dt,mouse:pointer,bounds:area,options:o)
        // Pull back as the two separate so the tray stays in frame for
        // both kicks. Pan the projection, never the planted foot targets.
        previewItem = motion.worldActor
        let offset = ((previewItem?.position ?? motion.center)-motion.center)/o.unit
        let pan = min(LitterVisit.reach,max(-LitterVisit.reach,offset.x))*0.5
        framingX += (-pan-framingX)*damp(11,dt)
        if var tray = previewItem {
            tray.position = offset+V2(framingX,0)
            tray.scale /= o.unit
            previewItem = tray
        }
        var pose = motion.pose
        pose.framingX = framingX
        pose.clearance = .zero
        return pose
    }

    // The settings camera follows the ground between the cat and its prey.
    // Keep the landing in frame as the escaping bird goes out of view.
    private mutating func birdPreview(_ t: Float) -> Pose {
        let area=V4(0,0,526,342), pointer=V2(70,171)
        var o=options
        o.size=86
        o.habits.mode = .follow
        let reset = t<lastSample || motion.pastime != .birdHunt
        if reset {
            motion=Motion(companionSeed:29)
            motion.place(at:pointer,o)
            motion.play(.birdHunt)
        }
        let dt=min(0.10,max(0.001,t-lastSample))
        lastSample=t
        motion.step(dt,mouse:pointer,bounds:area,options:o)
        var pose=motion.pose
        previewItem=motion.worldActor
        let offset=((previewItem?.position ?? motion.center)-motion.center)/o.unit
        let desired = previewItem?.peck == nil ? 0 : offset.x*0.5
        framingX = reset ? -desired : framingX+(-desired-framingX)*damp(6,dt)
        if var bird=previewItem {
            bird.position=offset+V2(framingX,0)
            bird.scale /= o.unit
            previewItem=bird
        }
        pose.clearance = .zero
        pose.framingX=framingX
        return pose
    }

    mutating func sample(_ t:Float, live: Bool = false) -> Pose {
        if demo == .birdHunt { return birdPreview(t) }
        if let lesson = demo.lesson {
            let pose = player.sample(lesson,time:t,options:options)
            previewItem = player.item
            framingX = pose.framingX
            return pose
        }
        if let scene = previewScene {
            // 预览使用独立的虚拟菜单栏，不受真实光标和区域开关影响。
            let width = stageWidth
            #if os(WASI)
            // The taskbar has two outer edges and no camera cutout.
            let bar = PerchZones.taskbar(width:width,height:360,edge:1,thickness:32)
            #else
            let n = stageNotch
            let bar = PerchZones(barMinY:n.y,barMaxY:n.w,barHeight:n.w-n.y,notch:n,
                                 leftZone:V4(0,n.y,n.x,n.w),trayZone:V4(n.z,n.y,width,n.w),
                             ownStatusIcon:scene == .tapIcon ? stageIcon : nil)
            #endif
            let period = scene.spec.previewPeriod
            let time = period.isFinite ? t.truncatingRemainder(dividingBy:period) : t
            var preview = options
            preview.top = TopPlayOptions(scope:.topOnly,avoidance:.none)
            if customTopPreview {
                preview.top.sizeMode = .custom
                preview.top.customSize = options.top.customSize
            }
            let ended = scene == .litter && motion.topStage.scenario != .litter &&
                        motion.topStage.scenario != .vaultJump
            if time < lastSample || !motion.onTop || ended {
                motion = Motion()
                let x: Float
                switch scene {
                case .topEat, .drink, .litter: x = 236
                case .tapIcon: x = 264
                case .notchPeek: x = 113
                case .topSleep: x = 280
                case .birdWatch, .flutter: x = 62
                default: x = 53
                }
                motion.place(at:V2(x*(width/312) - 1.04*preview.unit,64),preview)
                motion.triggerTop(scene)
                lastSample = time
            }
            let dt = min(0.05,time-lastSample) * (scene == .vaultJump ? 0.45 : 1)
            motion.step(dt,mouse:V2(108+96*sin(t*1.4),32),
                        bounds:V4(0,0,width,200),options:preview,perch:bar)
            lastSample = time
            return motion.pose
        }
        if demo == .litter { return trayPreview(t) }
        if let selected = demo.pastime {
            // The two live settings panes rehearse the desktop trick, including
            // naturally short tails. Keep the published stock portrait cycle
            // reproducible for offline catalog consumers.
            let tailored = selected == .tail && (live || options.activeCustomCat != nil || options.coatTail != .original)
            var pose = activity.sample(selected,time:t,bubbles:options.habits.bubbles,
                                       tail:tailored ? options.resolvedAppearance : nil)
            if Wildlife.supports(selected) {
                let age = t.truncatingRemainder(dividingBy:selected.duration+0.80)
                let track = Wildlife(kind:selected,age:age,weight:1,side:-1)
                previewItem = track.actor(center:.zero,unit:1,bounds:V4(-3.12,-3.12,3.12,3.12))
                pose.look = max(-0.54,min(0.54,track.local.x*0.21))*pose.activity.performance.focused
            }
            if [.meal,.drink,.fish].contains(selected) {
                // Screen units are local to the settings camera.
                let time = t.truncatingRemainder(dividingBy:selected.duration+0.8)
                let weight = window(time,0,0.24,selected.duration,selected.duration+0.34)
                var item = DesktopFind(selected,at:.zero,screen:V4(-6,-4,6,4),low:V2(-3,-2),high:V2(3,2),
                                       unit:1,surprise:false)
                item.update(time,playAge:time,weight:weight,fade:weight,mouse:V2(10,10))
                var guide = Excursion(goal:.zero,heading:item.yaw)
                _ = item.perform(0,center:.zero,guide:&guide)
                pose.yaw = guide.heading
                pose.look = guide.look
                pose.sit = smooth(1.75,2.88,guide.rest)
                item.style(&pose.activity,center:.zero,dt:0)
                item.pose(&pose)
                previewItem = item.actor
            }
            return pose
        }
        if demo == .nap {
            // Show the actual desktop sequence on a shorter idle timer.
            var preview = options
            preview.sleepDelay = 3.9
            let spot = V2(750,540), bounds = V4(0,0,1512,982)
            if lastSample == 0 {
                for _ in 0..<25 { motion.step(0.1,mouse:spot,bounds:bounds,options:preview) }
            }
            if motion.idle >= 6.25 { motion.arouse() }
            motion.step(min(0.05,max(0.001,t-lastSample)),mouse:spot,bounds:bounds,options:preview)
            lastSample = t
            return motion.pose
        }
        guard demo == .play else { return demo.pose(t,energy:options.energy) }
        // Replay real pointer motion, including the settling turn. Only the
        // preview camera stays centred. Size and energy use the desktop controls.
        if lastSample == 0 {
            for _ in 0..<29 {
                motion.step(0.1,mouse:V2(750,540),bounds:V4(0,0,1512,982),options:options)
            }
        }
        let phase=max(0,t.truncatingRemainder(dividingBy:10.65) - 1.35)
        let march=smooth(0.7,2.72,phase)
        let run=smooth(2.9,4.05,phase)
        let reverse=smooth(4.21,5.5,phase)
        let turn=smooth(5.55,6.45,phase)
        let x:Float=750 - 162*march + 409*run - 247*reverse
        let y:Float=540 - 54*march - 49*run - 38*reverse + 141*turn
        motion.step(min(0.05,max(0.001,t-lastSample)),mouse:V2(x,y),bounds:V4(0,0,1512,982),options:options)
        lastSample=t
        return motion.pose
    }
}
