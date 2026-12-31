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

// Preserve the original status-<source> IDs. The optional task path uses
// a disjoint prefix and a slash-free task component, even for legacy source
// names containing punctuation.
struct AgentTask: Hashable {
    let source: String
    let id: String?
    var cardID: String { id.map { "status@" + $0 + "/" + source } ?? "status-" + source }
    var label: String { id.map { source + " · " + $0 } ?? source }
    static func owns(_ value: String) -> Bool {
        if value.hasPrefix("status-") { return true }
        // Preserve pre-existing user IDs such as "status@home". Only a
        // full task path can collide with an automatically generated card.
        guard value.hasPrefix("status@") else { return false }
        // A combining mark at the beginning of a source can attach to
        // the slash as one Character. Match the wire separator by byte.
        let parts = value.utf8.dropFirst(7).split(separator:47,maxSplits:1,omittingEmptySubsequences:false)
        return parts.count == 2 && valid(String(decoding:parts[0],as:UTF8.self)) && !parts[1].isEmpty
    }
    static func valid(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 64 && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) ||
            $0 == 45 || $0 == 46 || $0 == 95
        }
    }
}

struct AgentPresence: Equatable {
    var state: AgentState = .idle
    var source = ""
    var ttl: Float = 60
    var taskID: String?
    var heartbeat = false
    var task: AgentTask { AgentTask(source:source,id:taskID) }
    var workingMask = 0
    var parallelWork = false
    var celebrated = false
    private(set) var workmate: Workmate?
    // 同一次上报在逐帧同步和暂停恢复时保持不变，续期则获得新编号。
    fileprivate(set) var updateID: Int?

    // Keep the choice in the source slot, including while a higher-priority
    // client has the stage. A client name is a cosmetic hint, not an identity.
    mutating func selectWorkmate(after previous: AgentPresence?) {
        guard state != .idle, workmate == nil else { return }
        if let previous, previous.task == task, previous.state != .done || state == .done {
            workmate = previous.workmate
        }
        if workmate == nil { workmate = Workmate(source:source) ?? Workmate.allCases.randomElement() }
    }
    var deliveryState: AgentState { state == .done && celebrated ? .idle : state }

    mutating func advance(_ seconds: Float) {
        guard state != .idle else { return }
        ttl -= seconds
        if ttl <= 0 { self = AgentPresence() }
    }
}

struct AgentPresencePool {
    private struct Slot {
        var value: AgentPresence
        var end: Date
        let order: Int
    }
    private var slots: [AgentTask:Slot] = [:]
    private var order = 0
    private static let priority: [AgentState:Int] = [
        .idle:0, .done:1, .thinking:2, .working:3, .error:4, .waitingApproval:5
    ]
    private var ranked: [Slot] {
        slots.values.sorted {
            let a = Self.priority[$0.value.state]!, b = Self.priority[$1.value.state]!
            return a == b ? $0.order > $1.order : a > b
        }
    }
    // Card order is FIFO for approvals, while the other live slots prefer
    // the newest status. During an approval show the partner on that card.
    private func leading(approval: String?) -> Slot? {
        if let id = approval, let match = slots.values.first(where: {
            $0.value.state == .waitingApproval && $0.value.task.cardID == id
        }) { return match }
        return slots.values.max {
            let a = Self.priority[$0.value.state]!, b = Self.priority[$1.value.state]!
            return a == b ? $0.order < $1.order : a < b
        }
    }
    // A client can have two jobs but still has only one avatar.
    private func crew(_ value: inout AgentPresence) {
        var mask = 0, count = 0
        for slot in slots.values where slot.value.state == .working {
            count += 1
            if let friend = slot.value.workmate { mask |= 1 << friend.rawValue }
        }
        value.parallelWork = count > 1
        value.workingMask = mask
    }
    var resolved: AgentPresence {
        var value = leading(approval:nil)?.value ?? AgentPresence()
        crew(&value)
        return value
    }
    var activeSources: [(source:String,state:AgentState)] { ranked.map { ($0.value.task.label,$0.value.state) } }

    mutating func update(_ value: AgentPresence, now: Date) {
        prune(now:now)
        let key = value.task
        if value.heartbeat {
            // A late packet cannot revive an expired job, acknowledge an
            // approval, steal focus, or undo a user's recall.
            guard value.state == .working || value.state == .thinking,
                  slots[key]?.value.state == value.state else { return }
            let end = now.addingTimeInterval(Double(value.ttl))
            if let old = slots[key]?.end, end > old { slots[key]?.end = end }
            return
        }
        order += 1
        var value = value
        value.selectWorkmate(after:slots[key]?.value)
        slots[key] = value.state == .idle ? nil :
            Slot(value:value,end:now.addingTimeInterval(Double(value.ttl)),order:order)
    }

    mutating func prune(now: Date) {
        slots = slots.filter { $0.value.end > now }
    }

    func current(now: Date, approval: String? = nil) -> AgentPresence {
        guard let first = leading(approval:approval) else { return AgentPresence() }
        var value = first.value
        value.updateID = first.order
        crew(&value)
        value.ttl = Float(first.end.timeIntervalSince(now))
        return value
    }

    mutating func takeCurrent(now: Date, approval: String? = nil) -> AgentPresence {
        let value = current(now:now,approval:approval)
        // 只把庆祝交给动画一次。暂停恢复或高优先级来源离开时，仍保留原状态与到期时间。
        if value.state == .done { slots[value.task]?.value.celebrated = true }
        return value
    }
}

enum BubbleTheme: String, Codable, CaseIterable {
    case system, light, dark
    var name: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色暖纸"
        case .dark: return "深色夜猫"
        }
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
        if approval ?? (sticky && AgentTask.owns(id)) { return .approval }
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

struct MessageHistoryEntry: Codable, Equatable, Identifiable {
    enum Status: String, Codable {
        case received = "已接收", snoozed = "已推迟", acknowledged = "已确认", dismissed = "已撤回"
    }
    var id = UUID().uuidString
    var message: CompanionMessage
    var status = Status.received
}

struct QueueSnapshot: Codable, Equatable {
    struct Deferred: Codable, Equatable {
        let date: Date
        let message: CompanionMessage
    }
    var deferred: [Deferred] = []
    var sticky: [CompanionMessage] = []
}

struct MessageQueue {
    private(set) var active: CompanionMessage?
    private(set) var pending: [CompanionMessage] = []
    private var deferred: [QueueSnapshot.Deferred] = []
    var snapshot: QueueSnapshot {
        let cards = [active].compactMap { $0 } + pending
        return QueueSnapshot(deferred:deferred,sticky:cards.filter { $0.sticky && $0.cardKind == .reminder })
    }

    mutating func restore(_ saved: QueueSnapshot, now: Date) {
        deferred = saved.deferred
        for message in saved.sticky { enqueue(message,now:now) }
        tick(now:now)
    }

    private var shownAt = Date.distantPast
    // 只有切换卡片和强提醒重试才重播动作。
    private(set) var revision = 0

    @discardableResult mutating func enqueue(_ message: CompanionMessage, now: Date) -> Bool {
        guard !deferred.contains(where:{ $0.message.id == message.id }),
              (message.expiresAt ?? .distantFuture) > now else { return false }
        pending.removeAll { $0.id == message.id }
        if let current = active, current.id != message.id {
            if current.priority >= message.priority {
                let i = pending.firstIndex { $0.priority < message.priority } ?? pending.count
                pending.insert(message,at:i)
                return true
            }
            pending.insert(current,at:0)
        }
        show(message,now:now)
        return true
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
        deferred.append(.init(date:now.addingTimeInterval(Double(minutes ?? message.effectiveSnoozeMinutes)*60),message:message))
    }

    mutating func tick(now: Date, suspended: Bool = false) {
        if suspended { markVisible(now:now) }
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
        // 普通推迟项仅补最近一天；未确认的本地强提醒保留至用户处理。
        for item in due where item.message.sticky || now.timeIntervalSince(item.date) <= 86400 {
            enqueue(item.message,now:now)
        }
    }
}
