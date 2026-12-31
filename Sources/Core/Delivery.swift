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
    // 桌面与顶部都会重建当前姿态。跨帧的阻尼和音效触点留在各自的演出实例。
    private var scriptBase: (channels: V4, squash: Float, yaw: Float)?
    private var previousPerformance = PlayMotion()
    private var keyboard = TinyKeyboard()
    var codeTaps = WorkPanel.Taps()
    var office = WorkActing()
    var workmateMode = WorkmateMode.clean
    var workmate: Workmate?
    var workingMask = 0
    private static let hopPeriod: Float = 1.5
    var completionHops = 3
    // 从到达落点起算。最后一跳落地后停半拍，让爱心和笑脸一起淡出。
    private var completionEnd: Float { Float(completionHops-1)*Self.hopPeriod + 1.1 }
    private(set) var actor: WorldActor?
    var scripted: Bool { runner.current != nil }
    var active: Bool {
        scripted || action != nil || (state != .idle &&
            (state != .done || age < office.doffTime+completionEnd+office.stretchTime))
    }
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

    private var alertPose: ScriptPoseSpec { state == .waitingApproval && workmateMode == .partner ? .listen : .puff }

    private var performance: (pose: ScriptPoseSpec, prop: ScriptPropSpec?) {
        if let step = runner.current {
            switch step {
            case let .pose(key,_): return (ScriptPoseSpec.byKey[key]!,nil)
            case let .prop(key,_): return (.sit,ScriptPropSpec.byKey[key]!)
            default: return (.sit,nil)
            }
        }
        if let action {
            switch action {
            case .water: return (.sit,.cup)
            case .pill: return (.sit,.pill)
            case .typing,.report,.weekly: return (.keyboard,nil)
            case .stretch: return (.stretch,nil)
            case .alert: return (alertPose,nil)
            case .celebrate: return (.hop,.heart)
            case .custom: return (.peek,nil)
            }
        }
        switch state {
        case .thinking: return (.peek,nil)
        case .working: return (.console,nil)
        case .waitingApproval: return (alertPose,nil)
        case .error: return (.dazed,nil)
        case .done: return (.hop,.heart)
        case .idle: return (.sit,nil)
        }
    }

    var topFit: ScriptPoseSpec.Fit {
        let fit = performance.pose.topFit
        guard scripted else { return fit }
        // 姿态切换时画布和落脚线也要平滑回到坐姿，避免栏上整只猫上下跳动。
        let rest = ScriptPoseSpec.sit.topFit, w = runner.weight
        return (lerp(rest.floor,fit.floor,w),lerp(rest.height,fit.height,w),lerp(rest.headroom,fit.headroom,w))
    }

    private mutating func animateScript(_ step: ScriptStep, at t: Float, weight w: Float,
                                        seat: Float, yaw: Float, dt: Float, pose p: inout Pose, cue: inout Cue?) {
        switch step {
        case .say,.wait:
            p.squash = 1+0.016*w*sin(3.6*age)
            p.slowBlink = window(t.truncatingRemainder(dividingBy:3.7),0.82,1.03,1.12,1.39)
            if case .say = step {
                let syllable = sin(16*t+0.7*sin(5*t))
                p.look = -0.48*yaw*w
                p.tilt = w*(0.22*sin(2.8*t)+0.10)
                p.mouthOpen = w*(0.12+0.66*max(0,syllable))*(0.85+0.15*cos(6*t))
                p.happy = w*(0.60+0.12*sin(3.3*t))
            }
        default: break
        }
        // 收势回到同一坐姿。按时间阻尼，不把完整骨架或脚印跨帧混合。
        if p.activity.performance.pursuit != nil {
            // The hip channels below already damp this ramp, and the rig eases
            // the tail around the haunch. Easing here too makes it whip through
            // the middle of the sit. A glance too brief for a turn stays seated.
            let rise = min(0.70,step.duration*0.42)
            let stand: Float = step.duration < 1.45 ? 0 : sat(min(t,step.duration-t)/rise)
            p.sit = lerp(seat,p.sit,stand)
        } else { p.sit = lerp(seat,p.sit,w) }
        if w < 1 { p.yaw = yaw + wrap(p.yaw-yaw)*w }
        var channels = V4(p.sit,p.look,p.tilt,p.happy)
        if let previous = scriptBase {
            let amount = damp(22,dt)
            channels = previous.channels+(channels-previous.channels)*amount
            p.squash = lerp(previous.squash,p.squash,amount)
            p.yaw = previous.yaw + wrap(p.yaw-previous.yaw)*amount
        }
        scriptBase = (channels,p.squash,p.yaw)
        (p.sit,p.look,p.tilt,p.happy) = (channels.x,channels.y,channels.z,channels.w)
        if p.activity.performance.pursuit != nil {
            // On abbreviated cycles the hips may still be rising as the
            // chase begins. Leave room for the plume to clear the cheek.
            let upright = 1-p.sit
            p.activity.performance.spin = min(p.activity.performance.spin,upright*upright)
            p.walk = p.activity.performance.spin
        }
        p.slowBlink *= w
        let performance = p.activity.performance
        if let sound = performance.cue(after:previousPerformance) { cue = sound }
        previousPerformance = performance
    }

    // 道具与视线共用朝向和动作时钟，常规提醒仍沿用原来的回应。
    private func present(_ prop: ScriptPropSpec, side: Float, center: V2, unit: Float, at t: Float,
                         weight w: Float, pose p: inout Pose, cue: inout Cue?) -> WorldActor {
        let beat = t.truncatingRemainder(dividingBy:4.5)
        var offset = prop.offset
        offset.x *= side
        offset.y += prop.bob*sin(4*t)
        var progress: Float = 1
        if scripted {
            p.look = side*w*(0.52+0.035*sin(3*t))
            p.activity.side = side
        }
        switch prop.kind {
        case .heart:
            if scripted {
                p.happy = w
                p.slowBlink = 0.50+0.20*sin(4*t)
                p.hop = 0.10*w*max(0,sin(5*t))
                p.tilt = 0.24*w*sin(5*t)
            }
            offset.y += 0.65*p.hop
        case .cup,.pill:
            p.teaserResponse = w
            p.happy = prop.kind == .cup ? w : 0
            p.slowBlink = window(beat,0.58,0.76,0.9,1.08)
            if prop.kind == .pill && (scripted ? runner.previousElapsed < 0 : t == 0) { cue = .chirp }
        case .butterfly,.bird:
            if prop.kind == .butterfly { progress = 0 }
            let flutter = sin(4*t)
            offset.x += side*0.13*sin(3*t)
            p.look += side*w*0.11*sin(3*t)
            p.interest = w*(0.82+0.16*flutter)
            p.tilt = side*w*(0.32+0.18*flutter)
            p.activity.peek = 0.19*w
        case .yarn,.fish:
            if prop.kind == .fish { progress = 0 }
            else { offset.x += 0.12*sin(2*t) }
            let tap = t.truncatingRemainder(dividingBy:1.16)-0.32
            let paw = 0.68*w*PawBeat.amount(tap)
            if side > 0 { p.leftAge = tap; p.left = paw }
            else { p.rightAge = tap; p.right = paw }
            p.activity.sniff = w*(0.18+0.08*sin(5*t))
            p.happy = 0.56*w
            if runner.crossed(0.32+PawBeat.contact,period:1.16) { cue = .pat }
        case .box:
            progress = 0.75+0.12*sin(2*t)
            p.activity.sniff = w*(0.26+0.18*sin(7*t))
            p.activity.peek = 0.30*w
            p.tilt = side*0.27*w
        case .bowl,.water:
            p.eating = w
            if prop.kind == .water {
                progress = 0.67
                p.activity.drink(beat,weight:w)
            } else {
                p.activity.eat(beat)
                p.activity.sniff = (0.32+0.48*p.activity.sniff)*w
                p.activity.chew *= w
                p.activity.lick *= w
            }
        default: break
        }
        return WorldActor(kind:prop.kind,position:center+offset*unit,facing:-side,
                          reveal:w,progress:progress,phase:t,scale:unit*prop.scale)
    }

    // A visit is measured from arrival. The same beat animates the guest,
    // the ear or paw it touches, and the small impact on the display.
    private func visit(at t: Float) -> WorkmateScene? {
        guard !scripted, action == nil || (action == .alert && state == .waitingApproval) else { return nil }
        if state == .working && (workmateMode == .lively || (workmateMode == .partner && workingMask.nonzeroBitCount > 1)) { return .party }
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

    mutating func perform(_ dt: Float, center: V2, unit: Float, pose p: inout Pose, cue: inout Cue?,
                          options: Options = Options()) {
        let (spec,prop) = performance
        let t = scripted ? runner.elapsed : max(0,age-office.doffTime)
        let beat = t.truncatingRemainder(dividingBy:4.5)
        let weight = scripted ? runner.weight :
            smooth(0,0.22,t) * (state == .done ? 1-smooth(completionEnd-0.36,completionEnd,t) : 1)
        let catchingBug = !scripted && action == nil && state == .error && workmateMode != .clean
        let restingYaw = p.yaw
        let seat = max(p.sit,scripted ? smooth(0,0.22,age) : weight)
        p.activity = ActivityPose()
        if state == .done && !scripted && action == nil && office.finish(age,end:completionEnd,pose:&p) {
            age += dt
            return
        }
        p.activity.workmates = visit(at:t)
        if case .party = p.activity.workmates, workmateMode == .partner { p.activity.workingMask = workingMask }
        p.sit = seat
        p.attention = 1
        switch spec.animation {
        case .console:
            if scripted && runner.previousElapsed < 0 { codeTaps = WorkPanel.Taps() }
            var panel = codeTaps.frame(at:scripted ? t : WorkActing.typingTime(t))
            if scripted { panel.reveal *= weight }
            p.activity.workPanel = panel
            p.tilt = -0.085 * panel.focus.x * panel.reveal
            p.slowBlink = window(t.truncatingRemainder(dividingBy:6.4),5.79,5.94,6.0,6.20)
            if !scripted {
                actor = office.work(t,dt:dt,center:center,unit:unit,helpers:workmateMode != .clean,pose:&p)
            }
        case .peek:
            p.tilt = weight * (0.68 + 0.30*sin(2*t))
            p.slowBlink = window(beat,0.8,1.3,1.5,2.1)
            p.activity.peek = weight
        case .keyboard:
            keyboard.advance(dt,reveal:smooth(0,0.38,t) * (scripted ? weight : 1))
            if Int(t*5) != Int((t+dt)*5) { keyboard.tap(showBubble:false) }
            p.activity.keyboard = keyboard
        case .hop:
            let bounce = t.truncatingRemainder(dividingBy:Self.hopPeriod)
            p.hop = max(0,sin(.pi*sat(bounce/0.62)))
            if scripted {
                p.hop *= weight
                if runner.crossed(0,period:Self.hopPeriod) { cue = .hop }
            }
            p.happy = weight
            p.mouthOpen = p.hop
        case .pat:
            p.leftAge = t.truncatingRemainder(dividingBy:0.8)
            p.left = PawBeat.amount(p.leftAge)*weight
            if runner.crossed(PawBeat.contact,period:0.8) { cue = .pat }
        case .roll:
            // 即使用户缩短步骤，也要完成整圈，不能对旋转角直接乘淡出权重。
            let roll = sat(t/min(0.82,runner.current?.duration ?? 0.82))
            p.tuck = window(roll,0,0.20,0.78,1)*weight
            p.roll = tau*smooth(0.08,0.92,roll)
        case .stretch:
            p.sit = 0
            p.stretch = window(beat,0,0.55,1.85,2.5)
            if scripted {
                p.stretch *= weight
                if runner.crossed(0,period:4.5) { cue = .wake }
            }
            p.happy = p.stretch
        case .listen:
            // Keep the ear within reach, even on the narrow taskbar.
            p.slowBlink = window(beat,3.11,3.29,3.35,3.59)
            p.interest = weight * (0.46+0.23*sin(2.6*t))
            if !scripted && state == .waitingApproval { WorkActing.listen(t,pose:&p) }
        case let .activity(action):
            var time = action == .puff || action == .wash ? beat : t.truncatingRemainder(dividingBy:action.duration)
            var turns: Float = 2
            if action == .tail, let step = runner.current {
                // 最后一轮按剩余时长排整圈。淡入淡出只过渡起始朝向，
                // 不在半圈处对 ±π 两侧的角度乘权重。太短时仅做预备动作。
                let start = t-time
                if step.duration < start+action.duration {
                    // 原曲线在 0.44...3.34 秒内转两圈。按绝对结束时刻比较，避免尾段减法丢精度。
                    turns = step.duration >= start+2.9 ? 2 : step.duration >= start+1.45 ? 1 : 0
                    time = turns == 0 ? min(time,0.31) : time*action.duration/(step.duration-start)
                }
            }
            p.activity.play(action,age:time,dt:dt,weight:weight,side:1)
            let seatedSide = p.tailSide
            p.stagePosture(action,time:time,side:1,tailTurns:turns)
            if action == .tail {
                // The uncoiling tail must start on the same haunch as the
                // preceding sit. The pursuit itself follows activity.side.
                p.tailSide = seatedSide
                p.pursueTail(options.resolvedAppearance,time:time,side:1,weight:weight,scriptedTurns:turns)
            }
            if turns == 0, let step = runner.current, step.duration < 0.46 { p.yaw = restingYaw }
        case .sleep: p.sleep = smooth(0,0.4,t)*weight
        case .dazed:
            if !catchingBug || t >= 4.5 {
                p.dazed = window(beat,0,0.32,2.28,3.05)
                p.fall = window(beat,0.35,0.84,2.10,2.84)
            }
            if scripted {
                p.dazed *= weight
                p.fall *= weight
            }
            if scripted ? runner.previousElapsed < 0 : t == 0 { cue = .dazed }
        case .sit: break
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
            actor = present(prop,side:propSide,center:center,unit:unit,at:t,weight:weight,pose:&p,cue:&cue)
        }
        if catchingBug {
            // Finish the catch before the next dazed beat starts.
            let show = window(t,0.24,0.64,3.68,4.42)
            let struggle = sin(15*t)*show
            let reach = window(t,1.13,1.44,1.82,2.39)
            p.expression.paw = -reach
            p.expression.reach = 0.50*reach
            let contact = window(t,1.29,1.48,1.83,2.13)
            p.expression.press = contact
            p.expression.nod = 0.17*contact
            p.expression.ear.y = 0.28*window(t,0,0.12,0.35,0.56)
            // The beetle is free of the pad before the two repair taps.
            if t > 2.39 && t < 4.03 {
                var repair = codeTaps.frame(at:t-2.39)
                repair.reveal *= 1-smooth(3.55,4.03,t)
                p.activity.workPanel = repair
            }
            let paw = p.expression.raisedPaw(side:-1)
            let depth = paw.z*cos(p.yaw)-paw.x*sin(p.yaw)
            let underPad = V2(paw.x*cos(p.yaw)+paw.z*sin(p.yaw),-0.49-depth*floorProjection)
            let scurry = V2(-1.34+0.13*struggle,-0.84+0.08*cos(13*t))
            let position = scurry+(underPad-scurry)*contact
            actor = show > 0 ? WorldActor(kind:.bug,
                position:center+position*unit,
                reveal:show,phase:9*t,scale:unit*0.92) : nil
        }
        if let step = runner.current {
            animateScript(step,at:t,weight:weight,seat:seat,yaw:restingYaw,dt:dt,pose:&p,cue:&cue)
        }
        age += dt
        if scripted {
            runner.advance(dt)
        } else if age >= 4.5 { action = nil }
    }
}
