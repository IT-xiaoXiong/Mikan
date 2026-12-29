import AppKit
import SwiftUI
import ServiceManagement

@main
final class Mikan: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var pauseItem: NSMenuItem!
    private var recallItem: NSMenuItem!
    private var typingItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private let cats = NSMenu(title:"切换猫咪")
    private let modes = NSMenu(title:"陪伴模式")
    private let tricks = NSMenu(title:"逗一逗")
    private var paused = false
    @MainActor private lazy var updates = Updates()
    private var settings: NSWindow?
    private var desktop: Desktop?
    private var renderer: Renderer!
    private var prefs: Preferences!
    #if MIKAN_QA
    private let smoke = true
    #else
    private let smoke = false
    #endif

    static func main() {
        let app=NSApplication.shared
        let delegate=Mikan()
        app.setActivationPolicy(.accessory)
        app.delegate=delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !smoke, let id=Bundle.main.bundleIdentifier,
           let existing=NSRunningApplication.runningApplications(withBundleIdentifier:id)
              .first(where: { $0.processIdentifier != getpid() && !$0.isTerminated }) {
            existing.activate()
            NSApp.terminate(nil)
            return
        }
        do {
            guard let shader=Bundle.main.url(forResource:"Mikan",withExtension:"metal")
            else { throw RenderError.pipeline }
            renderer = try Renderer(shader:shader)
        } catch {
            if smoke { print(error); exit(1) }
            let alert=NSAlert(error:error)
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        let preview: Coat? = CommandLine.arguments.contains("--preview-ginkgo") ? .ginkgo : nil
        prefs=Preferences(persist:!smoke,preview:preview)
        let pet=Desktop(renderer,options:prefs.options)
        desktop=pet
        prefs.changed = { [weak pet] in pet?.configure($0) }
        pet.reportTyping = { [weak self] in self?.prefs.letterState = $0 }
        prefs.perform = { [weak pet] in pet?.play($0) }
        makeMenu()
        pet.start()
        #if MIKAN_QA
        if CommandLine.arguments.contains("--motion-run") { checkMotion(pet) }
        else if CommandLine.arguments.contains("--input-run") { checkInputs(pet) }
        else if CommandLine.arguments.contains("--hover-run") {
            if #available(macOS 14.4, *) { verifyDesktopClearance(pet) }
            else { print("Hover window capture requires macOS 14.4"); exit(19) }
        }
        else { checkWindow() }
        #else
        if CommandLine.arguments.contains("--settings") { showSettings() }
        #endif
    }

    @MainActor private func makeMenu() {
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image=NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"蜜柑")
        item.button?.toolTip="蜜柑 · Mikan"
        let menu=NSMenu()
        menu.delegate=self
        func add(_ title:String, _ icon:String, _ action:Selector, _ key:String = "") -> NSMenuItem {
            let entry=NSMenuItem(title:title,action:action,keyEquivalent:key)
            entry.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)
            entry.target=self
            menu.addItem(entry)
            return entry
        }
        _=add("蜜柑设置…","slider.horizontal.3",#selector(showSettings),",")
        let picker=NSMenuItem(title:"切换猫咪",action:nil,keyEquivalent:"")
        picker.image=NSImage(systemSymbolName:"pawprint",accessibilityDescription:nil)
        for coat in Coat.allCases {
            let entry=NSMenuItem(title:prefs.names[coat],action:#selector(chooseCat(_:)),keyEquivalent:"")
            entry.tag=coat.rawValue
            entry.image=CatPortrait.menuIcon(coat)
            entry.target=self
            cats.addItem(entry)
        }
        picker.submenu=cats
        menu.addItem(picker)
        for mode in Company.allCases {
            let row=modes.addItem(withTitle:mode.name,action:#selector(changeMode(_:)),keyEquivalent:"")
            row.target=self
            row.tag=mode.rawValue
        }
        for action in Pastime.toys {
            let row=tricks.addItem(withTitle:action.name,action:#selector(play(_:)),keyEquivalent:"")
            row.target=self
            row.tag=action.rawValue
        }
        for (submenu,icon) in [(modes,"heart"),(tricks,"tennisball")] {
            let entry=NSMenuItem(title:submenu.title,action:nil,keyEquivalent:"")
            entry.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)
            entry.submenu=submenu
            menu.addItem(entry)
        }
        typingItem=add("下次一起打字","keyboard",#selector(invite))
        recallItem=add("叫回来","hand.wave",#selector(callBack))
        pauseItem=add("暂停陪伴","pause.fill",#selector(togglePause))
        menu.addItem(.separator())
        loginItem=add("登录时启动","power",#selector(toggleLogin))
        updates.onReminder = { [weak self] available in
            self?.item.button?.contentTintColor = available ? .systemOrange : nil
        }
        menu.addItem(updates.item)
        menu.addItem(.separator())
        _=add("退出蜜柑","rectangle.portrait.and.arrow.right",#selector(quit),"q")
        item.menu=menu
    }

    @objc private func changeMode(_ entry:NSMenuItem) {
        if let mode = Company(rawValue:entry.tag) { prefs.options.habits.mode = mode }
    }
    @objc private func play(_ entry:NSMenuItem) {
        if let kind = Pastime(rawValue:entry.tag) { desktop?.play(kind) }
    }
    @objc private func chooseCat(_ entry:NSMenuItem) {
        guard let coat=Coat(rawValue:entry.tag) else { return }
        prefs.options.coatIndex=coat.rawValue
    }

    func menuWillOpen(_ menu:NSMenu) {
        for entry in cats.items {
            guard let coat = Coat(rawValue: entry.tag) else { continue }
            entry.title = prefs.names[coat]
            entry.state = coat == prefs.options.coat ? .on : .off
        }
        for entry in modes.items {
            entry.state = entry.tag == prefs.options.habits.mode.rawValue ? .on : .off
        }
        tricks.supermenu?.items.first(where:{ $0.submenu === tricks })?.isHidden = paused
        typingItem.isHidden = paused || !prefs.options.habits.canType
        typingItem.state = desktop?.invited == true ? .on : .off
        recallItem.isHidden = paused || (desktop?.hasOwnPlans != true && prefs.options.habits.mode == .follow)
        recallItem.title = prefs.options.habits.mode == .follow ? "叫回来" : "叫来陪我一会儿"
        let status = SMAppService.mainApp.status
        loginItem.state = status == .enabled ? .on : (status == .requiresApproval ? .mixed : .off)
        loginItem.title = status == .requiresApproval ? "登录启动等待系统批准…" : "登录时启动"
        item.button?.toolTip=desktop?.cursorFallback == true ? "系统保留了原指针，已叠加光标标记" : "蜜柑 · Mikan"
    }

    @objc private func invite() { desktop?.invite() }

    @objc private func toggleLogin() {
        do {
            let service=SMAppService.mainApp
            if service.status == .enabled { try service.unregister() }
            else {
                if service.status != .requiresApproval { try service.register() }
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert=NSAlert(error:error)
            alert.messageText="登录项未更改"
            alert.informativeText=error.localizedDescription + "\n请将蜜柑放入「应用程序」文件夹后重新打开，再试一次。"
            alert.runModal()
        }
    }

    @objc private func callBack() { desktop?.recall() }

    @objc private func togglePause() {
        paused.toggle()
        desktop?.setPaused(paused)
        pauseItem.title=paused ? "继续陪伴" : "暂停陪伴"
        pauseItem.image=NSImage(systemSymbolName:paused ? "play.fill" : "pause.fill",accessibilityDescription:nil)
        item.button?.image=NSImage(systemSymbolName:paused ? "pause.circle" : "pawprint.fill",accessibilityDescription:"蜜柑")
    }

    @objc private func showSettings() {
        if settings == nil {
            let view=SettingsView(prefs:prefs,renderer:renderer)
            let host=NSHostingView(rootView:view)
            let window=NSWindow(contentRect:NSRect(x:0,y:0,width:708,height:512),
                                styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
            window.title="蜜柑设置"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent=true
            window.isMovableByWindowBackground=true
            window.isReleasedWhenClosed=false
            host.sizingOptions=[]
            window.contentView=host
            window.setFrame(NSRect(x:0,y:0,width:708,height:512),display:true)
            window.center()
            settings=window
        }
        if smoke { settings?.orderFrontRegardless() }
        else {
            NSApp.activate(ignoringOtherApps:true)
            settings?.makeKeyAndOrderFront(nil)
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        desktop?.stop()
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }

    #if MIKAN_QA
    @MainActor private func checkInputs(_ pet: Desktop) {
        pet.checkInput=true
        prefs.options.sleepDelay=10
        verifyEvents(pet)
    }

    private func checkMotion(_ pet: Desktop) {
        // Warm the renderer and display link separately from the measured run.
        var previous=CACurrentMediaTime()
        var count=0
        Timer.scheduledTimer(withTimeInterval:1,repeats:true) { timer in
            let now=CACurrentMediaTime()
            if !pet.simulate {
                _ = pet.statistics()
                previous = now
                pet.simulate = true
                return
            }
            print(String(format:"window test %.2f s",now-previous),pet.statistics())
            previous=now
            count+=1
            if count==6 { timer.invalidate(); pet.reportPacing(); NSApp.terminate(nil) }
        }.tolerance=0.001
    }
    // Explicit local smoke run. Does not post system events, change preferences or register login items.
    private func checkWindow() {
        guard let desktop else { exit(2) }
        let saved=prefs.options
        for coat in Coat.allCases {
            guard let entry=cats.item(withTag:coat.rawValue), entry.image != nil, let action=entry.action,
                  NSApp.sendAction(action,to:entry.target,from:entry),
                  desktop.options.coat==coat else { exit(6) }
        }
        guard let menu=item.menu, let silver=cats.item(withTag:Coat.ginkgo.rawValue) else { exit(7) }
        let names=prefs.names
        prefs.names.rename(.ginkgo,to:"松饼")
        menuWillOpen(menu)
        guard silver.title=="松饼" else { exit(8) }
        prefs.names=names
        menuWillOpen(menu)
        guard silver.title==names[.ginkgo] else { exit(9) }
        print("verified cat picker",cats.items.map(\.title))
        prefs.options=saved
        showSettings()
        DispatchQueue.main.asyncAfter(deadline:.now()+1.15) { self.snapshot("appearance") }
        DispatchQueue.main.asyncAfter(deadline:.now()+2.45) {
            print("active",desktop.diagnostics)
            if CommandLine.arguments.contains("--habits") {
                self.prefs.tab = 2
            } else {
                self.prefs.tab=1
                self.prefs.demo = .nap
            }
            if self.prefs.options.coat != .ginkgo { self.prefs.options.coatIndex = 2 }
            self.prefs.options.size = 128
            self.togglePause()
            print("paused",desktop.diagnostics)
            self.togglePause()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+3.95) { self.snapshot("behavior") }
        DispatchQueue.main.asyncAfter(deadline:.now()+4.65) {
            if let settings=self.settings {
                let rect=settings.frame
                guard let edge=DesktopHints.bounds(of:getpid()),
                      abs(CGFloat(edge.w)-rect.maxY)<2,abs(CGFloat(edge.x)-rect.minX)<2,
                      abs(CGFloat(edge.y)-rect.minY)<2,abs(CGFloat(edge.z)-rect.maxX)<2 else { exit(18) }
                print("WindowServer top edge matches the AppKit settings frame")
                if self.prefs.tab == 2 { verifyPractice(in:settings) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+5.3) {
            print("resumed",desktop.diagnostics)
            self.settings?.orderOut(nil)
            if desktop.framesSubmitted < 20 { print("No Metal frames"); exit(3) }
            NSApp.terminate(nil)
        }
    }
    private func snapshot(_ name:String) {
        if #available(macOS 14.4, *), let settings, let desktop {
            captureOurWindows([settings.windowNumber:name,desktop.windowNumber:name+"-cat"])
        }
    }
    #endif
}
