import Foundation

// Shared host-independent calendar, priorities and handoff to the rig.
// A visible card and an Agent presence have independent lifetimes.
struct MessageDirector {
    private var scheduler: ReminderScheduler
    private(set) var queue = MessageQueue()
    private var nextTick = Date.distantPast
    private var revision = 0
    private var displayed = 0
    private var presence = AgentPresence()
    private var presenceEnd = Date.distantPast
    private var presenceChanged = false
    private var script: ActionScript?
    private var speech: CompanionMessage?

    init(rules: [ReminderRule], now: Date) {
        scheduler = ReminderScheduler(rules:rules,now:now)
    }

    mutating func replace(_ rules: [ReminderRule], now: Date) {
        for id in scheduler.removedIDs(after:rules) { dismiss("local-" + id,now:now) }
        scheduler.replace(rules,now:now)
    }

    mutating func respond(_ target: CompanionMessage, snooze: Bool, now: Date) {
        guard (queue.active ?? speech)?.id == target.id else { return }
        if speech?.id == target.id {
            if snooze { queue.enqueue(target,now:now) }
            speech = nil
            revision = -1
        }
        if snooze { queue.snooze(target.id,minutes:target.effectiveSnoozeMinutes,now:now) }
        else { queue.acknowledge(target.id,now:now) }
    }

    mutating func notify(_ message: CompanionMessage, now: Date) { queue.enqueue(message,now:now) }
    mutating func run(_ value: ActionScript) { script = value }
    mutating func dismiss(_ id: String, now: Date) {
        queue.dismiss(id,now:now)
    }

    mutating func update(_ value: AgentPresence, message: CompanionMessage?, now: Date) {
        dismiss("status-" + value.source,now:now)
        // 审批演出由卡片首次展示和重试触发，避免等待期间持续炸毛。
        presence = value.state == .waitingApproval ? AgentPresence() : value
        presenceEnd = now.addingTimeInterval(Double(value.ttl))
        presenceChanged = true
        if let message { notify(message,now:now) }
    }

    mutating func resume() {
        revision = -1
        presenceChanged = true
        nextTick = .distantPast
    }

    mutating func advance(_ motion: inout Motion, now: Date, placement: BubblePlacement) {
        if now >= nextTick {
            nextTick = now.addingTimeInterval(0.5)
            queue.tick(now:now)
            for message in scheduler.tick(now:now) { queue.enqueue(message,now:now) }
            if presence.state != .idle && now >= presenceEnd {
                presence = AgentPresence()
                presenceChanged = true
            }
        }
        motion.followingMessage = queue.active.map { ($0.placement ?? placement) == .followCat } ?? false
        if presenceChanged {
            var current = presence
            current.ttl = Float(presenceEnd.timeIntervalSince(now))
            motion.setPresence(current)
            presenceChanged = false
        }
        if revision != queue.revision {
            revision = queue.revision
            if let message = queue.active, message.cardKind == .approval || !message.id.hasPrefix("status-") {
                motion.announce(message.action,script:message.script)
            } else if motion.delivery.action != nil || motion.delivery.scripted {
                motion.announce()
            }
        }
        // 独立剧本等当前卡片处理完再播，避免 say 覆盖待确认消息。
        if let script, queue.active == nil {
            motion.announce(script:script)
            self.script = nil
        }
    }

    mutating func card(_ motion: Motion, now: Date) -> CompanionMessage? {
        if motion.landingForMessage { return nil }
        if displayed != queue.revision {
            displayed = queue.revision
            queue.markVisible(now:now)
        }
        if let text = motion.delivery.speech {
            if speech?.body != text {
                speech = CompanionMessage(source:"蜜柑",title:"小猫传话",body:text,createdAt:now)
            }
        } else { speech = nil }
        guard var card = queue.active ?? speech else { return nil }
        if let speech { card.body = speech.body }
        return card
    }
}
