import Foundation
import simd

// 全局点坐标，Y 向上。状态栏图标的移动不改变走廊几何。
struct PerchZones: Equatable {
    var barMinY, barMaxY, barHeight: Float
    var notch: V4?
    var leftZone, trayZone: V4
    var ownStatusIcon: V4? = nil
    var menuBarHidden = false

    // 用户选择全屏继续活动时，按普通菜单栏高度保留走廊。
    var corridorHeight: Float { barHeight < 1 ? 25 : barHeight }

    var midX: Float {
        if let notch { return (notch.x + notch.z) / 2 }
        return (leftZone.x + trayZone.z) / 2
    }
}

enum TopScenario: Int {
    case notchPeek, topSleep, topRoam, vaultJump, notchTunnel, topEat, dodgeOpposite, notchHide
    case litter, bird, yarn
}

enum WorldActorKind { case none, bowl, litter, bird, yarn }

struct WorldActor {
    var kind: WorldActorKind
    var position: V2
    var velocity = V2.zero
    var facing: Float = 1
    var reveal: Float = 0
    var progress: Float = 1   // 碗中剩余的猫粮
    var phase: Float = 0
    var opacity: Float = 1
    var scale: Float = 1      // 每个模型单位对应的点数
}

extension TopPlayOptions {
    func allows(_ scene: TopScenario) -> Bool {
        switch scene {
        case .notchPeek: return notchZone && dailyLife
        case .topSleep, .topEat: return trayZone && dailyLife
        case .topRoam: return freeRoam
        case .vaultJump, .notchTunnel: return freeRoam && notchZone
        default: return false
        }
    }
}

private struct TopCorridor {
    let zones: PerchZones
    let size: Float
    let y: Float
    var unit: Float { size / 3.55 }
    var left: Float { zones.leftZone.x + 3 * unit }
    var right: Float { zones.trayZone.z - 3 * unit }
    var bowl: V2 {
        var x = zones.trayZone.z - 1.5 * unit
        if let icon = zones.ownStatusIcon, icon.z > x - 1.5 * unit {
            x = max(zones.trayZone.x + 4 * unit, icon.x - 1.5 * unit)
        }
        return V2(x,y - 0.79 * unit)
    }

    init(_ zones: PerchZones, size: Float, fit: Bool, peeking: Bool) {
        self.zones = zones
        self.size = size
        // 按实际取整的画布对齐脚底。大号只对齐顶边，允许脚掌探出菜单栏。
        let scale = (size / 3.55 * canvasSpan).rounded() / canvasSpan
        let offset: Float = peeking ? 1.32 : 1.51
        let headroom: Float = peeking ? 1.38 : size < 66 ? 1.54 : 2.28
        y = fit ? zones.barMinY + offset * scale : zones.barMaxY - headroom * scale
    }

    func peekX(side: Float, extend: Float) -> Float {
        let edge: Float
        if let n = zones.notch { edge = side < 0 ? n.x : n.z }
        else { edge = side < 0 ? zones.trayZone.z : zones.leftZone.x }
        return edge - side * lerp(2.2,-0.45,extend) * unit
    }

    func landing(_ side: Float) -> Float {
        guard let n = zones.notch else { return side < 0 ? left : right }
        return side < 0 ? n.x - 3 * unit : n.z + 3 * unit
    }
}

// 长驻场景保留自己的时间和道具。跨越是短暂的移动阶段，落地后继续原场景。
struct TopStage {
    private struct Crossing {
        let kind: TopScenario
        let from, to: Float
        var age: Float = 0
        var duration: Float { kind == .notchTunnel ? 0.74 : 0.42 }
    }

    private var scene: TopScenario?
    private var pending: TopScenario?
    private var crossing: Crossing?
    private var zones: PerchZones?
    private var random: ActivityRandom
    private var visitAge: Float = 0
    private var sceneDuration: Float { scene == .topRoam ? 18 : 12 }
    private var age: Float = 0
    private var mealAge: Float = 0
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

    init(seed: UInt64 = 1) { random = ActivityRandom(seed:seed) }

    mutating func trigger(_ scenario: TopScenario) { pending = scenario }

    mutating func reset() {
        self = TopStage(seed:random.seed)
    }

    func effectiveSize(options o: Options, perch: PerchZones) -> Float {
        guard active else { return o.size }
        switch o.top.sizeMode {
        case .keepSize: return o.size
        case .cozy: return min(o.size,max(54,perch.corridorHeight * 1.65))
        case .fitNotch:
            let extra: Float = scene == .notchPeek ? 1.12 : 1
            let side = floor(perch.corridorHeight * canvasSpan * extra / 3.02)
            return min(60,side / canvasSpan * 3.55) * lerp(0.9,1,smooth(0,0.18,visitAge))
        }
    }

    private mutating func choose(_ top: TopPlayOptions) -> TopScenario {
        let choices: [TopScenario] = [.notchPeek,.topRoam,.topSleep,.topEat]
        let available = choices.filter { top.allows($0) && $0 != scene }
        if available.isEmpty { return scene.flatMap { top.allows($0) ? $0 : nil } ?? .topRoam }
        return available[Int(random.next(0,Float(available.count)))]
    }

    private mutating func begin(_ next: TopScenario, in lane: TopCorridor, from x: Float) {
        scene = next
        age = 0
        mealAge = 0
        crossing = nil
        worldActor = nil
        peekSwitching = false
        peekExtend = 0
        center.x = min(lane.right,max(lane.left,x))
        let z = lane.zones
        direction = center.x < z.midX ? 1 : -1
        if let n = z.notch, center.x >= n.x, center.x <= n.z { center.x = lane.landing(-direction) }
        switch next {
        case .notchPeek:
            peekSide = z.notch == nil ? -1 : -direction
            center.x = lane.peekX(side:peekSide,extend:0)
        case .topSleep:
            center.x = lane.right
        case .topEat:
            worldActor = WorldActor(kind:.bowl,position:lane.bowl,scale:lane.unit)
        case .vaultJump, .notchTunnel:
            scene = .topRoam
            if z.notch != nil || next == .vaultJump {
                crossing = Crossing(kind:next,from:center.x,to:lane.landing(direction))
            }
        default: break
        }
    }

    private mutating func avoid(_ dt: Float, mouse: V2, lane: TopCorridor, top: TopPlayOptions) -> Bool {
        let z = lane.zones
        let inBand = mouse.y >= z.barMinY - 22
        let hold = inBand && top.avoidance == .dodgeOpposite
        let side: Float = mouse.x < z.midX ? -1 : 1
        let near = simd_distance(mouse,center)
        let fade = top.avoidance == .fade && inBand && near < 110
        opacity += ((fade ? 0.18 : 1) - opacity) * damp(16,dt)
        dodgeCooldown = max(0,dodgeCooldown-dt)
        sinceChase += dt
        outside = hold ? 0 : outside + dt
        if !hold && !peekSwitching { protectedSide = 0 }
        if scene == .notchHide {
            if outside >= 0.9 || top.avoidance != .dodgeOpposite || !top.hideInNotchOnChase || !top.notchZone {
                sinceChase = 10
                begin(top.allows(.notchPeek) ? .notchPeek : .topRoam,in:lane,from:lane.landing(peekSide))
            }
            return hold
        }
        guard hold, side != protectedSide, dodgeCooldown <= 0, crossing == nil, !peekSwitching else { return hold }
        let catSide: Float = center.x < z.midX ? -1 : 1
        let bowlNear = worldActor.map { ($0.position.x < z.midX ? -1 : 1) == side ||
                                      simd_distance(mouse,$0.position) < 130 } ?? false
        guard side == catSide || bowlNear || near < 130 else { return hold }
        protectedSide = side
        if sinceChase <= 3.2 && top.hideInNotchOnChase && top.notchZone && z.notch != nil {
            scene = .notchHide
            peekSide = -side
            peekExtend = 0
            center.x = z.midX
            worldActor = nil
        } else if scene == .notchPeek {
            peekSwitching = true
            switchAge = 0
        } else {
            if scene != .topSleep { scene = .topRoam }
            direction = -side
            crossing = Crossing(kind:.dodgeOpposite,from:center.x,to:side < 0 ? lane.right : lane.left)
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
                                 top: TopPlayOptions, pose p: inout Pose) {
        direction = goal >= center.x ? 1 : -1
        let speed = running ? max(480,lane.unit * 34) : lane.unit * 7
        var end = goal
        if let n = lane.zones.notch {
            let approach = lane.landing(-direction)
            let beyond = direction > 0 ? goal > n.z && center.x < n.x : goal < n.x && center.x > n.z
            if beyond {
                if !top.notchZone { end = approach }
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
        mealAge += dt
        p.brake = window(mealAge,0,0.07,0.11,0.27)
        p.squash = 1 - 0.12 * p.brake
        let t = mealAge - 0.25
        p.eating = window(t,-0.12,0.08,4.18,4.54)
        p.activity.eat(t)
        p.happy = max(p.activity.chew,p.activity.lick)
        if t < 4.2 {
            let beat = t.truncatingRemainder(dividingBy:0.7)
            if beat >= 0.41 && beat-dt < 0.41 { cue = .munch }
        }
        worldActor?.progress = 1 - sat(t/4.2)
        worldActor?.reveal = 1 - smooth(4.64,4.96,t)
        if t >= 4.96 {
            begin(top.allows(.notchPeek) ? .notchPeek : .topRoam,in:lane,from:center.x)
        }
    }

    // 返回 false 时，调度权交回桌面。暂停不推进场景和咀嚼时钟。
    mutating func step(_ dt: Float, mouse: V2, startX: Float, options o: Options, perch: PerchZones?,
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
        let held = top.avoidance == .dodgeOpposite && mouse.y >= z.barMinY - 22
        if top.scope == .both && visitAge >= 32 && !held && crossing == nil &&
           scene != .topEat && scene != .notchHide {
            reset()
            return false
        }
        let first = scene == nil
        var next = manual
        if next == nil {
            if let scene {
                let expired = age > sceneDuration && scene != .topEat
                let disabled = scene != .notchHide && !top.allows(scene) &&
                               (scene != .topRoam || (top.dailyLife && !held && crossing == nil))
                if disabled || (expired && !held && crossing == nil && scene != .notchHide) {
                    next = choose(top)
                } else if moved { next = scene == .notchHide ? .topRoam : scene }
            } else { next = top.allows(.notchPeek) ? .notchPeek : choose(top) }
        }
        if let next { scene = next }
        let size = effectiveSize(options:o,perch:z)
        let lane = TopCorridor(z,size:size,fit:top.sizeMode == .fitNotch,peeking:scene == .notchPeek)
        if let next {
            begin(next,in:lane,from:first || moved ? startX : center.x)
        }
        zones = z
        center.y = lane.y
        if scene == .topSleep && crossing == nil { center.x = center.x < z.midX ? lane.left : lane.right }
        if scene == .topEat {
            if !top.notchZone && center.x < z.trayZone.x {
                center.x = z.trayZone.x + 3 * lane.unit
                crossing = nil
            }
            worldActor?.position = lane.bowl
            worldActor?.scale = lane.unit
            if mealAge == 0 { worldActor?.reveal = smooth(0,0.28,age) }
        }
        let hold = avoid(dt,mouse:mouse,lane:lane,top:top)
        age += dt
        fps = 60
        p = Pose()
        p.energy = o.energy
        p.renderSize = size
        if let move = crossing {
            cross(dt,move,pose:&p)
        } else {
            switch scene {
            case .notchHide: fps = 12
            case .notchPeek: peek(dt,lane:lane,mouse:mouse,pose:&p)
            case .topSleep:
                p.sleep = smooth(0,0.46,age)
                p.yaw = center.x < z.midX ? 0.65 : -0.65
                p.tailSide = p.yaw > 0 ? -1 : 1
                p.sprawl = o.coat.longHair ? 0.72 * smooth(0.42,1.28,age) : 0
                p.squash = 1 - 0.075 * p.sleep
                p.tailCurl = p.sleep
                p.tailRise = 1 - p.sleep
                if age > 1.3 { fps = 12 }
            case .topEat: eat(dt,lane:lane,top:top,pose:&p,cue:&cue)
            case .topRoam:
                if !hold && top.freeRoam {
                    travel(dt,lane:lane,to:direction > 0 ? lane.right : lane.left,running:false,top:top,pose:&p)
                } else {
                    p.sit = 1
                    p.yaw = center.x < z.midX ? 0.5 : -0.5
                    fps = 30
                }
            default: break
            }
        }
        phase = (phase + dt * p.walk * lerp(2.2,3.1,p.run)).truncatingRemainder(dividingBy:1)
        p.phase = phase
        p.opacity = scene == .notchHide ? 0 : opacity
        if !hold && crossing == nil && scene != .topEat {
            p.opacity *= window(age,0,0.16,sceneDuration-0.22,sceneDuration)
        }
        if let n = z.notch { p.notchClip = (n - V4(center.x,center.y,center.x,center.y)) / lane.unit }
        if var actor = worldActor {
            actor.phase += dt
            actor.opacity = p.opacity
            if scene != .topEat { actor.reveal = max(0,actor.reveal-dt*9) }
            worldActor = actor.reveal > 0 || scene == .topEat ? actor : nil
        }
        return true
    }
}
