import Foundation

// 同一时刻只推进一次队列，宿主可把这一帧交给指定的一个或多个独立实例。
struct DirectorPulse {
    let refreshed: Bool
    let presence: AgentPresence
    let presenceChanged: Bool
    let followingMessage: Bool
    let cardChanged: Bool
    let message: CompanionMessage?
    let script: ActionScript?
}

// Shared host-independent calendar, priorities and handoff to the rig.
// A visible card and an Agent presence have independent lifetimes.
struct MessageDirector {
    private var scheduler: ReminderScheduler
    private(set) var queue = MessageQueue()
    private var nextTick = Date.distantPast
    private var revision = 0
    private var displayed = 0
    private(set) var pool = AgentPresencePool()
    private(set) var history: [MessageHistoryEntry] = []
    private var presenceChanged = false
    private var script: ActionScript?
    private var speech: CompanionMessage?

    init(rules: [ReminderRule], now: Date, history: [MessageHistoryEntry] = [], snapshot: QueueSnapshot = QueueSnapshot()) {
        scheduler = ReminderScheduler(rules:rules,now:now)
        self.history = Array(history.prefix(20))
        queue.restore(snapshot,now:now)
    }

    mutating func removeHistory(_ id: String? = nil) {
        history.removeAll { id == nil || $0.id == id }
    }

    private mutating func record(_ message: CompanionMessage) {
        history.insert(MessageHistoryEntry(message:message),at:0)
        if history.count > 20 { history.removeLast() }
    }

    private mutating func mark(_ id: String, as status: MessageHistoryEntry.Status) {
        if let i = history.firstIndex(where:{ $0.message.id == id }),
           history[i].status != .acknowledged { history[i].status = status }
    }

    mutating func replace(_ rules: [ReminderRule], now: Date) {
        for id in scheduler.removedIDs(after:rules) { dismiss("local-" + id,now:now) }
        scheduler.replace(rules,now:now)
    }

    mutating func respond(_ target: CompanionMessage, snooze: Bool, now: Date) {
        guard (queue.active ?? speech)?.id == target.id else { return }
        mark(target.id,as:snooze ? .snoozed : .acknowledged)
        if speech?.id == target.id {
            if snooze { queue.enqueue(target,now:now) }
            speech = nil
            revision = -1
        }
        if snooze { queue.snooze(target.id,minutes:target.effectiveSnoozeMinutes,now:now) }
        else { queue.acknowledge(target.id,now:now) }
    }

    mutating func notify(_ message: CompanionMessage, now: Date) {
        if queue.enqueue(message,now:now) { record(message) }
    }
    mutating func run(_ value: ActionScript) { script = value }
    mutating func dismiss(_ id: String, now: Date) {
        if queue.active?.id == id || queue.pending.contains(where:{ $0.id == id }) ||
            queue.snapshot.deferred.contains(where:{ $0.message.id == id }) { mark(id,as:.dismissed) }
        queue.dismiss(id,now:now)
    }

    mutating func update(_ value: AgentPresence, message: CompanionMessage?, now: Date) {
        if !value.heartbeat { dismiss(value.task.cardID,now:now) }
        let previous = pool.resolved
        pool.update(value,now:now)
        let current = pool.resolved
        presenceChanged = presenceChanged || previous != current || value.task == current.task
        if let message { notify(message,now:now) }
    }

    mutating func resume() {
        revision = -1
        presenceChanged = true
        nextTick = .distantPast
    }

    @discardableResult mutating func tick(now: Date, suspended: Bool = false) -> Bool {
        guard now >= nextTick else { return false }
        nextTick = now.addingTimeInterval(0.5)
        queue.tick(now:now,suspended:suspended)
        for message in scheduler.tick(now:now) { notify(message,now:now) }
        let previous = pool.resolved
        pool.prune(now:now)
        if previous != pool.resolved { presenceChanged = true }
        return true
    }

    mutating func step(now: Date, placement: BubblePlacement) -> DirectorPulse {
        let refreshed = tick(now:now)
        if presenceChanged { pool.prune(now:now) }
        let message = queue.active
        let approval = message?.cardKind == .approval ? message?.id : nil
        let presence = presenceChanged ? pool.takeCurrent(now:now,approval:approval) :
            pool.current(now:now,approval:approval)
        let pulse = DirectorPulse(refreshed:refreshed,
                                  presence:presence,
                                  presenceChanged:presenceChanged,
                                  followingMessage:message.map { ($0.placement ?? placement) == .followCat } ?? false,
                                  cardChanged:revision != queue.revision,message:message,
                                  script:message == nil ? script : nil)
        presenceChanged = false
        revision = queue.revision
        // 独立剧本等卡片处理完再播，避免 say 覆盖待确认消息。
        if message == nil { script = nil }
        return pulse
    }

    func apply(_ pulse: DirectorPulse, to motion: inout Motion) {
        motion.followingMessage = pulse.followingMessage
        if pulse.presenceChanged || motion.agentPresence.state != pulse.presence.state ||
           motion.agentPresence.task != pulse.presence.task {
            motion.setPresence(pulse.presence)
        }
        if pulse.cardChanged {
            // 同来源审批续期时保留当前演出进度。
            if let message = pulse.message, message.cardKind == .approval, message.action == .alert,
               message.script == nil, motion.agentPresence.state == .waitingApproval,
               message.id == motion.agentPresence.task.cardID {
                motion.announceApproval()
            } else if let message = pulse.message, message.cardKind == .approval || !AgentTask.owns(message.id) {
                motion.announce(message.action,script:message.script)
            } else if motion.delivery.action != nil || motion.delivery.scripted {
                motion.announce()
            }
        }
        if let script = pulse.script { motion.announce(script:script) }
    }

    @discardableResult mutating func advance(_ motion: inout Motion, now: Date, placement: BubblePlacement) -> Bool {
        let pulse = step(now:now,placement:placement)
        apply(pulse,to:&motion)
        return pulse.refreshed
    }

    mutating func card(_ motion: Motion, now: Date) -> CompanionMessage? {
        if motion.landingForMessage { return nil }
        if displayed != queue.revision {
            displayed = queue.revision
            queue.markVisible(now:now)
        }
        if let text = motion.delivery.speech {
            if speech?.body != text {
                let card = CompanionMessage(source:"蜜柑",title:"小猫传话",body:text,createdAt:now)
                speech = card
                if queue.active == nil { record(card) }
            }
        } else { speech = nil }
        guard var card = queue.active ?? speech else { return nil }
        if let speech { card.body = speech.body }
        return card
    }
}
