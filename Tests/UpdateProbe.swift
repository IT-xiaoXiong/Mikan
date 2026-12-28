import AppKit
import CryptoKit
import Sparkle

// Compiled only by the loopback integration test. The production app never
// creates a signing key or substitutes an update source.
@main
final class UpdateProbe: NSObject, NSApplicationDelegate, SPUUpdaterDelegate {
    private var updates: Updates?
    private var failures = 0

    static func main() {
        if CommandLine.arguments.contains("--test-key") {
            let key = Curve25519.Signing.PrivateKey()
            // Only an ephemeral test key. The test runner reads it via a private pipe.
            print(key.publicKey.rawRepresentation.base64EncodedString())
            print(key.rawRepresentation.base64EncodedString())
            return
        }
        let app = NSApplication.shared
        let probe = UpdateProbe()
        app.setActivationPolicy(.accessory)
        app.delegate = probe
        withExtendedLifetime(probe) { app.run() }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        let bundle = Bundle.main
        guard let id = bundle.bundleIdentifier, id.hasPrefix("local.mikan.updatetest."),
              let feed = bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              let second = bundle.object(forInfoDictionaryKey:"MikanGiteeFeedURL") as? String,
              URL(string:feed)?.host == "127.0.0.1", URL(string:second)?.host == "127.0.0.1" else { exit(10) }
        var names = CatNames()
        if bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String == "2" {
            if CommandLine.arguments.contains("--verify-nickname") {
                let kept = names[.ginkgo] == "松饼" && names[.rose] == Coat.rose.name
                clearTestPreferences()
                guard kept else { exit(22) }
                print("PASS restarted build 2 with the same local nickname")
            }
            exit(0)
        }
        names.rename(.ginkgo,to:"松饼")
        let manager = Updates(observer: self)
        self.updates = manager
        guard let menu = manager.item.submenu else { exit(11) }
        // Exercise the same menu actions and persisted Sparkle settings as the app.
        func select(_ index: Int) {
            guard let entry = menu.item(at: index + 3),
                  let action = entry.action, NSApp.sendAction(action, to: entry.target, from: entry)
            else { exit(12) }
            manager.menuWillOpen(menu)
            guard entry.state == .on else { exit(13) }
        }
        manager.menuWillOpen(menu)
        guard menu.item(at: 3)?.state == .on else { exit(14) }
        guard let choices = menu.item(withTitle:"更新来源")?.submenu,
              choices.items.count == 3, choices.item(at:0)?.state == .on,
              menu.item(withTitle:"前往 Gitee 下载…") != nil else { exit(23) }
        let route = bundle.object(forInfoDictionaryKey:"MikanTestRoute") as? String
        let index = route == "gitee" ? 2 : route == "github" ? 1 : 0
        guard let choice = choices.item(at:index), let action = choice.action,
              NSApp.sendAction(action,to:choice.target,from:choice) else { exit(24) }
        manager.menuWillOpen(menu)
        guard choice.state == .on, UserDefaults.standard.integer(forKey:"mikan.updateSource.v1") == index else { exit(25) }
        let invalid = NSError(domain:SUSparkleErrorDomain,code:3001)
        let wrapped = NSError(domain:SUSparkleErrorDomain,code:2001,userInfo:[NSUnderlyingErrorKey:invalid])
        guard !Updates.canRetry(invalid), !Updates.canRetry(wrapped),
              !Updates.canRetry(URLError(.cancelled)), Updates.canRetry(URLError(.timedOut)) else { exit(26) }
        if route == "manual" {
            // Quit on the validated update notification, before showing an
            // interactive installation prompt in the temporary app.
            NotificationCenter.default.addObserver(self, selector:#selector(foundMirror),
                name:Notification.Name("SUUpdaterDidFindValidUpdateNotification"), object:nil)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
                guard let entry = menu.item(at:1), let action = entry.action,
                      NSApp.sendAction(action,to:entry.target,from:entry) else { exit(28) }
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+18) { exit(29) }
            return
        }
        select(1)
        select(0)
        select(2)
        print("PASS menu starts offline, supports reminders, off and automatic installation")
        DispatchQueue.main.asyncAfter(deadline: .now() + 35) { exit(15) }
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        guard item.versionString == "2" else { exit(16) }
        print("PASS update staged for installation on exit")
        DispatchQueue.main.async { NSApp.terminate(nil) }
        return false
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let problem = error as NSError
        print("Check result",problem.domain,problem.code)
        if Updates.canRetry(error) {
            failures += 1
            if CommandLine.arguments.contains("--expect-stop") && failures == 2 {
                DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                    guard self.failures == 2 else { exit(27) }
                    self.clearTestPreferences()
                    print("PASS stopped after two failed sources")
                    exit(0)
                }
            }
            return
        }
        clearTestPreferences()
        // Sparkle wraps signature failures by phase: feed parsing vs installer validation.
        var issue: NSError? = problem
        var signatureFailure = false
        while let current = issue {
            if current.code == 3001 && current.domain == SUSparkleErrorDomain ||
               current.localizedDescription.localizedCaseInsensitiveContains("sign") ||
               current.localizedDescription.contains("签名") { signatureFailure = true }
            issue = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        guard problem.domain == SUSparkleErrorDomain && signatureFailure else { exit(18) }
        if problem.code == 1000 { exit(20) }
        if problem.code == 4005 { exit(21) }
        exit(19)
    }

    @objc private func foundMirror() {
        print("PASS manual check found the mirror update while automatic updates were off")
        clearTestPreferences()
        exit(0)
    }

    private func clearTestPreferences() {
        if let id = Bundle.main.bundleIdentifier, id.hasPrefix("local.mikan.updatetest.") {
            UserDefaults.standard.removePersistentDomain(forName:id)
        }
    }
}
