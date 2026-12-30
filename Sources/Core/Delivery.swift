import Foundation
import simd

// Atlas order is shared with workFriends. Match the reported client once,
// never a message body or the current foreground application.
enum Workmate: Int, CaseIterable {
    case codex, claude, antigravity, deepSeek

    init?(source: String) {
        let words = source.lowercased().split { !$0.isLetter && !$0.isNumber }
        if words.contains("codex") { self = .codex }
        else if words.contains("claude") { self = .claude }
        else if words.contains("antigravity") { self = .antigravity }
        else if words.contains("deepseek") { self = .deepSeek }
        else { return nil }
    }

    var side: Float { rawValue % 2 == 0 ? -1 : 1 }
}

enum WorkmateScene {
    enum Gesture: Int { case peek = 1, tug, highFive, puzzled }
    case party
    case solo(Workmate, Gesture, show: Float, beat: Float)

    var packed: V4 {
        switch self {
        case .party: return V4(-1,0,0,0)
        case let .solo(friend,gesture,show,beat):
            return V4(-2-Float(friend.rawValue),Float(gesture.rawValue),show,beat)
        }
    }
}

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
    var codeTaps = WorkPanel.Taps()
    var workmateMode = WorkmateMode.clean
    var workmate: Workmate?
    private static let hopPeriod: Float = 1.5
    var completionHops = 3
    // 从到达落点起算。最后一跳落地后停半拍，让爱心和笑脸一起淡出。
    private var completionEnd: Float { Float(completionHops-1)*Self.hopPeriod + 1.1 }
    private(set) var actor: WorldActor?
    var scripted: Bool { runner.current != nil }
    var active: Bool { scripted || action != nil || (state != .idle && (state != .done || age < completionEnd)) }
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

    private var alertPose: String { state == .waitingApproval && workmateMode == .partner ? "listen" : "puff" }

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
            case .alert: kind = alertPose
            case .celebrate: kind = "hop"; prop = .heart
            case .custom: kind = "peek"
            }
        } else {
            switch state {
            case .thinking: kind = "peek"
            case .working: kind = "console"
            case .waitingApproval: kind = alertPose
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
        case "console":
            let floor = -WorkPanel.bottom + 0.15
            return (floor,floor+1.94,1.80)
        case "keyboard":
            // 与 keyboardAt 共享五行键帽高度，另加底座、描边和抗锯齿余量。
            let bottom = -KeyLayout.grid.z + 2.5*KeyLayout.grid.y + 0.093 + 0.051 + 0.064 + 0.15
            return (bottom,bottom+1.82,1.62)
        case "hop","puff","listen": return (1.51,4.18,2.64)
        case "stretch": return (1.68,3.52,1.75)
        case "roll","dazed": return (2.15,4.0,1.85)
        default: return (1.60,3.42,1.62)
        }
    }

    // A visit is measured from arrival. The same beat animates the guest,
    // the ear or paw it touches, and the small impact on the display.
    private func visit(at t: Float) -> WorkmateScene? {
        guard !scripted, action == nil || (action == .alert && state == .waitingApproval) else { return nil }
        if workmateMode == .lively && state == .working { return .party }
        guard workmateMode == .partner, let workmate else { return nil }
        let gesture: WorkmateScene.Gesture
        let show, beat: Float
        switch state {
        case .working:
            let elapsed = t.truncatingRemainder(dividingBy:32)
            gesture = .peek
            show = window(elapsed,0.38,0.85,2.18,2.72)
            beat = window(elapsed,0.75,1.14,1.27,1.71)
        case .waitingApproval:
            gesture = .tug
            show = window(t,0.10,0.55,2.10,2.58)
            beat = window(t,0.61,0.83,0.91,1.17) + 0.75*window(t,1.26,1.47,1.52,1.80)
        case .done:
            // On the second hop there is time for both partners to wind up.
            let bounce = t-Self.hopPeriod
            gesture = .highFive
            show = window(bounce,-0.65,-0.21,0.66,1.10)
            beat = window(bounce,0.02,0.27,0.36,0.59)
        case .error:
            gesture = .puzzled
            show = window(t,0.12,0.58,2.34,2.81)
            beat = window(t,0.57,0.86,1.94,2.29)
        default: return nil
        }
        return show > 0.001 ? .solo(workmate,gesture,show:show,beat:beat) : nil
    }

    mutating func perform(_ dt: Float, center: V2, unit: Float, pose p: inout Pose, cue: inout Cue?) {
        let (kind,prop) = performance
        let t = scripted ? runner.elapsed : age
        let beat = t.truncatingRemainder(dividingBy:4.5)
        let weight = smooth(0,0.22,t) * (state == .done ? 1-smooth(completionEnd-0.36,completionEnd,t) : 1)
        p.activity = ActivityPose()
        p.activity.workmates = visit(at:t)
        p.sit = max(p.sit,weight)
        p.attention = 1
        switch kind {
        case "console":
            let panel = codeTaps.frame(at:t)
            p.activity.workPanel = panel
            p.tilt = -0.085 * panel.focus.x * panel.reveal
            p.slowBlink = window(t.truncatingRemainder(dividingBy:6.4),5.79,5.94,6.0,6.20)
        case "peek":
            p.tilt = weight * (0.68 + 0.30*sin(2*t))
            p.slowBlink = window(beat,0.8,1.3,1.5,2.1)
            p.activity.peek = weight
        case "keyboard":
            keyboard.advance(dt,reveal:smooth(0,0.38,t))
            if Int(t*5) != Int((t+dt)*5) { keyboard.tap(showBubble:false) }
            p.activity.keyboard = keyboard
        case "hop":
            let bounce = t.truncatingRemainder(dividingBy:Self.hopPeriod)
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
        case "listen":
            // Keep the ear within reach, even on the narrow taskbar.
            p.slowBlink = window(beat,3.11,3.29,3.35,3.59)
            p.interest = weight * (0.46+0.23*sin(2.6*t))
        case "puff","wash":
            if kind == "puff" { p.sit = 0 }
            p.activity.play(kind == "puff" ? .puff : .wash,age:beat,dt:dt,weight:weight,side:1)
        case "sleep": p.sleep = smooth(0,0.4,t)
        case "dazed":
            if workmateMode != .partner || t >= 4.5 {
                p.dazed = window(beat,0,0.32,2.28,3.05)
                p.fall = window(beat,0.35,0.84,2.10,2.84)
            }
            if t == 0 { cue = .dazed }
        default: break
        }
        var propSide: Float = p.yaw < 0 ? 1 : -1
        if state == .done, workmateMode == .partner, let workmate { propSide = -workmate.side }
        if case let .solo(friend,gesture,show,contact) = p.activity.workmates {
            let side = friend.side
            switch gesture {
            case .peek:
                p.tilt -= 0.055*side*contact
            case .tug:
                p.yaw = lerp(p.yaw,side*0.06,show)
                p.touchedEar = V2(side,contact)
                p.look = lerp(p.look,side*0.22,show)
                p.tilt = lerp(p.tilt,-side*(0.20+0.48*contact),show)
                p.slowBlink = max(p.slowBlink,0.75*contact)
            case .highFive:
                p.yaw = lerp(p.yaw,side*0.12,show)
                p.tilt -= side*0.10*contact
            case .puzzled:
                p.look = lerp(p.look,side*(0.15+0.19*contact),show)
                p.tilt = lerp(p.tilt,-side*(0.36+0.62*contact),show)
                p.slowBlink = window(t,1.46,1.57,1.61,1.78)
            }
        }
        if let prop {
            let side = propSide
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
