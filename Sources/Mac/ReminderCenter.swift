import AppKit
import Combine

// 日历与消息使用墙上时间。暂停、切屏或休眠不会推进演出，也不会丢掉待确认的卡片。
final class ReminderCenter: ObservableObject {
    private static let rulesKey = "mikan.reminders.v1"
    private static let placementKey = "mikan.bubblePlacement.v1"
    private static let enabledKey = "mikan.bridgeEnabled.v1"
    private let defaults: UserDefaults?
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
    let panel = BubblePanel()

    @Published var rules: [ReminderRule] {
        didSet {
            let now = Date()
            for rule in oldValue where rule.enabled && !rules.contains(rule) { dismiss("local-"+rule.id) }
            scheduler.replace(rules,now:now)
            defaults?.set(try? JSONEncoder().encode(rules),forKey:Self.rulesKey)
        }
    }
    @Published var placement: BubblePlacement {
        didSet { defaults?.set(placement.rawValue,forKey:Self.placementKey) }
    }
    @Published var enabled: Bool {
        didSet {
            defaults?.set(enabled,forKey:Self.enabledKey)
            changeBridge?(enabled)
        }
    }
    @Published var port: UInt16?
    @Published var feedback = ""
    var changeBridge: ((Bool) -> Void)?
    var resetToken: (() -> Void)?
    var readToken: (() -> String?)?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        let saved = defaults?.data(forKey:Self.rulesKey).flatMap { try? JSONDecoder().decode([ReminderRule].self,from:$0) }
        let initial = saved ?? ReminderRule.presets
        rules = initial
        scheduler = ReminderScheduler(rules:initial,now:Date())
        placement = BubblePlacement(rawValue:defaults?.string(forKey:Self.placementKey) ?? "") ?? .followCat
        enabled = defaults?.bool(forKey:Self.enabledKey) ?? false
        panel.respond = { [weak self] target,snooze in
            guard let self else { return }
            let now = Date()
            if self.speech?.id == target.id {
                if snooze { self.queue.enqueue(target,now:now) }
                self.speech = nil
                self.revision = -1
            }
            if snooze { self.queue.snooze(target.id,minutes:target.effectiveSnoozeMinutes,now:now) }
            else { self.queue.acknowledge(target.id,now:now) }
            self.panel.hide()
        }
    }

    func notify(_ message: CompanionMessage) { queue.enqueue(message,now:Date()) }
    func run(_ value: ActionScript) { script = value }
    func dismiss(_ id: String) {
        if queue.active?.id == id { panel.hide() }
        queue.dismiss(id,now:Date())
    }

    func update(_ value: AgentPresence, message: CompanionMessage?) {
        dismiss("status-" + value.source)
        // 审批演出由卡片首次展示和重试触发，避免等待期间持续炸毛。
        presence = value.state == .waitingApproval ? AgentPresence() : value
        presenceEnd = Date().addingTimeInterval(Double(value.ttl))
        presenceChanged = true
        if let message { notify(message) }
    }

    func resume() {
        revision = -1
        presenceChanged = true
        nextTick = .distantPast
    }

    func advance(_ motion: inout Motion, now: Date) {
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

    func layout(_ motion: Motion, screen: NSScreen) {
        if motion.landingForMessage { panel.hide(); return }
        if displayed != queue.revision {
            displayed = queue.revision
            queue.markVisible(now:Date())
        }
        if let text = motion.delivery.speech {
            if speech?.body != text {
                speech = CompanionMessage(source:"蜜柑",title:"小猫传话",body:text,createdAt:Date())
            }
        } else { speech = nil }
        guard var card = queue.active ?? speech else { panel.hide(); return }
        if let speech { card.body = speech.body }
        let pinned = (card.placement ?? placement) == .alwaysTopRight
        panel.display(card,count:queue.pending.count,at:motion.bubbleAnchor,below:motion.center.y-0.58*motion.effectiveSize,
                      pinned:pinned,onTop:motion.onTop,screen:screen)
    }
}
