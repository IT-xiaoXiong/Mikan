import Foundation
import simd

// 全局点坐标，Y 向上。状态栏图标的移动不改变走廊几何。
struct PerchZones: Equatable {
    var barMinY, barMaxY, barHeight: Float
    var notch: V4?
    var leftZone, trayZone: V4
    var ownStatusIcon: V4? = nil
    var menuBarHidden = false
    // A shelf above the Windows taskbar only protects its own strip. The
    // entire desktop above it remains available for ordinary pointer use.
    var taskbar = false
    var topTaskbar = false
    func protects(_ mouse: V2) -> Bool {
        mouse.y >= barMinY-22 && (!taskbar || mouse.y <= barMaxY+12)
    }

    // 用户选择全屏继续活动时，按普通菜单栏高度保留走廊。
    var corridorHeight: Float { barHeight < 1 ? 25 : barHeight }

    // A negative edge keeps the last strip suspended under a fullscreen app.
    // No reserved horizontal edge means normal desktop play, even if pinned.
    static func taskbar(width: Float, height: Float, edge: Int, thickness: Float) -> PerchZones? {
        guard (abs(edge) == 1 || abs(edge) == 2), width >= 280, thickness >= 12,
              height > thickness+120 else { return nil }
        let h = min(50,thickness)
        let floor = abs(edge) == 1 ? thickness : height-h
        return PerchZones(barMinY:floor,barMaxY:floor+h,barHeight:h,notch:nil,
                          leftZone:V4(0,floor,width/2,floor+h),trayZone:V4(width/2,floor,width,floor+h),
                          menuBarHidden:edge < 0,taskbar:true,topTaskbar:abs(edge) == 2)
    }

    var midX: Float {
        if let notch { return (notch.x + notch.z) / 2 }
        return (leftZone.x + trayZone.z) / 2
    }
}

enum TopScenario: Int, CaseIterable {
    case notchPeek, topSleep, topRoam, vaultJump, notchTunnel, topEat, dodgeOpposite, notchHide
    case litter, bird, yarn, topWash, topHunt, tapIcon, topStretch
    case butterfly, fish, boxHide, topPuff

    // 旧场景编号同时用于 Windows 托盘，新增场景从 19 开始。
    case loaf, nuzzle, caress, knead, belly, beg, pray, shake, scratch, blep, sneeze, hiss, tail, chase, drink
    case sploot, startle, yawn, birdWatch, flutter
}

private struct TopCorridor {
    let zones: PerchZones
    let top: TopPlayOptions
    let size: Float
    let y: Float
    var unit: Float { size / 3.55 }
    private var margin: Float { min(3*unit,(zones.trayZone.z-zones.leftZone.x)*0.5) }
    var left: Float { zones.leftZone.x + margin }
    var right: Float { zones.trayZone.z - margin }
    func dish(_ kind: WorldActorKind) -> V2 {
        let margin = (kind == .litter ? 2.6 : 1.5) * unit
        var x = zones.trayZone.z - margin
        if let icon = zones.ownStatusIcon, icon.z > x - margin {
            x = max(zones.trayZone.x + 4 * unit, icon.x - margin)
        }
        return V2(x,y - (kind == .litter ? 0.91 : 0.79) * unit)
    }

    func ballRange(at x: Float) -> ClosedRange<Float> {
        guard let n = zones.notch else { return left...right }
        return x < zones.midX ? left...max(left,n.x-0.66*unit) : min(right,n.z+0.66*unit)...right
    }

    init(_ zones: PerchZones, size: Float, top: TopPlayOptions, pose: TopScenario?,
         delivery: (floor:Float,height:Float,headroom:Float)? = nil) {
        self.zones = zones
        self.top = top
        self.size = size
        // 按实际取整的画布对齐脚底。大号只对齐顶边，允许脚掌探出菜单栏。
        let scale = (size / 3.55 * canvasSpan).rounded() / canvasSpan
        let offset = delivery?.floor ?? pose?.fit.floor ?? 1.51
        let room = pose?.spec.headroom ?? (small:1.54,large:2.31)
        let headroom = size < 66 ? room.small : room.large
        // 自定义大号也可远大于桌面猫，跨刘海递送时按奔跑的耳尖高度留白。
        let messageRoom: Float = size < 66 ? 1.62 : top.sizeMode == .custom ? 2.31 : 2.05
        let clearance = delivery.map { max($0.headroom,messageRoom) } ?? headroom
        // 上置任务栏的大号自定义猫与 Mac 一样沿屏幕顶边定位，下置任务栏始终对齐脚底。
        let floorAligned = zones.taskbar && !(zones.topTaskbar && top.sizeMode == .custom)
        y = floorAligned || top.sizeMode == .fitNotch ? zones.barMinY + offset * scale :
            zones.barMaxY - clearance * scale
    }

    func peekX(side: Float, extend: Float) -> Float {
        let edge: Float
        if let n = zones.notch { edge = side < 0 ? n.x : n.z }
        else { edge = side < 0 ? zones.trayZone.z : zones.leftZone.x }
        return edge - side * lerp(2.2,-0.08,extend) * unit
    }

    func landing(_ side: Float) -> Float {
        guard let n = zones.notch else { return side < 0 ? left : right }
        return side < 0 ? n.x - 3 * unit : n.z + 3 * unit
    }

    func toy(_ kind: WorldActorKind, near x: Float) -> WorldActor {
        let range = ballRange(at:top.freeRoam ? x : right)
        let lo = top.freeRoam ? range.lowerBound : max(range.lowerBound,zones.trayZone.x + 3*unit)
        let hi = range.upperBound
        let side: Float = x < (lo+hi)/2 ? 1 : -1
        let margin = min(2*unit,max(0,(hi-lo)/2))
        let spot = max(lo+margin,min(hi-margin,x+side*6*unit))
        return WorldActor(kind:kind,position:V2(spot,y),facing:side,progress:0,scale:unit)
    }
}

// 长驻场景保留自己的时间和道具。跨越是短暂的移动阶段，落地后继续原场景。
struct TopStage {
    static let peekDuration: Float = 7.2
    private static let visitLimit: Float = 45

    private struct Crossing {
        let kind: TopScenario
        let from, to: Float
        var age: Float = 0
        var duration: Float { kind == .notchTunnel ? 0.74 : 0.42 }
    }

    private(set) var scene: TopScenario?
    private var played = Set<TopScenario>()
    private var pending: TopScenario?
    private var crossing: Crossing?
    private var zones: PerchZones?
    private var random: ActivityRandom
    private(set) var drives = PetDrives()
    private var interaction = TopInteraction()
    private var personality = CatPersonality()
    private var restScale: Float { 0.65 + 0.70*personality.laziness }
    private var arriving = false
    private var waking = false
    private var tray = LitterVisit()
    private var crossingsLeft = 0
    private var pivotTime: Float = 0
    private var greetingX: Float?
    private var rubAge: Float = 0
    var leavingTray: Bool { scene == .litter && tray.ready && pending == nil && worldActor?.kind == .litter }
    private var visitAge: Float = 0
    private var allowNap = true
    private var hover = HoverDwell()
    private var peekUntil = Self.peekDuration
    private var peekBreak: Float = 0
    private var typingBegan: Float?
    private static let stretch = TopScenario.topStretch.spec.duration.base
    private static let napAndStretch = TopScenario.topSleep.spec.duration.base + stretch
    private var tailJoin: (yaw: Float, sit: Float, side: Float)?
    private var ambush: BoxAmbush?
    private var boxX: Float = 0
    var allowsBrush = true
    var ambushCount: Int { ambush?.strikes ?? 0 }
    private var sceneDuration: Float {
        let length = scene?.spec.duration.seconds(peek:peekUntil,restScale:restScale) ?? 12
        return live && scene == .boxHide ? length+BoxAmbush.pause : length
    }
    private var age: Float = 0
    private var actionAge: Float = 0
    private var strikes = 0
    private var startX: Float = 0
    private var phase: Float = 0
    private var direction: Float = 1
    private var opacity: Float = 1
    private var dodgeCooldown: Float = 0
    private var sinceChase: Float = 10
    private var outside: Float = 0
    private var protectedSide: Float = 0
    private var switchAge: Float = 0
    private(set) var peekSwitching = false
    private(set) var peekSide: Float = -1
    private(set) var peekExtend: Float = 0
    private(set) var center = V2.zero
    private(set) var worldActor: WorldActor?
    private(set) var fps = 60
    private(set) var paused = false
    var scenario: TopScenario? { crossing?.kind ?? scene }
    var active: Bool { scene != nil || paused }
    var requested: Bool { pending != nil }

    func entry(near point: V2, options o: Options, zones: PerchZones) -> (V2,Float) {
        var sample = self
        sample.scene = .topRoam
        sample.arriving = true
        sample.visitAge = 0
        let size = sample.effectiveSize(options:o,perch:zones)
        let lane = TopCorridor(zones,size:size,top:o.top,pose:nil)
        let margin = max(size*3/3.55,o.unit*3.05)
        var x = point.x
        if let notch = zones.notch, x > notch.x-margin && x < notch.z+margin {
            x = x < zones.midX ? notch.x-margin : notch.z+margin
        }
        return (V2(min(lane.right,max(lane.left,x)),lane.y),size)
    }

    private let live: Bool
    init(seed: UInt64 = 1, live: Bool = false) {
        random = ActivityRandom(seed:seed)
        self.live = live
    }

    mutating func trigger(_ scenario: TopScenario) { pending = scenario }
    mutating func onKeyBeat() {
        guard !paused else { return }
        if scene == .notchPeek && typingBegan == nil { typingBegan = age }
        interaction.key()
    }
    mutating func endInput() { interaction.endInput() }

    mutating func reset(keepRequest: Bool = false) {
        // 回到桌面只收起本次场景，下次上楼继续这一轮。
        let saved = (drives,played,keepRequest ? pending : nil)
        self = TopStage(seed:random.seed,live:live)
        (drives,played,pending) = saved
    }

    func effectiveSize(options o: Options, perch: PerchZones) -> Float {
        guard active else { return o.size }
        switch o.top.sizeMode {
        case .custom: return o.top.customSize
        case .keepSize: return o.size
        case .cozy: return min(o.size,max(54,perch.corridorHeight * 1.65))
        case .fitNotch:
            let extra: Float = scene == .notchPeek && !arriving && crossing == nil ? 1.12 : 1
            let height: Float = arriving ? 3.02 : scene?.fit.height ?? 3.02
            let side = floor(perch.corridorHeight * canvasSpan * extra / height)
            return min(60,side / canvasSpan * 3.55) * lerp(0.9,1,smooth(0,0.18,visitAge))
        }
    }

    // 饥饿、疲劳和手动动作仍优先。性格只调整已经允许的场景。
    static func weight(_ scene: TopScenario, personality p: CatPersonality) -> Float {
        let trait: Float
        switch scene {
        case .topEat, .drink, .litter: trait = p.appetite
        case .topSleep, .topStretch, .loaf, .belly, .sploot, .yawn: trait = p.laziness
        case .caress, .nuzzle, .knead, .beg, .pray: trait = p.affection
        case .bird, .fish, .butterfly, .yarn, .tapIcon, .topHunt, .tail, .chase, .birdWatch, .flutter: trait = p.playfulness
        case .notchPeek, .topPuff, .hiss, .startle: trait = p.shyness
        case .boxHide: trait = (p.shyness+p.playfulness)*0.5
        default: return 1
        }
        return 0.15 + 1.7*trait
    }

    private mutating func choose(_ top: TopPlayOptions) -> TopScenario {
        // Preserve the weighted shuffle while giving the last hideout a rest.
        let available = TopScenario.activities.filter {
            top.allows($0) && $0 != scene && ($0 != .notchPeek || peekBreak <= 0) &&
                ($0 != .topSleep || allowNap)
        }
        if available.isEmpty { return scene.flatMap { top.allows($0) ? $0 : nil } ?? .topRoam }
        if available.allSatisfy(played.contains) { played.removeAll(keepingCapacity:true) }
        var remaining = available.filter { !played.contains($0) }
        if scene == .topSleep && remaining.contains(.topStretch) { return .topStretch }
        if remaining.contains(.topSleep) {
            if drives.energy < (scene == .litter ? 0.35 : 0.28) { return .topSleep }
            // 有睡觉场地时把伸懒腰留给自然醒。
            remaining.removeAll { $0 == .topStretch }
        }
        if drives.fullness < 0.35 && remaining.contains(.topEat) { return .topEat }
        if interaction.typing && remaining.contains(.notchPeek) { return .notchPeek }
        if scene == .topStretch && waking && remaining.contains(.topWash) { return .topWash }
        let p = personality
        if scene == .topRoam || scene == .notchPeek {
            let surprise: TopScenario = random.next(0,1) < 0.5 ? .boxHide : .topPuff
            if remaining.contains(surprise) && random.next(0,1) < 0.12*Self.weight(surprise,personality:p) { return surprise }
        }
        // 玩心旺盛时玩具最多加权 25%，所有剩余动作一起抽签。
        let gameWeight = 1 + max(0,drives.playfulness-0.5)*0.5
        return random.pick(remaining) {
            Self.weight($0,personality:p) * (TopScenario.games.contains($0) ? gameWeight : 1)
        }
    }

    private mutating func begin(_ next: TopScenario, in lane: TopCorridor) {
        scene = next
        played.insert(next)
        tray = LitterVisit()
        pivotTime = 0
        greetingX = nil
        rubAge = 0
        age = 0
        actionAge = 0
        strikes = 0
        crossing = nil
        worldActor = nil
        ambush = nil
        peekSwitching = false
        peekExtend = 0
        arriving = false
        let z = lane.zones
        direction = center.x < z.midX ? 1 : -1
        startX = center.x
        switch next {
        case .notchPeek:
            peekUntil = Self.peekDuration
            typingBegan = nil
            peekSide = z.notch == nil ? -1 : -direction
            arriving = true
        case .topSleep, .topWash, .topHunt, .topStretch, .topPuff:
            arriving = !waking
        case .fish, .boxHide:
            arriving = true
            worldActor = lane.toy(next == .fish ? .fish : .box,near:center.x)
            if next == .boxHide && live {
                ambush = BoxAmbush()
                boxX = worldActor?.position.x ?? center.x
            }
        case .butterfly:
            arriving = true
            worldActor = WorldActor(kind:.butterfly,position:center,facing:direction,progress:0,scale:lane.unit)
        case .topEat, .drink, .litter:
            let kind: WorldActorKind = next == .litter ? .litter : next == .drink ? .water : .bowl
            worldActor = WorldActor(kind:kind,position:lane.dish(kind),progress:kind == .litter ? 0 : 1,scale:lane.unit)
        case .bird:
            let perch = z.notch == nil ? lane.landing(direction) : lane.landing(-direction)
            worldActor = WorldActor(kind:.bird,position:V2(perch,lane.y),facing:direction,scale:lane.unit)
        case .yarn:
            let range = lane.ballRange(at:center.x)
            let edge = direction > 0 ? range.upperBound : range.lowerBound
            if abs(edge-center.x) < 4*lane.unit { direction = -direction }
            worldActor = WorldActor(kind:.yarn,position:V2(center.x+direction*1.8*lane.unit,lane.y),
                                    facing:direction,scale:lane.unit)
        case .vaultJump, .notchTunnel:
            scene = .topRoam
            if z.notch != nil || next == .vaultJump {
                crossing = Crossing(kind:next,from:center.x,to:lane.landing(direction))
            }
        default: arriving = next.sharedPose != nil
        }
    }

    // 场景计时从到达后开始。探头先走进最近的黑边，坐下前先给耳朵和尾巴腾出空间。
    // Return false if the scene can start now. A zero-length run would
    // otherwise point the cat to the right for a single frame.
    private mutating func approach(_ dt: Float, lane: TopCorridor, top: TopPlayOptions, pose p: inout Pose) -> Bool {
        let goal: Float
        if scene == .notchPeek {
            goal = lane.peekX(side:peekSide,extend:0)
        } else if let toy = worldActor, toy.kind == .fish || toy.kind == .box {
            goal = toy.position.x-toy.facing*(toy.kind == .fish ? 1.48 : 2.1)*lane.unit
            worldActor?.reveal = smooth(0,0.22,toy.phase)
            worldActor?.position.y = lane.y + (toy.kind == .fish ? 0.74 : -0.6)*lane.unit
            if toy.kind == .fish { worldActor?.progress = (lane.zones.barMaxY-lane.y)/lane.unit-0.74 }
        } else if scene == .topSleep || (!top.freeRoam && top.trayZone) {
            goal = lane.right
        } else {
            let x = min(lane.right,max(lane.left,startX))
            if lane.zones.notch == nil { goal = x }
            else if x < lane.zones.midX { goal = min(x,lane.landing(-1)) }
            else { goal = max(x,lane.landing(1)) }
        }
        if (live || tailJoin != nil) && abs(center.x-goal) < 0.01 {
            arriving = false
            startX = center.x
            return false
        }
        travel(dt,lane:lane,to:goal,running:true,top:top,speed:max(600,lane.unit*40),pose:&p)
        if abs(center.x-goal) < 0.01 && crossing == nil {
            arriving = false
            startX = center.x
        }
        if tailJoin != nil { tailJoin = (p.yaw,p.sit,p.tailSide) }
        return true
    }

    private mutating func avoid(_ dt: Float, mouse: V2, lane: TopCorridor, top: TopPlayOptions) -> Bool {
        let z = lane.zones
        let inBand = z.protects(mouse)
        let hold = inBand && top.avoidance == .dodgeOpposite
        let side: Float = mouse.x < z.midX ? -1 : 1
        let near = simd_distance(mouse,center)
        let propNear = worldActor.map { simd_distance(mouse,$0.position) } ?? .infinity
        let fade = top.avoidance == .fade && inBand && min(near,propNear) < 110
        let target = propNear < near ? worldActor?.position ?? center : center
        hover.update(dt,cursor:mouse,target:target,near:fade,unit:lane.unit)
        opacity += ((hover.age > 0.48 ? 0.18 : 1) - opacity) * damp(hover.age > 0.48 ? 13 : 22,dt)
        dodgeCooldown = max(0,dodgeCooldown-dt)
        sinceChase += dt
        outside = hold ? 0 : outside + dt
        if !hold && !peekSwitching { protectedSide = 0 }
        if scene == .notchHide {
            if outside >= 0.9 || top.avoidance != .dodgeOpposite || !top.hideInNotchOnChase || !top.notchZone {
                sinceChase = 10
                let hiddenSide = peekSide
                begin(top.allows(.notchPeek) ? .notchPeek : .topRoam,in:lane)
                if scene == .notchPeek {
                    if z.taskbar { peekSide = hiddenSide }
                    center.x = lane.peekX(side:peekSide,extend:0)
                    arriving = false
                }
            }
            return hold
        }
        guard hold, side != protectedSide, dodgeCooldown <= 0, crossing?.kind != .dodgeOpposite,
              !peekSwitching else { return hold }
        let catSide: Float = center.x < z.midX ? -1 : 1
        let propOnSide = worldActor.map { ($0.position.x < z.midX ? -1 : 1) == side } ?? false
        guard side == catSide || propOnSide || min(near,propNear) < 130 else { return hold }
        protectedSide = side
        if worldActor?.kind == .heart { worldActor = nil }
        let atEdge = scene == .notchPeek && !arriving
        arriving = false
        if sinceChase <= 3.2 && top.hideInNotchOnChase && top.notchZone && (z.notch != nil || z.taskbar) {
            scene = .notchHide
            crossing = nil
            peekSide = -side
            peekExtend = 0
            if z.taskbar {
                // Finish the escape at the nearest outside edge before hiding.
                peekSide = center.x < z.midX ? 1 : -1
                crossing = Crossing(kind:.dodgeOpposite,from:center.x,to:lane.peekX(side:peekSide,extend:0))
            } else { center.x = z.midX }
            worldActor = nil
        } else if atEdge && z.notch != nil {
            peekSwitching = true
            switchAge = 0
        } else {
            if scene != .topSleep && !atEdge { scene = .topRoam }
            direction = -side
            if atEdge { peekSide = side }
            let goal = atEdge ? lane.peekX(side:side,extend:1) : side < 0 ? lane.right : lane.left
            crossing = Crossing(kind:.dodgeOpposite,from:center.x,to:goal)
        }
        sinceChase = 0
        return true
    }

    private mutating func peek(_ dt: Float, lane: TopCorridor, mouse: V2, pose p: inout Pose) {
        if peekSwitching {
            switchAge += dt
            peekExtend = max(0,peekExtend-dt/0.09)
            if switchAge >= 0.15 {
                peekSide = lane.zones.notch == nil ? protectedSide : -protectedSide
                peekSwitching = false
                dodgeCooldown = 0.42
            }
        } else { peekExtend = min(1,peekExtend + dt/0.23) }
        center.x = lane.peekX(side:peekSide,extend:smooth(0,1,peekExtend))
        if peekSwitching && peekExtend == 0 {
            let other = lane.peekX(side:-protectedSide,extend:0)
            center.x = lerp(center.x,other,smooth(0.09,0.15,switchAge))
        }
        let delta = mouse - center
        p.look = 0.48 * delta.x / max(80,simd_length(delta))
        p.peekSide = peekSide
        let breath = 0.95 + 0.05 * sin(age * 1.6)
        p.peekTilt = peekExtend * (0.36 * breath + 0.04 * peekSide * p.look)
        p.yaw = 0
        p.sit = 1
        p.attention = smooth(0,240,-delta.y)
        p.tailSide = -peekSide
        if peekExtend == 1 { fps = 30 }
    }

    private mutating func cross(_ dt: Float, _ move: Crossing, pose p: inout Pose) {
        let t = sat((move.age + dt) / move.duration)
        let tunnel = move.kind == .notchTunnel
        let u = tunnel ? 0.5 * (smooth(0,0.36,t) + smooth(0.64,1,t)) : smooth(0.09,0.91,t)
        center.x = lerp(move.from,move.to,u)
        direction = move.to > move.from ? 1 : -1
        p.yaw = direction * 1.47
        p.run = 1
        p.walk = 1
        p.hop = tunnel ? 0 : 0.54 * sin(.pi * u)
        p.brake = window(t,0.79,0.92,0.94,1)
        p.mouthOpen = move.kind == .dodgeOpposite ? window(t,0,0.1,0.35,0.6) : 0
        p.squash = 1 - 0.12 * (window(t,0,0.07,0.09,0.2) + p.brake) - (tunnel ? 0.16 : 0)
        if t >= 1 {
            if move.kind == .dodgeOpposite { dodgeCooldown = 0.42 }
            crossing = nil
        } else { crossing?.age += dt }
    }

    private mutating func travel(_ dt: Float, lane: TopCorridor, to goal: Float, running: Bool,
                                 top: TopPlayOptions, speed override: Float? = nil, pose p: inout Pose) {
        direction = goal >= center.x ? 1 : -1
        let speed = override ?? (running ? max(480,lane.unit * 34) : lane.unit * 7)
        var end = goal
        if let n = lane.zones.notch {
            let approach = lane.landing(-direction)
            let beyond = direction > 0 ? goal > n.z && center.x < n.x : goal < n.x && center.x > n.z
            if beyond {
                if !top.notchZone && !running { end = approach }
                else if !top.notchZone { end = goal }
                else if (approach-center.x)*direction <= speed*dt {
                    let kind: TopScenario = running || random.next(0,1) < 0.5
                        ? .vaultJump : .notchTunnel
                    crossing = Crossing(kind:kind,from:center.x,to:lane.landing(direction))
                    end = center.x
                }
            }
        }
        let distance = end-center.x
        center.x += min(speed*dt,max(-speed*dt,distance))
        p.yaw = 1.45 * direction
        p.walk = 1
        p.run = running ? 1 : 0
        p.stride = running ? 3.6 : 3.2
        p.attention = running ? 1 : 0
        if !running && crossing == nil && center.x == end { direction = -direction }
    }

    private mutating func eat(_ dt: Float, lane: TopCorridor, top: TopPlayOptions,
                              pose p: inout Pose, cue: inout Cue?) {
        // Groom in place while the original scene is still active. The shuffle
        // keeps a full, independent wash available later in the same round.
        let done: Float = scene == .drink ? Pastime.drink.groomingStart : 5.21
        if actionAge >= done {
            actionAge += dt
            // A short pair of licks and a single wipe before resuming patrol.
            let t = (actionAge-done)*1.5
            worldActor = nil
            p.sit = smooth(0,0.39,t)
            p.yaw = lerp(1.02,0.29,p.sit)
            p.tailSide = 1
            p.activity.play(.wash,age:t,dt:dt,weight:window(t,0,0.24,2.43,2.78),side:-1)
            if t >= 2.78 {
                let follow = [TopScenario.litter,.topWash].filter { top.allows($0) && !played.contains($0) }
                if scene == .topEat && !follow.isEmpty && random.next(0,1) < 0.25 {
                    let p = personality
                    begin(random.pick(follow) { Self.weight($0,personality:p) },in:lane)
                } else { begin(choose(top),in:lane) }
            }
            return
        }
        guard let bowl = worldActor else { return }
        let seat = bowl.position.x - 1.87 * lane.unit
        p.yaw = 1.02
        p.look = -0.24
        p.attention = 0.7
        if age < 0.36 { return }
        if abs(seat-center.x) > 0.01 {
            travel(dt,lane:lane,to:seat,running:true,top:top,pose:&p)
            return
        }
        actionAge += dt
        p.brake = window(actionAge,0,0.07,0.11,0.27)
        p.squash = 1 - 0.12 * p.brake
        if scene == .drink {
            let t = actionAge
            let weight = window(t,0,0.24,4.62,Pastime.drink.groomingStart)
            p.activity.drink(t,weight:weight)
            p.eating = weight*window(t,0,0.31,3.94,4.62)
            p.happy = p.activity.lick
            worldActor?.progress = 1-0.64*smooth(0.3,4.1,t)
            worldActor?.reveal = 1-smooth(4.48,Pastime.drink.groomingStart,t)

            return
        }
        let t = actionAge - 0.25
        p.eating = window(t,-0.12,0.08,4.18,4.54)
        p.activity.eat(t)
        p.happy = max(p.activity.chew,p.activity.lick)
        if t < 4.2 {
            let beat = t.truncatingRemainder(dividingBy:0.7)
            if beat >= 0.41 && beat-dt < 0.41 { cue = .munch }
        }
        worldActor?.progress = 1 - sat(t/4.2)
        worldActor?.reveal = 1 - smooth(4.64,4.96,t)
        if actionAge >= done {
            drives.fullness = 1
            drives.playfulness = sat(drives.playfulness+0.3)
        }
    }

    // 返回 false 时，调度权交回桌面。暂停不推进场景和咀嚼时钟。
    // 刘海附近沿用走廊的跨越动作，演出期间暂停自主轮换。
    mutating func deliver(_ dt: Float, _ delivery: inout Delivery, mouse: V2, startX: Float,
                          options o: Options, perch z: PerchZones, pose p: inout Pose, cue: inout Cue?) {
        if scene != .topRoam || zones != z || paused {
            reset(keepRequest:true)
            scene = .topRoam
            zones = z
            center.x = startX
        }
        worldActor = nil
        arriving = false
        paused = false
        visitAge += dt
        age = 0
        fps = 60
        let fit = delivery.topFit
        let regular = effectiveSize(options:o,perch:z)
        let fitted = floor(z.corridorHeight*canvasSpan/fit.height)/canvasSpan*3.55
        let size = o.top.sizeMode == .fitNotch ? min(regular,fitted) : regular
        let lane = TopCorridor(z,size:size,top:o.top,pose:nil,delivery:fit)
        center.y = lane.y
        p = Pose()
        p.renderSize = size
        let nearNotch = z.notch != nil && o.top.notchZone
        var goal = nearNotch ? lane.landing(1) : lane.right
        if delivery.side == "left" { goal = lane.left }
        if delivery.side == "right" { goal = lane.right }
        if delivery.scripted && delivery.side == "pointer" {
            if delivery.destination == nil { delivery.destination = mouse }
            goal = min(lane.right,max(lane.left,delivery.destination?.x ?? mouse.x))
            if nearNotch { goal = goal < z.midX ? min(goal,lane.landing(-1)) : max(goal,lane.landing(1)) }
        }
        if z.protects(mouse) && abs(mouse.x-goal) < 120 {
            goal = mouse.x < z.midX ? lane.right : lane.left
        }
        if let move = crossing {
            cross(dt,move,pose:&p)
        } else if abs(center.x-goal) > 0.1 {
            travel(dt,lane:lane,to:goal,running:true,top:o.top,speed:1250,pose:&p)
        } else {
            p.yaw = center.x < z.midX ? 0.24 : -0.24
            delivery.perform(dt,center:center,unit:lane.unit,pose:&p,cue:&cue,options:o)
            // 落座后头部随键盘展开而降低。只在顶边对齐时补回净空，走动和头饰保留原余量。
            let reveal = p.activity.keyboard.reveal
            if reveal > 0 && !z.taskbar && o.top.sizeMode != .fitNotch &&
                (o.activeCustomCat.map { $0.hat == .none } ?? (o.decoration == .none)) {
                center.y += (size < 66 ? 0.32 : 0.45)*lane.unit*reveal
            }
        }
        phase = (phase + dt*p.walk*3.1).truncatingRemainder(dividingBy:1)
        p.phase = phase
        if let n = z.notch { p.notchClip = (n - V4(center.x,center.y,center.x,center.y))/lane.unit }
    }

    mutating func step(_ dt: Float, mouse: V2, startX initialX: Float, options o: Options, perch: PerchZones?,
                       visit: Bool, pose p: inout Pose, cue: inout Cue?) -> Bool {
        let top = o.top
        guard var z = perch, top.scope != .desktopOnly else {
            if active || pending != nil { reset() }
            return false
        }
        let unavailable = !top.hasZone || (z.menuBarHidden && top.hideInFullscreen)
        if unavailable {
            if top.scope == .both {
                if active {
                    let resume = top.hasZone ? scene : nil
                    reset()
                    pending = resume
                }
                return false
            }
            paused = true
            fps = 12
            p.opacity = scene == nil ? 0 : max(0,p.opacity - dt*6)
            worldActor?.opacity = p.opacity
            return true
        }
        if z.barHeight < 1 { z.barHeight = z.corridorHeight; z.barMinY = z.barMaxY - z.barHeight }
        let moved = zones?.barMaxY != z.barMaxY || zones?.barHeight != z.barHeight ||
                    zones?.leftZone != z.leftZone || zones?.trayZone != z.trayZone || zones?.notch != z.notch
        if paused { opacity = p.opacity; paused = false }
        let request = pending
        pending = nil
        let manual = request.flatMap { top.allows($0) ? $0 : nil }
        guard scene != nil || manual != nil || visit || top.scope == .topOnly else { return false }
        if moved || scene == nil || manual != nil {
            visitAge = 0
            sinceChase = 10
            protectedSide = 0
            dodgeCooldown = 0
        }
        visitAge += dt
        peekBreak = max(0,peekBreak-dt)
        let held = top.avoidance == .dodgeOpposite && z.protects(mouse)
        if !o.habits.typing { interaction.endInput() }
        let canTease = scene == .notchPeek && peekExtend > 0.85 && !peekSwitching &&
                       !z.protects(mouse) && abs(mouse.x-center.x) < 280
        personality = o.resolvedPersonality
        interaction.advance(dt,teaserX:canTease ? mouse.x : nil,affection:personality.affection)
        if canTease && interaction.teaserAge < dt { peekUntil = max(12,age+5.4) }
        if scene != nil { drives.advance(dt,scene:scene,pose:p,personality:personality) }
        let occupied = arriving || crossing != nil || held || peekSwitching || scene == .notchHide
        let playingPeek = scene == .notchPeek && peekUntil > Self.peekDuration && age < peekUntil
        if top.scope == .both && visitAge >= Self.visitLimit && !occupied && !playingPeek &&
           scene != .topSleep && (scene != .topStretch || age >= sceneDuration) {
            reset()
            return false
        }
        let first = scene == nil
        // A short visit must leave room to reach the tray, sleep and stretch.
        // Otherwise pick another scene before heading home.
        let travelTime = max(0,z.trayZone.z-center.x)/600 + 1
        allowNap = top.scope != .both || o.habits.mode != .roam ||
            visitAge + travelTime + Self.napAndStretch*restScale <= Self.visitLimit
        var next = manual
        if next == nil {
            if let scene {
                // Brief encouragement for typing. Only intentional play keeps extending the visit.
                let cheerUntil = min(Self.peekDuration+7,(typingBegan ?? 0)+8.4)
                let accompany = age < cheerUntil && (interaction.typing || interaction.cheerPending)
                let stay = scene == .notchPeek && (accompany || interaction.teasing || worldActor?.kind == .heart)
                // A nap begun near the end of a desktop visit still needs
                // time to gather the paws and stretch before returning.
                let wakeForHome = top.scope == .both && scene == .topSleep &&
                    visitAge >= Self.visitLimit - Self.stretch*restScale && top.allows(.topStretch)
                let expired = (age > sceneDuration || wakeForHome) && !stay
                let disabled = scene != .notchHide && !top.allows(scene) &&
                               (scene != .topRoam || (top.dailyLife && !held && crossing == nil))
                if disabled || (expired && !occupied) {
                    if scene == .notchPeek { peekBreak = 14 }
                    next = choose(top)
                } else if moved { next = scene == .notchHide ? .topRoam : scene }
            } else { next = choose(top) }
        }
        if let next {
            tailJoin = (scene == .tail || next == .tail) ? (p.yaw,p.sit,p.tailSide) : nil
            waking = scene == .topSleep && next == .topStretch
            scene = next
            arriving = !waking
        }
        let size = effectiveSize(options:o,perch:z)
        let lane = TopCorridor(z,size:size,top:top,pose:arriving || crossing != nil ? nil : scene)
        if first || moved { center.x = min(lane.right,max(lane.left,initialX)) }
        if let next {
            begin(next,in:lane)
        }
        zones = z
        center.y = lane.y
        if scene == .topEat || scene == .drink || scene == .litter || scene == .tapIcon {
            if let kind = worldActor?.kind {
                worldActor?.position = lane.dish(kind)
                if actionAge == 0 { worldActor?.reveal = smooth(0,0.28,age) }
            }
        }
        worldActor?.scale = lane.unit
        let hold = avoid(dt,mouse:mouse,lane:lane,top:top)
        if !arriving { age += dt }
        fps = 60
        let previous = p.activity.performance
        p = Pose()
        p.energy = o.energy
        p.renderSize = size
        if !arriving && (scene == .bird || scene == .butterfly) {
            chaseFlyer(dt,lane:lane,top:top,pose:&p,cue:&cue)
        }
        if let move = crossing {
            cross(dt,move,pose:&p)
        } else if !arriving || !approach(dt,lane:lane,top:top,pose:&p) {
            switch scene {
            case .notchHide: fps = 12
            case .notchPeek: peek(dt,lane:lane,mouse:mouse,pose:&p)
            case .topSleep:
                p.sleep = smooth(0,0.46,age)
                if o.top.sizeMode == .fitNotch { center.y += 0.06*lane.unit*p.sleep }
                p.yaw = center.x < z.midX ? 0.65 : -0.65
                p.tailSide = p.yaw > 0 ? -1 : 1
                p.sprawl = o.isLongHair ? smooth(0.42,1.35,age) : 0
                p.squash = 1 + (0.018*sin(age*2.04) - 0.075) * p.sleep
                if age > 1.3 { fps = 12 }
            case .topStretch:
                if age <= dt { cue = .wake }
                let side: Float = center.x < z.midX ? 1 : -1
                let stretchAge = age/restScale
                p.yaw = side * lerp(0.65,1.5,smooth(0,0.48,stretchAge))
                p.tailSide = p.yaw > 0 ? -1 : 1
                p.sleep = waking ? 1-smooth(0,0.32,stretchAge) : 0
                p.sprawl = o.isLongHair ? p.sleep : 0
                p.squash = 1-0.075*p.sleep
                p.stretch = window(stretchAge,0.15,0.55,1.45,2.05)
                p.happy = 0.85*p.stretch
            case .topEat, .drink: eat(dt,lane:lane,top:top,pose:&p,cue:&cue)
            case .fish: catchFish(dt,lane:lane,pose:&p,cue:&cue)
            case .boxHide: hideInBox(dt,lane:lane,mouse:mouse,options:o,pose:&p,cue:&cue)
            case .topPuff:
                let side: Float = center.x < z.midX ? 1 : -1
                p.yaw = -1.13*side
                p.activity.play(.puff,age:age,dt:dt,weight:window(age,0,0.2,4,4.4),side:side)
                if age >= 0.86 && age-dt < 0.86 { cue = .yowl }
            case .litter: litter(dt,lane:lane,top:top,mouse:mouse,pose:&p,cue:&cue)
            case .yarn: playYarn(dt,lane:lane,pose:&p,cue:&cue)
            case .tapIcon: tapIcon(dt,lane:lane,top:top,pose:&p,cue:&cue)
            case .topWash, .topHunt:
                let side: Float = center.x < z.midX ? 1 : -1
                let weight = window(age,0,0.24,sceneDuration-0.4,sceneDuration)
                p.sit = 1
                p.yaw = (scene == .topHunt ? -side : side)*0.42
                p.tailSide = -side
                p.activity.play(scene == .topWash ? .wash : .hunt,age:age,dt:dt,weight:weight,side:side)
            case .topRoam:
                if !hold && top.freeRoam {
                    travel(dt,lane:lane,to:direction > 0 ? lane.right : lane.left,running:false,top:top,pose:&p)
                } else {
                    p.sit = 1
                    p.yaw = center.x < z.midX ? 0.5 : -0.5
                    fps = 30
                }
            default:
                if let action = scene?.sharedPose {
                    let side: Float = startX < z.midX ? -1 : 1
                    let weight = window(age,0,0.24,action.duration-0.24,action.duration)
                    p.activity.play(action,age:age,dt:dt,weight:weight,side:side)
                    p.stagePosture(action,time:age,side:side)
                    if action == .tail {
                        p.pursueTail(o.resolvedAppearance,time:age,side:side,weight:weight)
                    }
                    if Wildlife.supports(action) {
                        let track = Wildlife(kind:action,age:age,weight:weight,side:-side)
                        let range = lane.ballRange(at:center.x)
                        let area = V4(range.lowerBound,lane.y-1.5*lane.unit,range.upperBound,lane.y+1.9*lane.unit)
                        worldActor = track.actor(center:center,unit:lane.unit,bounds:area)
                        p.look = max(-0.54,min(0.54,track.local.x*0.21))*p.activity.performance.focused
                        if age >= track.voice && age-dt < track.voice { cue = track.bird ? .chatter : .sneeze }
                    }
                    if action == .chase {
                        // 追扑只在当前一侧起落，给刘海和屏幕边缘留出整个画布。
                        let left = z.notch != nil && startX >= z.midX ? lane.landing(1) : lane.left
                        let right = z.notch != nil && startX < z.midX ? lane.landing(-1) : lane.right
                        let sign: Float = right-startX >= startX-left ? 1 : -1
                        let distance = max(0,min(3.6*lane.unit,sign > 0 ? right-startX : startX-left))
                        p.yaw = sign*1.12
                        center.x = startX+sign*distance*PlayMotion.jumpProgress(age)
                    }
                    if let sound = p.activity.performance.cue(after:previous) { cue = sound }
                }
            }
        }
        if let join = tailJoin, !arriving && crossing == nil {
            // Let the paws step around and the haunch settle before the
            // next pose takes over, even if it faces the opposite way.
            let w = smooth(0,0.34,age)
            let turn = wrap(p.yaw-join.yaw)
            p.yaw = join.yaw+turn*w
            p.sit = lerp(join.sit,p.sit,w)
            if scene == .tail && join.sit > 0 { p.tailSide = join.side }
            p.walk = max(p.walk,sin(.pi*w)*sat(abs(turn))*(1-p.sit))
            if w >= 1 { tailJoin = nil }
        }
        p.stepScale = o.stepSize.factor
        phase = (phase + dt * p.walk * lerp(2.2,3.1,p.run)/sqrt(p.stepScale)).truncatingRemainder(dividingBy:1)
        p.phase = phase
        p.opacity = scene == .notchHide && crossing == nil ? 0 : opacity
        if !arriving && !hold && !peekSwitching && crossing == nil && (p.peekSide != 0 || p.sit == 1) {
            p.typingCheer = interaction.beat
            if p.peekSide != 0 && interaction.teasing {
                let t = interaction.teaserAge
                p.attention = 1
                p.happy = 0.8
                p.look *= 1.45
                p.teaserResponse = PawBeat.amount(t) + PawBeat.amount(t-0.62)
                if [PawBeat.contact,0.62+PawBeat.contact].contains(where:{ t >= $0 && t-dt < $0 }) {
                    cue = .pat
                }
            }
            if interaction.cheerPending && worldActor == nil {
                let side: Float = p.peekSide != 0 ? p.peekSide : p.yaw < 0 ? -1 : 1
                let spot = center + V2(side*1.94,0.35)*lane.unit
                worldActor = WorldActor(kind:.heart,position:spot,scale:lane.unit)
            }
            if interaction.teasing || interaction.sinceKey < 0.3 || worldActor?.kind == .heart { fps = 60 }
        }
        // 停笔时正在奔跑或摆弄道具，不把这次鼓励留到下一个动作。
        interaction.cheerPending = false
        if let n = z.notch {
            p.notchClip = (n - V4(center.x,center.y,center.x,center.y)) / lane.unit
            // 大号探头时，肩背仍留在黑块一侧，脸和爪可自由探出下沿。
            if scene == .notchPeek { p.notchClip.y = -canvasSpan/2 }
        }
        if var actor = worldActor {
            if actor.kind != .yarn { actor.phase += dt }
            actor.opacity = p.opacity
            if actor.kind == .heart && crossing == nil {
                actor.position.y += 0.46*lane.unit*dt
                actor.reveal = window(actor.phase,0,0.16,0.78,1.3)
            } else if scene == .topRoam { actor.reveal = max(0,actor.reveal-dt*9) }
            worldActor = actor.reveal == 0 && (scene == .topRoam || actor.kind == .heart) ? nil : actor
        }
        return true
    }
}

private extension TopStage {
    // 抬爪、落点和声音共用 PawBeat 的接触时刻。
    func pat(_ t: Float, left: Bool, dt: Float, sound: Cue, pose p: inout Pose, cue: inout Cue?) {
        if left {
            p.leftAge = t
            p.left = PawBeat.amount(t)
        } else {
            p.rightAge = t
            p.right = PawBeat.amount(t)
        }
        if t >= PawBeat.contact && t-dt < PawBeat.contact { cue = sound }
    }

    mutating func litter(_ dt: Float, lane: TopCorridor, top: TopPlayOptions, mouse: V2,
                         pose p: inout Pose, cue: inout Cue?) {
        let seat = lane.dish(.litter).x
        if actionAge == 0 && abs(center.x-seat) > 0.01 {
            if age > 0.28 { travel(dt,lane:lane,to:seat,running:true,top:top,pose:&p) }
            return
        }
        actionAge += dt
        let t = actionAge
        if t < LitterVisit.exitAt {
            p.yaw = 0.84 - 1.68*smooth(3.24,3.76,t)
            worldActor?.progress = LitterVisit.fill(t)
            if let beat = LitterVisit.beat(t) {
                p.look = t < 1.62 ? -0.38 : 0.38
                p.attention = 0.45
                pat(beat.age,left:beat.left,dt:dt,sound:.scratch,pose:&p,cue:&cue)
            } else {
                p.sit = window(t,1.6,1.89,3.11,3.40)
                p.squash = 1-0.14*p.sit
                p.drowsy = 0.65*p.sit
            }
            return
        }
        let freeLeft = lane.zones.notch != nil ? lane.landing(1) : lane.left
        if !tray.ready {
            worldActor?.progress = 0
            let exit = min(seat,max(freeLeft,seat-LitterVisit.reach*lane.unit))
            if abs(center.x-exit) > 0.01 {
                let walk = smooth(0,0.29,t-LitterVisit.exitAt)
                travel(dt,lane:lane,to:exit,running:false,top:top,speed:3.48*walk*lane.unit,pose:&p)
                p.yaw = -lerp(0.84,1.16,walk)
                p.stride = 1.62
                return
            }
            tray.settle(dt,arrived:true)
            // A slightly open shoulder keeps the ear tips inside a 25 pt bar.
            p.yaw = -1.16
            p.look = 0.38*window(tray.outside,0.03,0.26,1.64,1.98)
            tray.shake(&p.activity,weight:1)
            return
        }
        // Desktop visits dismount via BarTrip. Pinned cats stay inside the
        // enabled bar zones and greet the pointer along the same horizontal.
        if worldActor?.kind == .litter {
            worldActor = nil
            crossingsLeft = random.next(0,1) < 0.5 ? 4 : 6
        }
        let left = top.notchZone ? lane.left : freeLeft
        let leap = top.notchZone && lane.zones.notch != nil
        let gap = leap ? lane.landing(1)-lane.landing(-1) : 0
        let speed = max(1,lane.right-left-gap)/(leap ? 0.90 : 1.32)
        if pivotTime > 0 {
            // Shift the weight onto the front paws and walk the hind feet
            // around. Never flip 166 degrees in a single frame at the edge.
            pivotTime = max(0,pivotTime-dt)
            let phase = 1-pivotTime/0.30
            let load = sin(.pi*phase)
            p.yaw = direction*lerp(1.45,-1.45,smooth(0,1,phase))
            p.walk = 1
            p.run = 1-load
            p.brake = 0.54*load
            p.squash = 1-0.06*load
            p.stride = lerp(3.8,1.28,load)
            if pivotTime == 0 { direction = -direction }
            return
        }
        if top.freeRoam && crossingsLeft > 0 && lane.right > left {
            let target = crossingsLeft%2 == 0 ? left : lane.right
            travel(dt,lane:lane,to:target,running:true,top:top,speed:speed,pose:&p)
            if abs(target-center.x) < 0.01 && crossing == nil {
                crossingsLeft -= 1
                pivotTime = 0.30
            }
            p.stride = 3.8
            return
        }
        if greetingX == nil {
            var x = min(lane.right,max(left,mouse.x))
            if let n = lane.zones.notch, x > n.x-3*lane.unit && x < n.z+3*lane.unit {
                x = lane.landing(x < lane.zones.midX ? -1 : 1)
            }
            greetingX = top.freeRoam ? x : center.x
        }
        if let x = greetingX, abs(center.x-x) > 0.01 {
            travel(dt,lane:lane,to:x,running:true,top:top,speed:speed,pose:&p)
            return
        }
        rubAge += dt
        let side: Float = center.x < mouse.x ? -1 : 1
        p.yaw = lerp(1.16*direction,-side*0.46,smooth(0,0.36,rubAge))
        p.activity.play(.nuzzle,age:rubAge,dt:dt,weight:1,side:side)
        if rubAge >= Pastime.nuzzle.duration {
            begin(choose(top),in:lane)
        }
    }

    mutating func chaseFlyer(_ dt: Float, lane: TopCorridor, top: TopPlayOptions,
                            pose p: inout Pose, cue: inout Cue?) {
        guard var flyer = worldActor else { return }
        let u = lane.unit
        let side: Float = startX < lane.zones.midX ? 1 : -1
        let plain = lane.zones.notch == nil
        let fliesAcross = !plain && top.notchZone
        let butterfly = flyer.kind == .butterfly
        let nose = startX + side*0.32*u
        let origin = butterfly ? nose : lane.landing(plain ? side : -side)
        let flight = fliesAcross ? side : -side
        let end = fliesAcross ? min(lane.right,max(lane.left,lane.landing(side)+side*7*u))
                              : side > 0 ? lane.left : lane.right
        let t = age - (butterfly ? 3.1 : 1.8)
        flyer.facing = t < 0 ? -side : flight
        flyer.reveal = smooth(0,0.25,age)
        if !butterfly && (age <= dt || (t >= 0 && t < dt)) { cue = .chirp }
        if butterfly && t < 0 {
            let approach = smooth(0,2,age)
            let wave = V2(side*(4+0.64*sin(age*6)),0.54+0.57*sin(age*8))
            flyer.position = V2(nose,lane.y-0.12*u) + wave*(1-approach)*u
            flyer.progress = smooth(1.7,2,age)
            p.yaw = 0.26*side
            p.attention = 1
            p.look = side*0.46*(1-approach)
            p.sit = 1
            p.drowsy = 0.2*approach
        } else if t < 0 {
            let stalk = smooth(0,1.8,age)
            center.x = lerp(startX,origin-side*3.5*u,stalk)
            flyer.position = V2(origin,lane.y + (abs(sin(age*7))*0.38-0.55)*u)
            p.yaw = side*1.34
            p.gather = 0.8
            p.walk = 1
            p.stride = 1.24
            p.squash = 0.88
        } else {
            let f = smooth(0,0.57,t)
            flyer.progress = butterfly ? 1-smooth(0,0.15,t) : 1
            let lift = butterfly ? 0.73*sin(.pi*f) + 0.20*sin(12*t) - 0.12 : sin(.pi*f)*1.14-0.55
            flyer.position = V2(lerp(origin,end,f),lane.y+lift*u)
            let target = end-flight*1.55*u
            if actionAge == 0 && (abs(target-center.x) > 0.01 || t < 0.57) {
                if crossing == nil && abs(target-center.x) > 0.01 {
                    travel(dt,lane:lane,to:target,running:true,top:top,pose:&p)
                }
            } else {
                actionAge += dt
                let leap = window(actionAge,0,0.16,0.22,0.46)
                p.hop = 0.7*leap
                p.left = leap
                p.leftAge = actionAge
                p.yaw = flight*1.18
                p.look = -flight*0.4
                p.mouthOpen = 0.5*leap
                if butterfly {
                    if actionAge >= PawBeat.contact && actionAge-dt < PawBeat.contact { cue = .pat }
                } else if actionAge <= dt { cue = .hop }
                let escape = smooth(butterfly ? 0.20 : 0.08,0.62,actionAge)
                flyer.position += V2(2.8*flight,4.6)*u*escape
                flyer.reveal = 1-escape
                if actionAge >= 1.36 {
                    begin(choose(top),in:lane)
                    return
                }
            }
        }
        worldActor = flyer
    }

    mutating func playYarn(_ dt: Float, lane: TopCorridor, pose p: inout Pose, cue: inout Cue?) {
        guard var ball = worldActor else { return }
        let u = lane.unit
        let walls = lane.ballRange(at:ball.position.x)
        let span = walls.upperBound-walls.lowerBound
        ball.reveal = window(age,0,0.22,8.6,9)
        ball.position.y = lane.y + (1.3*(1-smooth(0,0.32,age))-0.8)*u
        actionAge += dt
        let distance = ball.position.x-center.x
        if strikes < 4 && actionAge > 1.6 && abs(distance) < 2*u {
            actionAge = 0
            ball.facing = ball.position.x < (walls.lowerBound+walls.upperBound)/2 ? 1 : -1
            ball.velocity = .zero
        }
        let beat = actionAge-0.24
        if beat < 0.42 {
            pat(beat,left:ball.facing > 0,dt:dt,sound:.pat,pose:&p,cue:&cue)
            if beat >= PawBeat.contact && beat-dt < PawBeat.contact {
                ball.velocity.x = ball.facing*max(32*u,span*1.65)
                strikes += 1
            }
        }
        ball.velocity.x *= exp(-0.68*dt)
        ball.position.x += ball.velocity.x*dt
        ball.phase += ball.velocity.x*dt/u
        if !walls.contains(ball.position.x) {
            ball.position.x = min(walls.upperBound,max(walls.lowerBound,ball.position.x))
            ball.velocity.x *= -0.84
        }
        direction = distance > 0 ? 1 : -1
        p.yaw = direction*1.36
        p.attention = 1
        if abs(distance) > 1.6*u && beat > 0.25 {
            center.x += direction*min(abs(distance)-1.6*u,max(18*u,span*0.72)*dt)
            p.walk = 1
            p.run = 1
        }
        if strikes == 2 {
            let roll = sat((beat-0.27)/0.68)
            p.tuck = window(roll,0,0.18,0.78,1)
            p.roll = ball.facing*tau*smooth(0.12,0.88,roll)
            p.happy = p.tuck
        }
        worldActor = ball
    }

    mutating func tapIcon(_ dt: Float, lane: TopCorridor, top: TopPlayOptions,
                          pose p: inout Pose, cue: inout Cue?) {
        let target = lane.zones.ownStatusIcon.map { ($0.x+$0.z)/2 } ?? lane.right
        let seat = max(lane.zones.trayZone.x+2*lane.unit,target-1.55*lane.unit)
        if abs(center.x-seat) > 0.01 {
            travel(dt,lane:lane,to:seat,running:true,top:top,pose:&p)
            return
        }
        actionAge += dt
        p.sit = 1
        p.yaw = 0.78
        p.look = 0.32
        p.turn = 0.6
        pat(actionAge-0.5,left:true,dt:dt,sound:.pat,pose:&p,cue:&cue)
        pat(actionAge-1.32,left:false,dt:dt,sound:.pat,pose:&p,cue:&cue)
        p.happy = window(actionAge,1.5,1.85,2.78,3.2)
        if actionAge >= 3.2 {
            begin(choose(top),in:lane)
        }
    }
}

private extension TopStage {
    mutating func catchFish(_ dt: Float, lane: TopCorridor, pose p: inout Pose, cue: inout Cue?) {
        guard var fish = worldActor else { return }
        let side = fish.facing
        let sway = sin(fish.phase*4.6)
        let first = window(age,0.38,0.68,0.78,1.04)
        let second = window(age,1.29,1.59,1.72,2.06)
        let caught = smooth(1.65,2.18,age)
        p.yaw = 0.98*side
        p.attention = 0.83
        p.look = -0.24*side + 0.16*sway*(1-caught)
        p.gather = window(age,0.06,0.25,0.32,0.5) + window(age,1.04,1.18,1.24,1.45)
        p.hop = 0.74*first + 0.85*second
        p.left = p.hop
        p.right = p.hop
        p.leftAge = 0.08
        p.rightAge = 0.08
        p.mouthOpen = second
        if [0.38,1.29].contains(where:{ age >= $0 && age-dt < $0 }) { cue = .hop }
        let t = age-2.1
        if t >= 0 {
            p.eating = window(t,0,0.14,1.42,1.9)
            p.activity.eat(t)
            p.happy = window(t,0.12,0.32,1.62,2.04)
            if [0.41,1.11].contains(where:{ t >= $0 && t-dt < $0 }) { cue = .munch }
        }
        let bait = V2(side*1.48+0.28*sway,0.82+0.07*abs(sway))
        let bite = V2(side*1.06,-0.51-0.34*p.activity.sniff)
        fish.position = center + (bait + (bite-bait)*caught)*lane.unit
        fish.progress = age < 1.68 ? max(0,(lane.zones.barMaxY-fish.position.y)/lane.unit) : 0
        fish.reveal = smooth(0,0.22,fish.phase)*(1-smooth(2.24,3.71,age))
        worldActor = fish
    }

    mutating func hideInBox(_ dt: Float, lane: TopCorridor, mouse: V2, options o: Options, pose p: inout Pose, cue: inout Cue?) {
        guard var box = worldActor else { return }
        let actual = age
        let age = live ? BoxAmbush.clock(actual,top:true) : actual
        if ambush != nil { box.position.x = boxX }
        let dive = smooth(0.53,1.03,age)
        let exit = smooth(3.13,3.81,age)
        let inside = dive-exit
        let pop = window(age,2.53,2.76,2.89,3.16)
        center.x = lerp(startX,box.position.x,inside)
        p.yaw = box.facing*1.06*(1-dive) - box.facing*1.18*exit
        p.attention = 0.65*(1-inside)
        p.activity.sniff = window(age,0.03,0.16,0.37,0.52)
        p.hop = 0.48*window(age,0.53,0.73,0.76,1.03) + 0.85*pop + 0.5*sin(.pi*exit)
        p.sit = inside
        p.boxDepth = window(age,0.82,1.1,2.53,2.76)
        p.squash = 1-0.28*p.boxDepth
        p.mouthOpen = 0.6*pop
        p.happy = pop
        if age >= 2.53 && age-dt < 2.53 { cue = .hop }
        box.progress = p.boxDepth
        box.position.y = lane.y-0.58*lane.unit
        if var play = ambush {
            // Keep the real menu/taskbar strip free. Tease along the adjacent
            // stretch of desktop, never on a system icon.
            let z = lane.zones
            let gap = z.taskbar && !z.topTaskbar ? mouse.y-z.barMaxY-12 : z.barMinY-22-mouse.y
            let cursor = V2((mouse.x-boxX)/lane.unit,gap/max(32,2*lane.unit)-0.86)
            let style = PerformanceProfile(o.nature)
            play.advance(dt,t:actual-1.14,cursor:cursor,unit:lane.unit,
                         allowed:allowsBrush && !z.protects(mouse) && gap >= 0,style:style)
            play.pose(&p,weight:p.boxDepth,cat:o.resolvedAppearance,style:style)
            box.position.x += play.wobble*lane.unit
            if play.sound { cue = play.missed ? .rustle : .pat }
            ambush = play
        }
        box.reveal = smooth(0,0.23,box.phase)*(1-smooth(3.66,4.12,age))
        worldActor = box
    }
}
