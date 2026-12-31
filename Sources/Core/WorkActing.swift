import Foundation
import simd

// Reactions belong to a live status, never a skit, a reminder or a saved
// preference. A job change may keep the desk clock but not another job's bug.
struct WorkActing {
    private var task: AgentTask?
    private var escaping: WorldActor?
    private var lastPanel: WorkPanel?
    var parallel = false
    private var bustle: Float = 0

    mutating func follow(_ next: AgentTask) {
        if task != next { escaping = nil }
        task = next
    }

    mutating func begin(_ next: AgentPresence, from previous: Delivery, panel: WorkPanel) {
        follow(next.task)
        guard previous.office.task == task, !previous.scripted, previous.action == nil else { return }
        if previous.state == .error && next.state == .working && previous.actor?.kind == .bug {
            escaping = previous.actor
        }
        if previous.state == .working && next.state == .done && panel.reveal > 0.55 {
            lastPanel = panel
        }
    }

    // Integrate the slowdown instead of scaling absolute age. Neither the
    // ripple nor the alternating paw can jump backwards on recovering.
    static func typingTime(_ t: Float) -> Float {
        guard t > 180 else { return t }
        let late = t-180, cycle = floor(late/113)
        return t-0.78*(cycle*3.4 + min(3.4,late-cycle*113))
    }

    mutating func work(_ t: Float, dt: Float, center: V2, unit: Float, helpers: Bool,
                       pose p: inout Pose) -> WorldActor? {
        p.expression.visor = window(t,0.085,0.41,0.52,0.805)
        p.tilt += 0.23*p.expression.visor
        var sleepy: Float = 0
        if t >= 180 {
            let late = (t-180).truncatingRemainder(dividingBy:113)
            sleepy = window(late,0,0.41,3.36,3.95)
            p.expression.nod = 0.21*window(late,0.13,1.22,1.31,1.56)
            p.slowBlink = max(p.slowBlink,window(late,0,1.04,1.32,1.48))
            p.expression.ear.x = 0.35*window(late,1.35,1.48,1.67,2.24)
            p.activity.performance.yawnGap = 0.55*window(late,1.78,2.46,2.94,3.38)
        }
        bustle = lerp(bustle,parallel ? 1 : 0,damp(6,dt))
        let tick = t.truncatingRemainder(dividingBy:9.6)
        let strength = bustle*(1-sleepy)
        let glance = (window(tick,1.07,1.41,1.85,2.29)-window(tick,2.32,2.72,3.03,3.48))*strength
        p.expression.eye.x = 0.64*glance
        p.expression.head = 0.25*glance
        p.expression.tip = 0.43*strength*window(tick,0.82,1.25,3.3,4.02)*sin(9.4*tick)
        guard helpers, var bug = escaping, t < 0.93, simd_distance(bug.position,center) < 2.6*unit else {
            escaping = nil
            return nil
        }
        // Start at the exact projected point under the paw. Never conjure
        // a new beetle for a late recovery, a different job or a hidden desk.
        let run = smooth(0,0.94,t), side: Float = bug.position.x < center.x ? -1 : 1
        bug.position += V2(1.98*side*run,0.21*sin(run * .pi)+0.10*sin(run*23))*unit
        bug.reveal *= 1-smooth(0.45,0.93,t)
        bug.phase += 16*t
        p.expression.head += side*0.22*window(t,0.06,0.31,0.52,0.90)
        return bug
    }

    static func listen(_ t: Float, pose p: inout Pose) {
        // Let the second tug finish before turning to the reader.
        let look = window(t,1.85,2.49,3.61,4.26)
        p.look *= 1-look
        p.yaw *= 1-look
        p.expression.ear.x += 0.26*window(t,1.77,1.98,2.12,2.42)
        p.expression.nod = -0.125*look
        p.expression.eye.y = 0.48*window(t,1.76,2.19,3.3,3.88)
        p.tilt += 0.33*window(t,2.36,2.75,3.14,3.71)
    }

    // Reserve the original hop count and the second-hop high five. Only a
    // real handoff from a visible console gets bookends around the hops.
    var doffTime: Float { lastPanel == nil ? 0 : 0.55 }
    var stretchTime: Float { lastPanel == nil ? 0 : 1.43 }

    func finish(_ age: Float, end: Float, pose p: inout Pose) -> Bool {
        guard var panel = lastPanel else { return false }
        if age < doffTime {
            panel.reveal *= 1-smooth(0.18,doffTime,age)
            p.activity.workPanel = panel
            p.expression.visor = window(age,0,0.20,0.28,doffTime)
            p.tilt = -0.25*p.expression.visor
            p.sit = 1
            return true
        }
        let t = age-doffTime-end
        guard t >= 0 else { return false }
        let shake = window(t,0,0.12,0.29,0.48)
        p.hop = 0
        p.expression.head = 0.26*shake*sin(24*t)
        p.expression.ear = V2(0.25,-0.17)*shake
        p.stretch = window(t,0.31,0.80,0.98,stretchTime)
        p.sit = 1-p.stretch
        p.slowBlink = max(p.slowBlink,0.85*p.stretch)
        p.happy = 0.62*p.stretch
        return true
    }
}
