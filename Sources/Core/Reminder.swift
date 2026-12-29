import Foundation

enum ReminderAction: String, Codable, CaseIterable {
    case water, pill, report, weekly, stretch, celebrate, alert, typing, custom
    var name: String {
        switch self {
        case .water: return "喝水"
        case .pill: return "吃药"
        case .report: return "写日报"
        case .weekly: return "写周报"
        case .stretch: return "久坐护眼"
        case .celebrate: return "庆祝"
        case .alert: return "提醒"
        case .typing: return "敲键盘"
        case .custom: return "自定义"
        }
    }
}

enum AgentState: String, Codable, CaseIterable {
    case idle, thinking, working, waitingApproval, error, done
}

struct AgentPresence: Equatable {
    var state: AgentState = .idle
    var source = ""
    var ttl: Float = 60

    mutating func advance(_ seconds: Float) {
        guard state != .idle else { return }
        ttl -= seconds
        if ttl <= 0 { self = AgentPresence() }
    }
}

enum BubblePlacement: String, Codable, CaseIterable { case followCat, alwaysTopRight }

enum ReminderSchedule: Codable, Equatable {
    case interval(minutes: Int)
    case daily(hour: Int, minute: Int)
    case weekly(weekdays: [Int], hour: Int, minute: Int)
}

struct ReminderRule: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var title: String
    var body: String
    var schedule: ReminderSchedule
    var action: ReminderAction
    var sticky = false
    var retryMinutes = 5
    var enabled = false
    var script: ActionScript?
    var activeHours: Range<Int>?
    // 每日额外时刻以当天零点后的分钟数保存。
    var additionalTimes: [Int] = []

    static let presets: [ReminderRule] = [
        .init(id:"water",title:"喝水提醒",body:"放下手里的事，喝几口水吧。",
              schedule:.interval(minutes:50),action:.water),
        .init(id:"pill",title:"吃药提醒",body:"到了你设定的服药时间。",schedule:.daily(hour:9,minute:0),
              action:.pill,sticky:true),
        .init(id:"report",title:"写日报",body:"记下今天的进展和明天的打算。",schedule:.weekly(weekdays:[2,3,4,5,6],hour:18,minute:0),
              action:.report),
        .init(id:"weekly",title:"写周报",body:"一起回顾这周做成的事吧。",schedule:.weekly(weekdays:[6],hour:16,minute:30),
              action:.weekly),
        .init(id:"stretch",title:"久坐护眼",body:"站起来伸个懒腰，看看远处。",schedule:.interval(minutes:60),action:.stretch)
    ]

    func message(at now: Date) -> CompanionMessage {
        let minutes: Int
        switch schedule {
        case let .interval(interval): minutes = interval
        case .daily,.weekly: minutes = sticky ? retryMinutes : 10
        }
        return CompanionMessage(id:"local-" + id,source:"蜜柑",title:title,body:body,action:action,sticky:sticky,
                                retryMinutes:retryMinutes,snoozeMinutes:min(10,max(1,minutes)),createdAt:now,script:script)
    }

    func next(after now: Date, calendar: Calendar) -> Date? {
        #if os(WASI)
        return calendar.next(self,after:now)
        #else
        switch schedule {
        case let .interval(minutes):
            guard minutes > 0 else { return nil }
            let due = now.addingTimeInterval(Double(minutes)*60)
            guard let hours = activeHours, !hours.contains(calendar.component(.hour,from:due)) else { return due }
            return calendar.nextDate(after:due,matching:DateComponents(hour:hours.lowerBound,minute:0),matchingPolicy:.nextTime)
        case let .daily(hour,minute):
            return ([hour*60+minute] + additionalTimes).compactMap { t in
                calendar.nextDate(after:now,matching:DateComponents(hour:t/60,minute:t%60),matchingPolicy:.nextTime)
            }.min()
        case let .weekly(weekdays,hour,minute):
            return weekdays.compactMap { weekday in
                calendar.nextDate(after:now,matching:DateComponents(hour:hour,minute:minute,weekday:weekday),matchingPolicy:.nextTime)
            }.min()
        }
        #endif
    }
}

struct CompanionMessage: Codable, Equatable, Identifiable {
    enum CardKind: Int { case reminder, approval, notice, announcement }

    var id = UUID().uuidString
    var source: String
    var title: String
    var body: String
    var action: ReminderAction = .alert
    var sticky = false
    var approval: Bool?
    var retryMinutes = 5
    var snoozeMinutes: Int?
    var effectiveSnoozeMinutes: Int { max(1,snoozeMinutes ?? 10) }
    var urgent = false
    var placement: BubblePlacement?
    var callbackURL: URL?
    var createdAt: Date
    var expiresAt: Date?
    var script: ActionScript?
    var priority: Int { urgent ? 2 : (sticky ? 1 : 0) }
    var cardKind: CardKind {
        if id.hasPrefix("local-") { return .reminder }
        if approval ?? (sticky && id.hasPrefix("status-")) { return .approval }
        return sticky ? .notice : .announcement
    }

    static func allowedCallback(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              ["https","http","orca","vscode","cursor","raycast"].contains(scheme) else { return false }
        return !["https","http"].contains(scheme) || url.host?.isEmpty == false
    }
}

struct ReminderScheduler {
    private let calendar: Calendar
    private var rules: [ReminderRule] = []
    private var due: [String:Date] = [:]

    init(rules: [ReminderRule], now: Date, calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
        replace(rules,now:now)
    }

    func removedIDs(after updated: [ReminderRule]) -> [String] {
        rules.filter { !updated.contains($0) }.map(\.id)
    }

    mutating func replace(_ updated: [ReminderRule], now: Date) {
        let enabled = updated.filter(\.enabled)
        due = due.filter { id,_ in enabled.contains { $0.id == id } }
        for rule in enabled where !rules.contains(rule) {
            due[rule.id] = rule.next(after:now,calendar:calendar)
        }
        rules = enabled
    }

    mutating func tick(now: Date) -> [CompanionMessage] {
        var messages: [CompanionMessage] = []
        for rule in rules where (due[rule.id] ?? .distantFuture) <= now {
            // 恢复后每条规则最多补发一次，直接从当前时间计算下一次。
            due[rule.id] = rule.next(after:now,calendar:calendar)
            if case .interval = rule.schedule, let hours = rule.activeHours,
               !hours.contains(calendar.component(.hour,from:now)) { continue }
            messages.append(rule.message(at:now))
        }
        return messages
    }
}

struct MessageQueue {
    private(set) var active: CompanionMessage?
    private(set) var pending: [CompanionMessage] = []
    private var deferred: [(date: Date, message: CompanionMessage)] = []
    private var shownAt = Date.distantPast
    // 只有切换卡片和强提醒重试才重播动作。
    private(set) var revision = 0

    mutating func enqueue(_ message: CompanionMessage, now: Date) {
        guard !deferred.contains(where:{ $0.message.id == message.id }),
              (message.expiresAt ?? .distantFuture) > now else { return }
        pending.removeAll { $0.id == message.id }
        if let current = active, current.id != message.id {
            if current.priority >= message.priority {
                let i = pending.firstIndex { $0.priority < message.priority } ?? pending.count
                pending.insert(message,at:i)
                return
            }
            pending.insert(current,at:0)
        }
        show(message,now:now)
    }

    private mutating func show(_ message: CompanionMessage?, now: Date) {
        active = message
        shownAt = now
        revision += 1
    }

    // Arrival time is independent of the sender's explicit expiry.
    mutating func markVisible(now: Date) {
        if active != nil { shownAt = now }
    }

    mutating func acknowledge(_ id: String, now: Date) { dismiss(id,now:now) }

    mutating func dismiss(_ id: String, now: Date) {
        deferred.removeAll { $0.message.id == id }
        pending.removeAll { $0.id == id || ($0.expiresAt ?? .distantFuture) <= now }
        if active?.id == id { show(pending.isEmpty ? nil : pending.removeFirst(),now:now) }
    }

    mutating func snooze(_ id: String, minutes: Int? = nil, now: Date) {
        guard let message = active?.id == id ? active : pending.first(where:{ $0.id == id }) else { return }
        dismiss(id,now:now)
        deferred.append((now.addingTimeInterval(Double(minutes ?? message.effectiveSnoozeMinutes)*60),message))
    }

    mutating func tick(now: Date) {
        pending.removeAll { ($0.expiresAt ?? .distantFuture) <= now }
        if let message = active {
            let age = now.timeIntervalSince(shownAt)
            if (message.expiresAt ?? .distantFuture) <= now || (!message.sticky && age >= 15) {
                dismiss(message.id,now:now)
            } else if message.sticky && age >= Double(message.retryMinutes)*60 {
                show(message,now:now)
            }
        }
        let due = deferred.filter { $0.date <= now }
        deferred.removeAll { $0.date <= now }
        for item in due { enqueue(item.message,now:now) }
    }
}
