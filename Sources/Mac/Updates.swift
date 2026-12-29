import AppKit
#if MIKAN_UPDATES
import Sparkle
#endif

/// Sparkle owns the two persisted preferences. The menu presents their effective mode.
@MainActor
final class Updates: NSObject, NSMenuDelegate {
    private static let releases = [
        URL(string: "https://github.com/IT-xiaoXiong/Mikan/releases")!,
        URL(string: "https://gitee.com/it-xiaoxiong/Mikan/releases")!
    ]
    let item = NSMenuItem(title: "版本与更新", action: nil, keyEquivalent: "")
    var onReminder: ((Bool) -> Void)?
    private let menu = NSMenu(title: "版本与更新")
    #if MIKAN_UPDATES
    private weak var observer: SPUUpdaterDelegate?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: self
    )
    private var updater: SPUUpdater { controller.updater }
    private var modes: [NSMenuItem] = []
    private var check: NSMenuItem!
    private enum Source: Int { case automatic, github, gitee }
    private static let sourceKey = "mikan.updateSource.v1"
    private var source = Source(rawValue: UserDefaults.standard.integer(forKey: Updates.sourceKey)) ?? .automatic
    private var sources = [NSMenuItem]()
    private var mirrorAttempt = false
    private var reminderVersion: String?
    private var probing = false
    private var nextMirror = false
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

    // These titles depend on the current session as well as the language.
    func refreshStatus() {
        #if MIKAN_UPDATES
        item.title = reminderVersion.map { tr("有新版本 · ")+$0 } ?? tr("版本与更新")
        check.title = probing ? tr("正在检查更新…") : reminderVersion != nil ? tr("查看更新…") : tr("检查更新…")
        #endif
    }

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
        menu.addItem(.separator())
        let choices = NSMenu(title:"更新来源")
        choices.autoenablesItems = false
        add("更新来源").submenu = choices
        for (index, title) in ["自动（GitHub 优先）", "仅 GitHub", "仅 Gitee"].enumerated() {
            let choice = NSMenuItem(title:title,action:#selector(changeSource(_:)),keyEquivalent:"")
            choice.target = self
            choice.tag = index
            choices.addItem(choice)
            sources.append(choice)
        }
        controller.startUpdater()
        #else
        add("离线构建 · 不检查更新").isEnabled = false
        #endif
        menu.addItem(.separator())
        add("前往 GitHub 下载…", #selector(openReleases(_:))).tag = 0
        add("前往 Gitee 下载…", #selector(openReleases(_:))).tag = 1
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector? = nil) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        menu.addItem(entry)
        return entry
    }

    @objc private func openReleases(_ sender: NSMenuItem) {
        NSWorkspace.shared.open(Self.releases[sender.tag])
    }

    #if MIKAN_UPDATES
    func menuWillOpen(_ menu: NSMenu) {
        check.isEnabled = updater.canCheckForUpdates && !probing
        for entry in sources {
            entry.state = entry.tag == source.rawValue ? .on : .off
            entry.isEnabled = !updater.sessionInProgress
        }
        let selected = updater.automaticallyChecksForUpdates
            ? (updater.automaticallyDownloadsUpdates ? 2 : 1) : 0
        for entry in modes { entry.state = entry.tag == selected ? .on : .off }
    }

    @objc private func checkNow() {
        guard updater.canCheckForUpdates, !probing else { return }
        // A silent probe avoids a first error dialog when the primary host is down.
        // Keep Sparkle in charge of resuming an already staged update.
        if source == .automatic && !updater.sessionInProgress {
            probing = true
            refreshStatus()
            updater.checkForUpdateInformation()
        } else {
            controller.checkForUpdates(nil)
        }
    }

    @objc private func changeSource(_ sender: NSMenuItem) {
        guard !updater.sessionInProgress, let choice = Source(rawValue:sender.tag) else { return }
        source = choice
        mirrorAttempt = false
        nextMirror = false
        UserDefaults.standard.set(choice.rawValue, forKey:Self.sourceKey)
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
extension Updates: SPUUpdaterDelegate {
    // Keep the feed stable between sessions. Sparkle treats a URL change
    // during timer setup as a reason to check again immediately.
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        mirrorAttempt = source == .automatic && nextMirror
        nextMirror = false
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        let key = source == .gitee || mirrorAttempt ? "MikanGiteeFeedURL" : "SUFeedURL"
        return Bundle.main.object(forInfoDictionaryKey:key) as? String
    }

    // The two feeds point to the same signed archive. Never treat a parse,
    // signature, validation, cancellation or installation error as a network failure.
    static func canRetry(_ error: Error?) -> Bool {
        guard let issue = error as NSError? else { return false }
        if issue.domain == SUSparkleErrorDomain {
            guard [1001, 1002, 2001].contains(issue.code) else { return false }
            if let cause = issue.userInfo[NSUnderlyingErrorKey] as? NSError {
                return canRetry(cause)
            }
            return true
        }
        guard issue.domain == NSURLErrorDomain else { return false }
        return [NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                NSURLErrorDNSLookupFailed, NSURLErrorNetworkConnectionLost, NSURLErrorNotConnectedToInternet,
                NSURLErrorBadServerResponse, NSURLErrorResourceUnavailable].contains(issue.code)
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor kind: SPUUpdateCheck, error: Error?) {
        let manual = probing && kind == .updateInformation
        if manual {
            probing = false
            refreshStatus()
        }
        let retry = source == .automatic && !mirrorAttempt && Self.canRetry(error)
        let scheduled = kind == .updatesInBackground
        guard manual || (retry && scheduled && updater.automaticallyChecksForUpdates) else { return }

        // Starting the follow-up inside the completion callback prevents a
        // race with Sparkle's asynchronous rescheduling of its daily timer.
        guard !updater.sessionInProgress else { return }
        nextMirror = retry
        if manual { controller.checkForUpdates(nil) }
        else { updater.checkForUpdatesInBackground() }
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        observer?.updater?(updater, willInstallUpdateOnQuit:item, immediateInstallationBlock:install) ?? false
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        observer?.updater?(updater, didAbortWithError:error)
    }
}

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
            self?.reminderVersion = version
            self?.refreshStatus()
            self?.onReminder?(true)
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        DispatchQueue.main.async { [weak self] in
            self?.reminderVersion = nil
            self?.refreshStatus()
            self?.onReminder?(false)
        }
    }
}
#endif
