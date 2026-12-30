import Foundation
import simd

// 两个场地只决定落点，共用动作时钟、键盘和道具。走到首个落点才开始表演。
struct Delivery {
    var action: ReminderAction?
    var state: AgentState = .idle
    var runner = ActionScriptRunner()
    var destination: V2?
    var side = "pointer"
    private(set) var age: Float = 0
    private var scriptAge: Float = 0
    private var keyboard = TinyKeyboard()
    private(set) var actor: WorldActor?
    var scripted: Bool { runner.current != nil }
    var active: Bool { scripted || action != nil || state != .idle }
    var speech: String? {
        if age > 0, case let .say(text,_) = runner.current { return text }
        return nil
    }

    mutating func prepare(_ dt: Float) {
        actor = nil
        // 移动和避让也计入剧本预算，避免移动目标一直拖住下一步。
        if scripted {
            scriptAge += dt
            if scriptAge >= 30 { runner.cancel(); return }
        }
        if case let .move(to) = runner.current, to != side {
            side = to
            destination = nil
        }
    }

    private var performance: (String,WorldActorKind?) {
        var kind = "sit"
        var prop: WorldActorKind?
        if let step = runner.current {
            switch step {
            case let .pose(name,_): kind = name
            case let .prop(name,_):
                switch name {
                case "cup": prop = .cup
                case "pill": prop = .pill
                case "heart": prop = .heart
                default: prop = .bowl
                }
            default: break
            }
        } else if let action {
            switch action {
            case .water: prop = .cup
            case .pill: prop = .pill
            case .typing,.report,.weekly: kind = "keyboard"
            case .stretch: kind = "stretch"
            case .alert: kind = "puff"
            case .celebrate: kind = "hop"; prop = .heart
            case .custom: kind = "peek"
            }
        } else {
            switch state {
            case .thinking: kind = "peek"
            case .working: kind = "keyboard"
            case .waitingApproval: kind = "puff"
            case .error: kind = "dazed"
            case .done: kind = "hop"; prop = .heart
            case .idle: break
            }
        }
        return (kind,prop)
    }

    // 传话与表演共用同一个姿势判定，剧本切换步骤时同步改变栏上净空。
    var topFit: (floor:Float, height:Float, headroom:Float) {
        switch performance.0 {
        case "keyboard":
            // 与 keyboardAt 共享五行键帽高度，另加底座、描边和抗锯齿余量。
            let bottom = -KeyLayout.grid.z + 2.5*KeyLayout.grid.y + 0.093 + 0.051 + 0.064 + 0.15
            return (bottom,bottom+1.82,1.62)
        case "hop","puff": return (1.51,4.18,2.64)
        case "stretch": return (1.68,3.52,1.75)
        case "roll","dazed": return (2.15,4.0,1.85)
        default: return (1.60,3.42,1.62)
        }
    }

    mutating func perform(_ dt: Float, center: V2, unit: Float, pose p: inout Pose, cue: inout Cue?) {
        let (kind,prop) = performance
        let t = scripted ? runner.elapsed : age
        let beat = t.truncatingRemainder(dividingBy:4.5)
        let weight = smooth(0,0.22,t)
        p.activity = ActivityPose()
        p.sit = max(p.sit,weight)
        p.attention = 1
        switch kind {
        case "peek":
            p.tilt = weight * (0.68 + 0.30*sin(2*t))
            p.slowBlink = window(beat,0.8,1.3,1.5,2.1)
            p.activity.peek = weight
        case "keyboard":
            keyboard.advance(dt,reveal:smooth(0,0.38,t))
            if Int(t*5) != Int((t+dt)*5) { keyboard.tap(showBubble:false) }
            p.activity.keyboard = keyboard
        case "hop":
            let bounce = t.truncatingRemainder(dividingBy:1.5)
            p.hop = max(0,sin(.pi*sat(bounce/0.62)))
            p.happy = weight
            p.mouthOpen = p.hop
        case "pat":
            p.leftAge = t.truncatingRemainder(dividingBy:0.8)
            p.left = PawBeat.amount(p.leftAge)
        case "roll":
            let roll = sat(t/0.82)
            p.tuck = window(roll,0,0.20,0.78,1)
            p.roll = tau*smooth(0.08,0.92,roll)
        case "stretch":
            p.sit = 0
            p.stretch = window(beat,0,0.55,1.85,2.5)
            p.happy = p.stretch
        case "puff","wash":
            if kind == "puff" { p.sit = 0 }
            p.activity.play(kind == "puff" ? .puff : .wash,age:beat,dt:dt,weight:weight,side:1)
        case "sleep": p.sleep = smooth(0,0.4,t)
        case "dazed":
            p.dazed = window(beat,0,0.32,2.28,3.05)
            p.fall = window(beat,0.35,0.84,2.10,2.84)
            if t == 0 { cue = .dazed }
        default: break
        }
        if let prop {
            let side: Float = p.yaw < 0 ? 1 : -1
            var offset = V2(1.46*side,0.12+0.08*sin(4*t))
            if prop == .heart { offset.y += 0.65*p.hop }
            if prop == .bowl { offset.y = -0.8 }
            if prop == .cup || prop == .pill {
                p.teaserResponse = weight
                p.happy = prop == .cup ? weight : 0
                p.slowBlink = window(beat,0.58,0.76,0.9,1.08)
                if prop == .pill && t == 0 { cue = .chirp }
            }
            actor = WorldActor(kind:prop,position:center+offset*unit,reveal:weight,phase:t,scale:unit)
        }
        age += dt
        if scripted {
            runner.advance(dt)
        } else if age >= 4.5 { action = nil }
    }
}
