import AppKit
#if MIKAN_UPDATES
import Sparkle
#endif

/// Sparkle owns the two persisted preferences. The menu presents their effective mode.
@MainActor
final class Updates: NSObject, NSMenuDelegate {
    private static let releases = URL(string: "https://github.com/IT-xiaoXiong/Mikan/releases")!
    let item = NSMenuItem(title: "版本与更新", action: nil, keyEquivalent: "")
    var onReminder: ((Bool) -> Void)?
    private let menu = NSMenu(title: "版本与更新")
    #if MIKAN_UPDATES
    private weak var observer: SPUUpdaterDelegate?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: observer, userDriverDelegate: self
    )
    private var updater: SPUUpdater { controller.updater }
    private var modes: [NSMenuItem] = []
    private var check: NSMenuItem!
    #endif

    #if MIKAN_UPDATES
    init(observer: SPUUpdaterDelegate? = nil) {
        self.observer = observer
        super.init()
        populate()
    }
    #else
    override init() {
        super.init()
        populate()
    }
    #endif

    private func populate() {
        item.submenu = menu
        item.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)
        menu.delegate = self
        menu.autoenablesItems = false
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        add("蜜柑  " + version).isEnabled = false
        #if MIKAN_UPDATES
        check = add("检查更新…", #selector(checkNow))
        menu.addItem(.separator())
        for (i, title) in ["关闭自动更新", "仅提醒新版本", "自动下载，退出时安装"].enumerated() {
            let entry = add(title, #selector(changeMode(_:)))
            entry.tag = i
            modes.append(entry)
        }
        controller.startUpdater()
        #else
        add("离线构建 · 不检查更新").isEnabled = false
        #endif
        menu.addItem(.separator())
        add("前往 GitHub 下载…", #selector(openReleases))
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector? = nil) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        menu.addItem(entry)
        return entry
    }

    @objc private func openReleases() { NSWorkspace.shared.open(Self.releases) }

    #if MIKAN_UPDATES
    func menuWillOpen(_ menu: NSMenu) {
        check.isEnabled = updater.canCheckForUpdates
        let selected = updater.automaticallyChecksForUpdates
            ? (updater.automaticallyDownloadsUpdates ? 2 : 1) : 0
        for entry in modes { entry.state = entry.tag == selected ? .on : .off }
    }

    @objc private func checkNow() {
        if updater.canCheckForUpdates { controller.checkForUpdates(nil) }
    }

    @objc private func changeMode(_ sender: NSMenuItem) {
        let automatic = sender.tag == 2
        if !automatic { updater.automaticallyDownloadsUpdates = false }
        updater.automaticallyChecksForUpdates = sender.tag != 0
        if automatic { updater.automaticallyDownloadsUpdates = true }
    }
    #endif
}

#if MIKAN_UPDATES
extension Updates: SPUStandardUserDriverDelegate {
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    // Never take focus from the frontmost app to advertise a scheduled update.
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handled: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !handled else { return }
        let version = update.displayVersionString
        DispatchQueue.main.async { [weak self] in
            self?.item.title = "有新版本 · " + version
            self?.check.title = "查看更新…"
            self?.onReminder?(true)
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        DispatchQueue.main.async { [weak self] in
            self?.item.title = "版本与更新"
            self?.check.title = "检查更新…"
            self?.onReminder?(false)
        }
    }
}
#endif
