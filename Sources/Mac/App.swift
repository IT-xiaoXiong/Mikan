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
    private let playground = NSMenu(title:"顶部乐园")
    private let deskGuard = DeskGuard()
    private var originalTitles = [ObjectIdentifier:String]()
    private var pause = PauseState()
    private var paused: Bool { pause.hidden }
    @MainActor private lazy var updates = Updates()
    private var settings: NSWindow?
    private var desktop: Desktop?
    private var renderer: Renderer!
    private var prefs: Preferences!
    private static let reopen = Notification.Name("local.mikan.reopen")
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
            existing.activate(options:.activateIgnoringOtherApps)
            DistributedNotificationCenter.default().postNotificationName(Self.reopen,object:nil,
                                                                           userInfo:nil,deliverImmediately:true)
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
        if !smoke {
            applyDockPolicy(prefs.options.showDockIcon)
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(reopenSettings(_:)),
                                                                 name:Self.reopen,object:nil,suspensionBehavior:.deliverImmediately)
        }
        let pet=Desktop(renderer,options:prefs.options)
        desktop=pet
        prefs.changed = { [weak self,weak pet] options in
            self?.applyDockPolicy(options.showDockIcon)
            pet?.configure(options)
        }
        pet.reportTyping = { [weak self] in self?.prefs.letterState = $0 }
        prefs.perform = { [weak self] in self?.perform($0) }
        makeMenu()
        pet.statusIconFrame = { [weak self] in self?.item.button?.window?.frame }
        if !smoke {
            deskGuard.toggle = { [weak self] in self?.togglePause() }
            deskGuard.visibility = { [weak self] hidden in self?.setAutomaticPause(hidden) }
        }
        prefs.deskChanged = { [weak self] rules in self?.applyDeskRules(rules) }
        applyDeskRules(prefs.desk)
        #if MIKAN_QA
        pet.checkPatience = CommandLine.arguments.contains("--sulk-run")
        let motionTest = pet.checkPatience || CommandLine.arguments.contains("--motion-run")
        if motionTest, let f = NSScreen.main?.frame {
            // Warm up on the same screen, without a real hover or click
            // changing the starting pose before the synthetic pursuit.
            pet.testPointer = NSPoint(x:f.midX,y:f.midY)
        }
        if pet.checkPatience { prefs.options.nature = .curious }
        #endif
        if !paused { pet.start() }
        #if MIKAN_QA
        if motionTest { checkMotion(pet) }
        else if CommandLine.arguments.contains("--input-run") { checkInputs(pet) }
        else if CommandLine.arguments.contains("--hover-run") {
            let style: HoverStyle = CommandLine.arguments.contains("--outline") ? .outline :
                CommandLine.arguments.contains("--eraser") ? .eraser : .solid
            prefs.options.hoverStyle = style
            if #available(macOS 14.4, *) { verifyDesktopClearance(pet,style:style) }
            else { print("Hover window capture requires macOS 14.4"); exit(19) }
        }
        else if CommandLine.arguments.contains("--top-run") { checkPlayground(pet) }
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
        let guide=tricks.addItem(withTitle:"怎么逗猫…",action:#selector(showGuide),keyEquivalent:"")
        guide.target=self
        let toys = NSMenu(title:"陪它玩")
        for kind in Lure.allCases {
            let command = toys.addItem(withTitle:kind.name,action:#selector(chooseLure(_:)),keyEquivalent:"")
            command.tag = kind.rawValue
            command.target = self
        }
        toys.addItem(.separator())
        toys.addItem(withTitle:"收起玩具",action:#selector(chooseLure(_:)),keyEquivalent:"").target = self
        let together = tricks.addItem(withTitle:"陪它玩",action:nil,keyEquivalent:"")
        together.submenu = toys
        tricks.addItem(.separator())
        for group in Pastime.menu {
            let list: NSMenu
            if group.title.isEmpty { list = tricks }
            else {
                if tricks.items.last?.action == #selector(play(_:)) { tricks.addItem(.separator()) }
                list = NSMenu(title:group.title)
                tricks.addItem(withTitle:group.title,action:nil,keyEquivalent:"").submenu = list
            }
            for action in group.entries {
                let row=list.addItem(withTitle:action.name,action:#selector(play(_:)),keyEquivalent:"")
                row.target=self
                row.tag=action.rawValue
            }
        }
        for (submenu,icon) in [(modes,"heart"),(tricks,"tennisball")] {
            let entry=NSMenuItem(title:submenu.title,action:nil,keyEquivalent:"")
            entry.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)
            entry.submenu=submenu
            menu.addItem(entry)
        }
        let top = NSMenuItem(title:playground.title,action:nil,keyEquivalent:"")
        top.image = NSImage(systemSymbolName:"menubar.rectangle",accessibilityDescription:nil)
        top.submenu = playground
        playground.autoenablesItems = false
        let pin = playground.addItem(withTitle:"仅留在顶部",action:#selector(toggleTop),keyEquivalent:"")
        pin.target = self
        playground.addItem(.separator())
        func group(_ name: String, _ scenes: [(String,TopScenario)]) {
            let submenu = NSMenu(title:name)
            submenu.autoenablesItems = false
            playground.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu = submenu
            for (title,scene) in scenes {
                let entry = submenu.addItem(withTitle:title,action:#selector(visitTop(_:)),keyEquivalent:"")
                entry.tag = scene.rawValue
                entry.target = self
            }
        }
        group("陪伴与起居",[("去刘海偷看我",.notchPeek),("去右上角干饭",.topEat),("去猫砂盆如厕",.litter),
                          ("去角落打盹",.topSleep),("伸个大懒腰",.topStretch),("洗脸理毛",.topWash)])
        group("玩具与惊喜",[("放只小蝴蝶",.butterfly),("挂条小鱼干",.fish),("放个猫纸箱",.boxHide),
                          ("放一只小鸟",.bird),("扔个毛线球",.yarn),("顶部扑星",.topHunt),
                          ("炸毛喊老吴",.topPuff),("拍拍爪印图标",.tapIcon),("在顶部自由逛逛",.topRoam)])
        menu.addItem(top)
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

    @objc private func chooseLure(_ entry: NSMenuItem) {
        let kind = Lure(rawValue:entry.tag)
        if kind != nil && prefs.options.top.scope == .topOnly { prefs.options.top.scope = .both }
        desktop?.lure(kind)
    }
    @objc private func changeMode(_ entry:NSMenuItem) {
        if let mode = Company(rawValue:entry.tag) { prefs.options.habits.mode = mode }
    }
    @objc private func play(_ entry:NSMenuItem) {
        if let kind = Pastime(rawValue:entry.tag) { perform(kind) }
    }
    private func perform(_ kind: Pastime) {
        if prefs.options.top.scope == .topOnly { prefs.options.top.scope = .both }
        desktop?.play(kind)
    }
    @objc private func chooseCat(_ entry:NSMenuItem) {
        guard let coat=Coat(rawValue:entry.tag) else { return }
        prefs.options.coatIndex=coat.rawValue
    }

    private var topCommands: [NSMenuItem] {
        playground.items.compactMap { $0.submenu }.flatMap { $0.items }
    }

    func menuWillOpen(_ menu:NSMenu) {
        for entry in cats.items {
            guard let coat = Coat(rawValue: entry.tag) else { continue }
            entry.title = prefs.names.display(coat,english:Interface.english)
            entry.state = coat == prefs.options.coat ? .on : .off
        }
        for entry in modes.items {
            entry.state = entry.tag == prefs.options.habits.mode.rawValue ? .on : .off
        }
        tricks.supermenu?.items.first(where:{ $0.submenu === tricks })?.isHidden = paused
        let top = prefs.options.top
        playground.items.first?.state = top.scope == .topOnly ? .on : .off
        for entry in topCommands where entry.action == #selector(visitTop(_:)) {
            if let scene = TopScenario(rawValue:entry.tag) {
                entry.isEnabled = !paused && top.scope != .desktopOnly && top.allows(scene)
            }
        }
        typingItem.isHidden = paused || top.scope == .topOnly || !prefs.options.habits.canType
        typingItem.state = desktop?.invited == true ? .on : .off
        recallItem.isHidden = paused || (desktop?.hasOwnPlans != true && prefs.options.habits.mode == .follow)
        recallItem.title = prefs.options.habits.mode == .follow ? tr("叫回来") : tr("叫来陪我一会儿")
        let status = SMAppService.mainApp.status
        loginItem.state = status == .enabled ? .on : (status == .requiresApproval ? .mixed : .off)
        loginItem.title = status == .requiresApproval ? tr("登录启动等待系统批准…") : tr("登录时启动")
        item.button?.toolTip=desktop?.cursorFallback == true ? tr("系统保留了原指针，已叠加光标标记") : tr("蜜柑 · Mikan")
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
            alert.messageText=tr("登录项未更改")
            alert.informativeText=error.localizedDescription + "\n"+tr("请将蜜柑放入「应用程序」文件夹后重新打开，再试一次。")
            alert.runModal()
        }
    }

    @objc private func visitTop(_ entry: NSMenuItem) {
        if let scene = TopScenario(rawValue:entry.tag) { desktop?.triggerTop(scene) }
    }

    @objc private func toggleTop() {
        if prefs.options.top.scope == .topOnly { callBack() }
        else { prefs.options.top.scope = .topOnly }
    }

    @objc private func callBack() {
        desktop?.recall()
        if prefs.options.top.scope == .topOnly { prefs.options.top.scope = .both }
    }

    private func translateMenu(_ menu: NSMenu) {
        guard menu !== cats else { return }
        for entry in menu.items where !entry.isSeparatorItem {
            let key=ObjectIdentifier(entry)
            if originalTitles[key] == nil { originalTitles[key]=entry.title }
            if let source=originalTitles[key] {
                if source.hasPrefix("蜜柑  ") {
                    entry.title=tr("蜜柑  ")+source.dropFirst(4)
                } else {
                    entry.title=tr(source)
                }
                if entry.attributedTitle != nil {
                    entry.attributedTitle=NSAttributedString(string:entry.title,attributes:[.font:NSFont.boldSystemFont(ofSize:11)])
                }
            }
            if let child=entry.submenu { translateMenu(child) }
        }
    }

    @MainActor private func applyDeskRules(_ rules: DeskRules) {
        let english=rules.language.usesEnglish
        if originalTitles.isEmpty || Interface.english != english {
            Interface.english=english
            settings?.title=tr("蜜柑设置")
            if let menu=item.menu {
                translateMenu(menu)
                updates.refreshStatus()
                menuWillOpen(menu)
            }
            updatePause(paused)
        }
        if !smoke { prefs.shortcutUnavailable = !deskGuard.configure(rules) }
    }

    private func setAutomaticPause(_ hidden: Bool) {
        guard pause.automatic != hidden else { return }
        let previous = paused
        pause.automatic = hidden
        updatePause(previous)
    }

    @objc private func togglePause() {
        let previous = paused
        pause.manual.toggle()
        updatePause(previous)
    }

    private func updatePause(_ previous: Bool) {
        if previous != paused { desktop?.setPaused(paused) }
        pauseItem.title = pause.manual ? tr("继续陪伴") : pause.automatic ? tr("免打扰中 · 保持暂停") : tr("暂停陪伴")
        pauseItem.image=NSImage(systemSymbolName:pause.manual ? "play.fill" : "pause.fill",accessibilityDescription:nil)
        item.button?.image=NSImage(systemSymbolName:paused ? "pause.circle" : "pawprint.fill",accessibilityDescription:tr("蜜柑"))
    }

    private func applyDockPolicy(_ show: Bool) {
        let policy: NSApplication.ActivationPolicy = show ? .regular : .accessory
        guard !smoke, NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if settings?.isVisible == true { showSettings() }
    }

    @objc private func reopenSettings(_ note: Notification) { showSettings() }

    @objc private func showGuide() {
        prefs.teach()
        showSettings()
    }

    @objc private func showSettings() {
        if settings == nil {
            let view=SettingsView(prefs:prefs,renderer:renderer)
            let host=NSHostingView(rootView:view)
            let window=NSWindow(contentRect:NSRect(x:0,y:0,width:708,height:512),
                                styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
            window.title=tr("蜜柑设置")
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
            if settings?.isMiniaturized == true { settings?.deminiaturize(nil) }
            settings?.makeKeyAndOrderFront(nil)
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self,name:Self.reopen,object:nil)
        deskGuard.stop()
        desktop?.stop()
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }

    #if MIKAN_QA
    private func checkPlayground(_ pet: Desktop) {
        let entries = topCommands.filter { $0.action == #selector(visitTop(_:)) }
        let actions = tricks.items.flatMap { $0.submenu?.items ?? [$0] }.filter { $0.action == #selector(play(_:)) }
        guard let menu = item.menu, let pin = playground.items.first, let toggle = pin.action,
              playground.items.count == 4, entries.count == 15, actions.map({ $0.tag }) == Pastime.toys.map({ $0.rawValue }),
              NSApp.activationPolicy() == .accessory, NSApp.sendAction(toggle,to:pin.target,from:pin) else { exit(13) }
        menuWillOpen(menu)
        guard pin.state == .on, pet.options.top.scope == .topOnly, pet.passesClicks else { exit(14) }
        showSettings()
        prefs.tab = 3
        let scenes: [TopScenario] = [.notchPeek,.topEat,.litter,.topSleep,.topStretch,.topWash,
                                     .butterfly,.fish,.boxHide,.bird,.yarn,.topHunt,.topPuff,.tapIcon,.topRoam]
        let demos: [Demo] = [.topPeek,.topEat,.topLitter,.topSleep,.topSleep,.topLitter,.topButterfly,
                             .topFish,.topBox,.topBird,.topYarn,.topBird,.topPeek,.topPeek,.topJump]
        let interval = 2.1
        var delay = 0.25
        prefs.options.top.avoidance = .none
        prefs.options.top.hideInFullscreen = false
        for (i,scene) in scenes.enumerated() {
            DispatchQueue.main.asyncAfter(deadline:.now() + delay) {
                let entry = entries[i]
                self.prefs.demo = demos[i]
                self.prefs.options.top.sizeMode = i == 5 ? .cozy : i == 6 ? .keepSize : .fitNotch
                guard entry.tag == scene.rawValue, entry.isEnabled, let action = entry.action,
                      NSApp.sendAction(action,to:entry.target,from:entry), pet.passesClicks,
                      pet.topScenario == scene || pet.topScenario == .vaultJump else { exit(15) }
                print("top menu",entry.title,"scene",pet.topScenario as Any,pet.diagnostics)
                let sample = scene == .butterfly ? 2.57 : scene == .boxHide ? 1.85 : scene == .topSleep ? 1.6 : 0.86
                DispatchQueue.main.asyncAfter(deadline:.now()+sample) {
                    let mode = pet.options.top.sizeMode
                    if mode == .keepSize && pet.topSize != pet.options.size { exit(20) }
                    if mode == .cozy && !(54...pet.options.size).contains(pet.topSize) { exit(21) }
                    print("top size",mode,pet.topSize)
                    self.snapshot("top-\(i)")
                }
            }
            delay += [.butterfly,.boxHide,.topSleep].contains(scene) ? 3.6 : interval
        }
        let finish = delay
        DispatchQueue.main.asyncAfter(deadline:.now()+finish) {
            self.callBack()
            self.menuWillOpen(menu)
            guard pin.state == .off, pet.options.top.scope == .both, pet.topScenario == nil,
                  pet.framesSubmitted > 20 else { exit(16) }
            self.prefs.options.top = TopPlayOptions(freeRoam:false,notchZone:false,trayZone:false)
            self.menuWillOpen(menu)
            guard entries.allSatisfy({ !$0.isEnabled }) else { exit(17) }
            self.prefs.demo = .topPeek
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+finish+0.65) { self.snapshot("top-disabled") }
        DispatchQueue.main.asyncAfter(deadline:.now()+finish+1.4) {
            print("verified top controls, click-through, recall and disabled zones")
            NSApp.terminate(nil)
        }
    }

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
            if pet.checkPatience ? (count>=27 || pet.patiencePassed) : count==6 {
                timer.invalidate()
                pet.reportPacing()
                if pet.checkPatience {
                    guard pet.patiencePassed else { print("Incomplete chase break"); exit(34) }
                    print("Verified full chase break and resumed pursuit in the click-through panel")
                }
                NSApp.terminate(nil)
            }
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
        if CommandLine.arguments.contains("--english") {
            prefs.desk.language = .english
            guard silver.title=="Ginkgo", item.menu?.items.first?.title=="Mikan settings…" else { exit(33) }
        }
        if CommandLine.arguments.contains("--bow") { prefs.options.decoration = .bow }
        showSettings()
        DispatchQueue.main.asyncAfter(deadline:.now()+1.15) { self.snapshot("appearance") }
        DispatchQueue.main.asyncAfter(deadline:.now()+2.45) {
            print("active",desktop.diagnostics)
            if CommandLine.arguments.contains("--guide") {
                self.showGuide()
                if CommandLine.arguments.contains("--sulk") { self.prefs.teach(.patience) }
            } else if CommandLine.arguments.contains("--top-settings") {
                self.prefs.tab = 3
            } else if CommandLine.arguments.contains("--office") {
                self.prefs.tab = 4
            } else if CommandLine.arguments.contains("--habits") {
                self.prefs.tab = 2
            } else {
                self.prefs.tab=1
                if CommandLine.arguments.contains("--outline") { self.prefs.options.hoverStyle = .outline }
                if CommandLine.arguments.contains("--eraser") { self.prefs.options.hoverStyle = .eraser }
                self.prefs.demo = .nap
                if CommandLine.arguments.contains("--bird") {
                    // The tab's onChange resets the activity first, just as
                    // when the user selects an item after opening Motion.
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { self.prefs.demo = .birdHunt }
                }
            }
            if self.prefs.options.coat != .ginkgo { self.prefs.options.coatIndex = 2 }
            self.prefs.options.size = 128
            self.togglePause()
            print("paused",desktop.diagnostics)
            self.togglePause()
        }
        let captureDelay = CommandLine.arguments.contains("--sulk") ? 4.91 : 3.95
        DispatchQueue.main.asyncAfter(deadline:.now()+captureDelay) {
            if CommandLine.arguments.contains("--bird") && self.prefs.demo != .birdHunt { exit(34) }
            self.snapshot(self.prefs.demo.lesson == nil ? "behavior" : "gestures")
        }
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
