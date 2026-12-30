import Foundation

struct FocusTimer: Equatable {
    enum Phase { case idle, focusing, breaking, paused }
    enum Preset: String, CaseIterable {
        case tomato = "番茄钟", deep = "深度专注", sprint = "冲刺", custom = "自定义"
        var minutes: (Int,Int) {
            switch self {
            case .tomato: return (25,5)
            case .deep: return (45,10)
            case .sprint: return (15,3)
            case .custom: return (25,5)
            }
        }
    }

    private(set) var phase = Phase.idle
    private(set) var remaining = 0
    private var deadline = Date.distantFuture
    private var restMinutes = 0
    private var pausedPhase = Phase.idle

    mutating func start(focus: Int, rest: Int, now: Date) {
        guard phase == .idle, focus > 0, rest > 0 else { return }
        restMinutes = rest
        phase = .focusing
        remaining = focus*60
        deadline = now.addingTimeInterval(Double(remaining))
    }

    mutating func pause(now: Date) {
        guard phase == .focusing || phase == .breaking, deadline > now else { return }
        remaining = Int(deadline.timeIntervalSince(now).rounded(.up))
        pausedPhase = phase
        phase = .paused
    }

    mutating func resume(now: Date) {
        guard phase == .paused else { return }
        phase = pausedPhase
        deadline = now.addingTimeInterval(Double(remaining))
    }

    mutating func reset() { self = FocusTimer() }

    mutating func tick(now: Date) -> ReminderAction? {
        guard phase == .focusing || phase == .breaking else { return nil }
        remaining = max(0,Int(deadline.timeIntervalSince(now).rounded(.up)))
        guard remaining == 0 else { return nil }
        if phase == .focusing {
            // 唤醒时从现在计满休息时长，避免两段结束提醒同时出现。
            phase = .breaking
            remaining = restMinutes*60
            deadline = now.addingTimeInterval(Double(remaining))
            return .stretch
        }
        reset()
        return .water
    }
}
