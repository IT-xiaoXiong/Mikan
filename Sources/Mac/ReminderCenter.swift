import AppKit
import Combine

// 日历与消息使用墙上时间。暂停、切屏或休眠不会推进演出，也不会丢掉待确认的卡片。
final class ReminderCenter: ObservableObject {
    private static let rulesKey = "mikan.reminders.v1"
    private static let placementKey = "mikan.bubblePlacement.v1"
    private static let enabledKey = "mikan.bridgeEnabled.v1"
    private static let historyKey = "mikan.messageHistory.v1"
    private static let queueKey = "mikan.deferredReminders.v1"
    private static let themeKey = "mikan.bubbleTheme.v1"
    private static let soundKey = "mikan.reminderSound.v1"
    private let defaults: UserDefaults?
    private var director: MessageDirector
    var queue: MessageQueue { director.queue }
    let panel = BubblePanel()
    let actions: CustomActionStore
    private var lastSnapshot = QueueSnapshot()
    private var clock: Timer?
    private var suspended = false
    private var heardRevision = 0
    private let sound = Foley()
    @Published private(set) var history: [MessageHistoryEntry] = []
    @Published private(set) var activeSources: [(source:String,state:AgentState)] = []
    @Published var showingHistory = false
    var focusChanged: (() -> Void)?
    @Published private(set) var focus = FocusTimer() { didSet { focusChanged?() } }
    @Published var preset = FocusTimer.Preset.tomato
    @Published var customFocus = 25
    @Published var customRest = 5
    @Published var theme: BubbleTheme {
        didSet { defaults?.set(theme.rawValue,forKey:Self.themeKey) }
    }
    @Published var reminderSound: Bool {
        didSet {
            defaults?.set(reminderSound,forKey:Self.soundKey)
            if !reminderSound { sound.stop() }
        }
    }

    @Published var rules: [ReminderRule] {
        didSet {
            let previous = queue.active?.id
            director.replace(rules,now:Date())
            synchronize()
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
    @Published var ready = false
    @Published var feedback = ""
    var changeBridge: ((Bool) -> Void)?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        actions = CustomActionStore(defaults:defaults)
        let saved = defaults?.data(forKey:Self.rulesKey).flatMap { try? JSONDecoder().decode([ReminderRule].self,from:$0) }
        let initial = saved ?? ReminderRule.presets
        rules = initial
        let records = defaults?.data(forKey:Self.historyKey).flatMap {
            try? JSONDecoder().decode([MessageHistoryEntry].self,from:$0)
        } ?? []
        let snapshot = defaults?.data(forKey:Self.queueKey).flatMap {
            try? JSONDecoder().decode(QueueSnapshot.self,from:$0)
        } ?? QueueSnapshot()
        lastSnapshot = snapshot
        director = MessageDirector(rules:initial,now:Date(),history:records,snapshot:snapshot)
        theme = BubbleTheme(rawValue:defaults?.string(forKey:Self.themeKey) ?? "") ?? .system
        reminderSound = defaults?.bool(forKey:Self.soundKey) ?? false
        placement = BubblePlacement(rawValue:defaults?.string(forKey:Self.placementKey) ?? "") ?? .followCat
        enabled = defaults?.bool(forKey:Self.enabledKey) ?? false
        panel.respond = { [weak self] target,snooze in
            guard let self else { return }
            self.director.respond(target,snooze:snooze,now:Date())
            self.synchronize()
            self.panel.hide()
        }
        synchronize()
        // 会议隐身和手动暂停会停止显示时钟，日程与倒计时仍需按墙钟推进。
        let timer = Timer(timeInterval:0.5,repeats:true) { [weak self] _ in self?.tick(now:Date()) }
        timer.tolerance = 0.08
        RunLoop.main.add(timer,forMode:.common)
        clock = timer
    }

    deinit { clock?.invalidate() }

    private func synchronize() {
        if history != director.history {
            history = director.history
            defaults?.set(try? JSONEncoder().encode(history),forKey:Self.historyKey)
        }
        let snapshot = queue.snapshot
        if snapshot != lastSnapshot {
            lastSnapshot = snapshot
            defaults?.set(try? JSONEncoder().encode(snapshot),forKey:Self.queueKey)
        }
        let sources = director.pool.activeSources
        if !sources.elementsEqual(activeSources,by:==) { activeSources = sources }
    }

    func removeHistory(_ id: String? = nil) {
        director.removeHistory(id)
        synchronize()
    }

    var focusLabel: String {
        let title: String
        switch focus.phase {
        case .idle: return tr("开始专注")
        case .paused: title = tr("已暂停")
        case .focusing: title = tr("专注")
        case .breaking: title = tr("休息")
        }
        return title + String(format:" %02d:%02d",focus.remaining/60,focus.remaining%60)
    }

    func toggleFocus(now: Date = Date()) {
        switch focus.phase {
        case .idle:
            let (work,rest) = preset == .custom ? (customFocus,customRest) : preset.minutes
            focus.start(focus:work,rest:rest,now:now)
        case .paused: focus.resume(now:now)
        default: focus.pause(now:now)
        }
    }

    func resetFocus() { focus.reset() }

    func tick(now: Date) {
        if suspended && director.tick(now:now,suspended:true) { synchronize() }
        var next = focus
        let action = next.tick(now:now)
        if next != focus { focus = next }
        if let action {
            let rest = action == .stretch
            notify(CompanionMessage(source:tr("专注计时"),title:tr(rest ? "专注结束" : "休息结束"),
                                    body:tr(rest ? "伸个懒腰，休息一下吧。" : "喝口水，准备继续专注。"),
                                    action:action,urgent:true,createdAt:now))
        }
    }

    func notify(_ message: CompanionMessage) {
        director.notify(message,now:Date())
        synchronize()
    }
    func run(_ value: ActionScript) { director.run(value) }
    func dismiss(_ id: String) {
        if queue.active?.id == id { panel.hide() }
        director.dismiss(id,now:Date())
        synchronize()
    }
    func update(_ value: AgentPresence, message: CompanionMessage?) {
        director.update(value,message:message,now:Date())
        synchronize()
    }
    func suspend() {
        suspended = true
        panel.hide()
        sound.stop()
    }
    func resume() {
        suspended = false
        director.resume()
    }

    func advance(_ motion: inout Motion, now: Date) {
        if director.advance(&motion,now:now,placement:placement) { synchronize() }
    }

    func layout(_ motion: Motion, screen: NSScreen, hasHat: Bool, hovering: Bool) {
        guard !suspended, let card = director.card(motion,now:Date()) else { panel.hide(); return }
        if history.first?.id != director.history.first?.id { synchronize() }
        let pinned = (card.placement ?? placement) == .alwaysTopRight
        panel.display(card,count:queue.pending.count,center:motion.center,size:motion.effectiveSize,hasHat:hasHat,
                      hasBottomPanel:motion.pose.activity.hasBottomPanel,pinned:pinned,onTop:motion.onTop,screen:screen,theme:theme,hovering:hovering)
        if heardRevision != queue.revision {
            heardRevision = queue.revision
            if reminderSound && queue.active != nil { sound.play(.chime,0.48) }
        }
    }
}
