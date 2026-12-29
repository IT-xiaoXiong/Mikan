import AppKit
import Combine

// 日历与消息使用墙上时间。暂停、切屏或休眠不会推进演出，也不会丢掉待确认的卡片。
final class ReminderCenter: ObservableObject {
    private static let rulesKey = "mikan.reminders.v1"
    private static let placementKey = "mikan.bubblePlacement.v1"
    private static let enabledKey = "mikan.bridgeEnabled.v1"
    private let defaults: UserDefaults?
    private var director: MessageDirector
    var queue: MessageQueue { director.queue }
    let panel = BubblePanel()

    @Published var rules: [ReminderRule] {
        didSet {
            let previous = queue.active?.id
            director.replace(rules,now:Date())
            if previous != queue.active?.id { panel.hide() }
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
        director = MessageDirector(rules:initial,now:Date())
        placement = BubblePlacement(rawValue:defaults?.string(forKey:Self.placementKey) ?? "") ?? .followCat
        enabled = defaults?.bool(forKey:Self.enabledKey) ?? false
        panel.respond = { [weak self] target,snooze in
            guard let self else { return }
            self.director.respond(target,snooze:snooze,now:Date())
            self.panel.hide()
        }
    }

    func notify(_ message: CompanionMessage) { director.notify(message,now:Date()) }
    func run(_ value: ActionScript) { director.run(value) }
    func dismiss(_ id: String) {
        if queue.active?.id == id { panel.hide() }
        director.dismiss(id,now:Date())
    }
    func update(_ value: AgentPresence, message: CompanionMessage?) {
        director.update(value,message:message,now:Date())
    }
    func resume() { director.resume() }

    func advance(_ motion: inout Motion, now: Date) {
        director.advance(&motion,now:now,placement:placement)
    }

    func layout(_ motion: Motion, screen: NSScreen) {
        guard let card = director.card(motion,now:Date()) else { panel.hide(); return }
        let pinned = (card.placement ?? placement) == .alwaysTopRight
        panel.display(card,count:queue.pending.count,at:motion.bubbleAnchor,below:motion.center.y-0.58*motion.effectiveSize,
                      pinned:pinned,onTop:motion.onTop,screen:screen)
    }
}
