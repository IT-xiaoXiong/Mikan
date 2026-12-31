import AppKit
import SwiftUI
import ServiceManagement

@main
final class Mikan: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var meetingItem: NSMenuItem!
    private var pauseItem: NSMenuItem!
    private var recallItem: NSMenuItem!
    private var typingItem: NSMenuItem!
    private var focusItem: NSMenuItem!
    private var resetFocusItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private let cats = NSMenu(title:"切换猫咪")
    private let guests = NSMenu(title:"串门 5 分钟")
    private let modes = NSMenu(title:"陪伴模式")
    private let tricks = NSMenu(title:"逗一逗")
    private let scripts = NSMenu(title:"自定义短剧")
    private let playground = NSMenu(title:"顶部乐园")
    private let deskGuard = DeskGuard()
    private var originalTitles = [ObjectIdentifier:String]()
    private var pause = PauseState()
    private var paused: Bool { pause.hidden }
    @MainActor private lazy var updates = Updates()
    private var settings: NSWindow?
    private var invitation: GuestInvitation?
    private var desktop: Desktop?
    private var renderer: Renderer!
    private var prefs: Preferences!
    private var bridge: AgentBridge?
    private var launchURLs: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let bridge else { launchURLs.append(contentsOf:urls); return }
        for url in urls { bridge.handle(url:url) }
    }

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
        prefs=Preferences(renderer:renderer,defaults:smoke ? nil : .standard,preview:preview)
        if !smoke {
            applyDockPolicy(prefs.options.showDockIcon)
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(reopenSettings(_:)),
                                                                 name:Self.reopen,object:nil,suspensionBehavior:.deliverImmediately)
        }
        let pet=Desktop(renderer,options:prefs.options,reminders:prefs.reminders)
        desktop=pet
        prefs.changed = { [weak self,weak pet] options in
            self?.applyDockPolicy(options.showDockIcon)
            pet?.configure(options)
        }
        pet.reportTyping = { [weak self] in self?.prefs.letterState = $0 }
        pet.reportTop = { [weak self] in self?.prefs.onTop = $0 }
        prefs.perform = { [weak self] in self?.perform($0) }
        prefs.visitTop = { [weak pet] in pet?.triggerTop($0) }
        makeMenu()
        pet.statusIconFrame = { [weak self] in self?.item.button?.window?.frame }
        if !smoke {
            deskGuard.toggle = { [weak self] in self?.togglePause() }
            deskGuard.visibility = { [weak self] hidden,meeting in self?.setAutomaticPause(hidden,meeting:meeting) }
        }
        prefs.meetingChanged = { [weak self] enabled in
            guard let self else { return }
            let previous = self.paused
            self.pause.meetingManual = enabled
            self.updatePause(previous)
        }
        prefs.deskChanged = { [weak self] rules in self?.applyDeskRules(rules) }
        applyDeskRules(prefs.desk)
        #if MIKAN_QA
        pet.checkPatience = CommandLine.arguments.contains("--sulk-run")
        let motionTest = pet.checkPatience || CommandLine.arguments.contains("--motion-run")
        let visitTest = CommandLine.arguments.contains("--visit-run")
        if motionTest || visitTest, let f = NSScreen.main?.frame {
            // Warm up on the same screen, without a real hover or click
            // changing the starting pose before the synthetic pursuit.
            pet.testPointer = NSPoint(x:f.midX,y:f.midY)
        }
        if pet.checkPatience { prefs.options.nature = .curious }
        #endif
        if !paused { pet.start() }
        #if MIKAN_QA
        if CommandLine.arguments.contains("--bridge-run") {
            guard let path = ProcessInfo.processInfo.environment["MIKAN_QA_HOME"] else { exit(85) }
            let directory = URL(fileURLWithPath:path,isDirectory:true)
            let suite = "mikan.qa.bridge." + UUID().uuidString
            let defaults = UserDefaults(suiteName:suite)!
            bridge = AgentBridge(prefs,directory:directory.appendingPathComponent(".mikan"),defaults:defaults)
            verifyLinks(prefs) { self.application(NSApp,open:[$0]) }
            prefs.page = .reminders
            showSettings()
            verifyBridge(prefs,settings:settings!,directory:directory,bridge:bridge!) { defaults.removePersistentDomain(forName:suite) }
            return
        }
        #else
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".mikan")
        bridge = AgentBridge(prefs,directory:directory,defaults:.standard)
        for url in launchURLs { bridge?.handle(url:url) }
        launchURLs.removeAll()
        #endif
        #if MIKAN_QA
        if visitTest {
            Task { @MainActor in
                await verifyVisit(prefs,pet:pet,guests:guests) { self.menuWillOpen(self.item.menu!) }
            }
        } else if motionTest { checkMotion(pet) }
        else if CommandLine.arguments.contains("--input-run") { checkInputs(pet) }
        else if CommandLine.arguments.contains("--hover-run") {
            let style: HoverStyle = CommandLine.arguments.contains("--outline") ? .outline :
                CommandLine.arguments.contains("--eraser") ? .eraser : .solid
            prefs.options.hoverStyle = style
            if #available(macOS 14.4, *) { verifyDesktopClearance(pet,style:style) }
            else { print("Hover window capture requires macOS 14.4"); exit(19) }
        }
        else if CommandLine.arguments.contains("--navigation-run") {
            if CommandLine.arguments.contains("--english") { prefs.desk.language = .english }
            showSettings()
            Task { @MainActor in await verifyNavigation(prefs,pet:pet,settings:settings!) }
        }
        else if CommandLine.arguments.contains("--actions-run") {
            if CommandLine.arguments.contains("--english") { prefs.desk.language = .english }
            menuWillOpen(item.menu!)
            guard let edit = scripts.items.first, let command = edit.action,
                  NSApp.sendAction(command,to:edit.target,from:edit) else { exit(150) }
            Task { @MainActor in
                await verifyCustomActions(prefs,pet:pet,settings:settings!) {
                    self.menuWillOpen(self.item.menu!)
                    guard let play = self.scripts.items.last, let action = play.action,
                          play.representedObject != nil else { return false }
                    return NSApp.sendAction(action,to:play.target,from:play)
                }
            }
        }
        else if CommandLine.arguments.contains("--office-run") {
            prefs.page = .general
            showSettings()
            deskGuard.visibility = { [weak self] hidden,meeting in self?.setAutomaticPause(hidden,meeting:meeting) }
            Task { @MainActor in
                await verifyOffice(prefs,pet:pet,settings:settings!,guarding:deskGuard,toggle:toggleMeeting)
            }
        }
        else if CommandLine.arguments.contains("--reminders-run") {
            prefs.page = .reminders
            showSettings()
            Task { @MainActor in await verifyReminders(pet,settings:settings!) }
        }
        else if CommandLine.arguments.contains("--top-run") { checkPlayground(pet) }
        else if CommandLine.arguments.contains("--studio-run") {
            showSettings()
            Task { @MainActor in
                await verifyStudio(prefs,pet:pet,cats:cats,settings:settings!) { self.menuWillOpen(self.item.menu!) }
            }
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
        let guide=tricks.addItem(withTitle:"怎么逗猫…",action:#selector(showGuide),keyEquivalent:"")
        guide.target=self
        let toys = NSMenu(title:"陪它玩")
        for kind in Lure.allCases {
            let command = toys.addItem(withTitle:kind.name,action:#selector(chooseLure(_:)),keyEquivalent:"")
            command.tag = kind.rawValue
            command.target = self
        }
        toys.addItem(.separator())
        for invitation in Invitation.allCases {
            let command = toys.addItem(withTitle:invitation.name,action:#selector(playTogether(_:)),keyEquivalent:"")
            command.tag = invitation.rawValue
            command.target = self
        }
        toys.addItem(.separator())
        toys.addItem(withTitle:"收起玩具",action:#selector(chooseLure(_:)),keyEquivalent:"").target = self
        let together = tricks.addItem(withTitle:"陪它玩",action:nil,keyEquivalent:"")
        together.submenu = toys
        guests.autoenablesItems = false
        tricks.addItem(withTitle:guests.title,action:nil,keyEquivalent:"").submenu = guests
        tricks.addItem(withTitle:"自定义短剧…",action:nil,keyEquivalent:"").submenu = scripts
        tricks.addItem(.separator())
        tricks.autoenablesItems = false
        for group in Pastime.menu {
            let list: NSMenu
            if group.title.isEmpty { list = tricks }
            else {
                if tricks.items.last?.action == #selector(play(_:)) { tricks.addItem(.separator()) }
                list = NSMenu(title:group.title)
                list.autoenablesItems = false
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
        func group(_ name: String, _ scenes: [TopScenario]) {
            let submenu = NSMenu(title:name)
            submenu.autoenablesItems = false
            playground.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu = submenu
            for scene in scenes {
                let entry = submenu.addItem(withTitle:scene.name,action:#selector(visitTop(_:)),keyEquivalent:"")
                entry.tag = scene.rawValue
                entry.target = self
            }
        }
        for category in TopScenario.groups { group(category.title,category.scenes) }
        menu.addItem(top)
        typingItem=add("下次一起打字","keyboard",#selector(invite))
        recallItem=add("叫回来","hand.wave",#selector(callBack))
        _=add("消息记录","clock.arrow.circlepath",#selector(showHistory))
        focusItem=add("开始专注","timer",#selector(toggleFocus))
        resetFocusItem=add("停止计时","stop.circle",#selector(resetFocus))
        prefs.reminders.focusChanged = { [weak self] in self?.refreshFocus() }
        meetingItem=add("会议隐身","eye.slash",#selector(toggleMeeting))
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

    @objc private func playTogether(_ entry: NSMenuItem) {
        guard let game = Invitation(rawValue:entry.tag) else { return }
        if prefs.options.top.scope == .topOnly { prefs.options.top.scope = .both }
        desktop?.together(game)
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
        guard prefs.canPlay(kind) else { return }
        desktop?.play(kind)
    }
    @objc private func inviteCat(_ entry: NSMenuItem) {
        var guest = prefs.options
        if let id = entry.representedObject as? String, let cat = prefs.customCats[id] {
            guest.activeCustomCat = cat
        } else if let coat = Coat(rawValue:entry.tag) {
            guest.select(coat)
        } else { return }
        desktop?.visit(guest)
    }

    @objc private func inviteCode() {
        if !smoke { NSApp.activate(ignoringOtherApps:true) }
        if invitation == nil {
            invitation = GuestInvitation(contentRect:NSRect(x:0,y:0,width:460,height:240),
                                         styleMask:[.titled,.closable],backing:.buffered,defer:false)
        }
        invitation?.present { [weak self] cat in
            guard let self, !self.paused else { return false }
            var guest = self.prefs.options
            guest.activeCustomCat = cat
            return self.desktop?.visit(guest) == true
        }
    }

    @objc private func endVisit() { desktop?.endVisit() }

    private func refreshGuests() {
        guests.removeAllItems()
        let active = desktop?.guestID
        if active != nil {
            guests.addItem(withTitle:tr("送客"),action:#selector(endVisit),keyEquivalent:"").target = self
            guests.addItem(.separator())
        }
        let fromCode = guests.addItem(withTitle:tr("用分享码邀请…"),action:#selector(inviteCode),keyEquivalent:"")
        fromCode.target = self
        fromCode.tag = -2
        guests.addItem(.separator())
        for entry in cats.items {
            if entry.isSeparatorItem {
                if guests.items.last?.isSeparatorItem == false { guests.addItem(.separator()) }
                continue
            }
            guard entry.state != .on else { continue }
            let item = guests.addItem(withTitle:entry.title,action:#selector(inviteCat(_:)),keyEquivalent:"")
            item.target = self
            item.image = entry.image
            item.tag = entry.tag
            item.representedObject = entry.representedObject
            let identity = (entry.representedObject as? String).map { "custom-"+$0 } ?? "official-"+String(entry.tag)
            item.state = identity == active ? .on : .off
        }
        if guests.items.last?.isSeparatorItem == true { guests.removeItem(at:guests.numberOfItems-1) }
        tricks.items.first(where:{ $0.submenu === guests })?.isEnabled = !paused && prefs.options.top.scope != .topOnly
    }

    @objc private func chooseCat(_ entry:NSMenuItem) {
        if let id = entry.representedObject as? String, let cat = prefs.customCats[id] {
            prefs.options.activeCustomCat = cat
        } else if let coat = Coat(rawValue:entry.tag) {
            prefs.options.select(coat)
        }
    }

    @objc private func editActions() {
        prefs.finishLesson()
        prefs.page = .habits
        showSettings()
        if prefs.actionDraft == nil { prefs.actionDraft = CustomActionDraft() }
    }

    @objc private func playAction(_ item: NSMenuItem) {
        guard !paused, let id = item.representedObject as? String,
              let preset = prefs.reminders.actions.presets.first(where:{ $0.id == id }) else { return }
        prefs.reminders.run(preset.script)
    }

    private var toyCommands: [NSMenuItem] {
        tricks.items.flatMap { $0.submenu?.items ?? [$0] }.filter { $0.action == #selector(play(_:)) }
    }

    private var topCommands: [NSMenuItem] {
        playground.items.compactMap { $0.submenu }.flatMap { $0.items }
    }

    @objc private func showHistory() {
        prefs.finishLesson()
        prefs.page = .reminders
        showSettings()
        prefs.reminders.showingHistory = true
    }

    @objc private func toggleFocus() { prefs.reminders.toggleFocus() }
    @objc private func resetFocus() { prefs.reminders.resetFocus() }

    private func refreshFocus() {
        let center = prefs.reminders
        let idle = center.focus.phase == .idle
        let action = center.focus.phase == .paused ? tr("继续") : tr("暂停")
        focusItem.title = center.focusLabel + (idle ? "" : " · " + action)
        resetFocusItem.isHidden = idle
    }

    func menuWillOpen(_ menu:NSMenu) {
        refreshFocus()
        while cats.numberOfItems > Coat.allCases.count { cats.removeItem(at:cats.numberOfItems-1) }
        for entry in cats.items {
            guard let coat = Coat(rawValue: entry.tag) else { continue }
            entry.title = prefs.names.display(coat,english:Interface.english)
            entry.state = prefs.options.customCatID == nil && coat == prefs.options.coat ? .on : .off
        }
        if !prefs.customCats.cats.isEmpty { cats.addItem(.separator()) }
        for cat in prefs.customCats.cats {
            let entry = cats.addItem(withTitle:cat.name,action:#selector(chooseCat(_:)),keyEquivalent:"")
            entry.target = self
            entry.tag = -1
            entry.representedObject = cat.id
            entry.state = prefs.options.customCatID == cat.id ? .on : .off
            entry.image = prefs.customCats.portrait(cat)?.copy() as? NSImage
            entry.image?.size = NSSize(width:18,height:18)
        }
        refreshGuests()
        for entry in modes.items {
            entry.state = entry.tag == prefs.options.habits.mode.rawValue ? .on : .off
        }
        scripts.removeAllItems()
        scripts.addItem(withTitle:tr("编排短剧…"),action:#selector(editActions),keyEquivalent:"").target = self
        if !prefs.reminders.actions.presets.isEmpty { scripts.addItem(.separator()) }
        for preset in prefs.reminders.actions.presets {
            let item = scripts.addItem(withTitle:preset.name,action:#selector(playAction(_:)),keyEquivalent:"")
            item.target = self
            item.representedObject = preset.id
        }
        tricks.supermenu?.items.first(where:{ $0.submenu === tricks })?.isHidden = paused
        for entry in toyCommands {
            if let kind = Pastime(rawValue:entry.tag) { entry.isEnabled = prefs.canPlay(kind) }
        }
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
        guard menu !== cats && menu !== scripts && menu !== guests else { return }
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

    // 常规模式和仅菜单栏模式共用标准响应链，编辑命令交给当前窗口的第一响应者。
    private func installMainMenu() {
        let menu = NSMenu()
        let app = NSMenu(title:"Mikan")
        menu.addItem(withTitle:"Mikan",action:nil,keyEquivalent:"").submenu = app
        app.addItem(withTitle:tr("蜜柑设置…"),action:#selector(showSettings),keyEquivalent:",").target = self
        app.addItem(.separator())
        app.addItem(withTitle:tr("退出蜜柑"),action:#selector(quit),keyEquivalent:"q").target = self

        let edit = NSMenu(title:tr("编辑"))
        menu.addItem(withTitle:edit.title,action:nil,keyEquivalent:"").submenu = edit
        edit.addItem(withTitle:tr("撤销"),action:NSSelectorFromString("undo:"),keyEquivalent:"z")
        edit.addItem(withTitle:tr("重做"),action:NSSelectorFromString("redo:"),keyEquivalent:"z")
            .keyEquivalentModifierMask = [.command,.shift]
        edit.addItem(.separator())
        edit.addItem(withTitle:tr("剪切"),action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:tr("复制"),action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:tr("粘贴"),action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:tr("全选"),action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        NSApp.mainMenu = menu
    }

    @MainActor private func applyDeskRules(_ rules: DeskRules) {
        let english=rules.language.usesEnglish
        if originalTitles.isEmpty || Interface.english != english {
            Interface.english=english
            installMainMenu()
            settings?.title=tr("蜜柑设置")
            if let menu=item.menu {
                translateMenu(menu)
                updates.refreshStatus()
                menuWillOpen(menu)
            }
            updatePause(paused)
        }
        desktop?.lowPowerCap30 = rules.lowPowerCap30 == true
        if !smoke { prefs.shortcutUnavailable = !deskGuard.configure(rules) }
    }

    @objc private func toggleMeeting() { prefs.meetingManual.toggle() }

    private func setAutomaticPause(_ hidden: Bool, meeting: Bool) {
        guard pause.automatic != hidden || pause.meetingAuto != meeting else { return }
        let previous = paused
        pause.automatic = hidden
        pause.meetingAuto = meeting
        prefs.meetingAuto = meeting
        updatePause(previous)
    }

    @objc private func togglePause() {
        let previous = paused
        pause.manual.toggle()
        updatePause(previous)
    }

    private func updatePause(_ previous: Bool) {
        prefs.paused = paused
        meetingItem.state = pause.meetingManual ? .on : pause.meetingAuto ? .mixed : .off
        meetingItem.title = tr(pause.meetingAuto ? "会议隐身（自动）" : "会议隐身")
        if previous != paused {
            if paused { invitation?.close() }
            desktop?.setPaused(paused)
        }
        pauseItem.title = pause.manual ? tr("继续陪伴") : paused ? tr("免打扰中 · 保持暂停") : tr("暂停陪伴")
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
            let view=SettingsView(prefs:prefs,renderer:renderer) { [weak self] in
                self?.clearNavigationFocus()
            }
            let host=NSHostingView(rootView:view)
            let window=NSWindow(contentRect:NSRect(x:0,y:0,width:708,height:SettingsView.height),
                                styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
            window.title=tr("蜜柑设置")
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent=true
            window.isMovableByWindowBackground=true
            window.isReleasedWhenClosed=false
            host.sizingOptions=[]
            window.contentView=host
            window.setFrame(NSRect(x:0,y:0,width:708,height:SettingsView.height),display:true)
            window.center()
            settings=window
        }
        if smoke { settings?.orderFrontRegardless() }
        else {
            NSApp.activate(ignoringOtherApps:true)
            if settings?.isMiniaturized == true { settings?.deminiaturize(nil) }
            settings?.makeKeyAndOrderFront(nil)
        }
        clearNavigationFocus()
    }

    private func clearNavigationFocus() {
        guard let window = settings, window.attachedSheet == nil,
              let responder = window.firstResponder, responder !== window,
              !(responder is NSText), !(responder is PracticeButton.Button) else { return }
        window.makeFirstResponder(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self,name:Self.reopen,object:nil)
        bridge?.stop()
        deskGuard.stop()
        desktop?.stop()
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }

    #if MIKAN_QA
    private func checkPlayground(_ pet: Desktop) {
        let entries = topCommands.filter { $0.action == #selector(visitTop(_:)) }
        let actions = toyCommands
        guard let menu = item.menu, let pin = playground.items.first, let toggle = pin.action,
              playground.items.count == 4, entries.count == TopScenario.activities.count, actions.map({ $0.tag }) == Pastime.toys.map({ $0.rawValue }),
              NSApp.activationPolicy() == .accessory, NSApp.sendAction(toggle,to:pin.target,from:pin) else { exit(13) }
        menuWillOpen(menu)
        guard pin.state == .on, pet.options.top.scope == .topOnly, pet.passesClicks else { exit(14) }
        showSettings()
        prefs.page = .habits
        prefs.demo = .knead
        prefs.page = .playground
        guard prefs.topPreview == .knead else { exit(71) }
        prefs.topPreview = .belly
        prefs.page = .habits
        guard prefs.demo == .belly else { exit(72) }
        prefs.page = .playground
        let scenes = TopScenario.activities
        let interval = 2.1
        var delay = 0.25
        prefs.options.top.avoidance = .none
        prefs.options.top.hideInFullscreen = false
        for (i,scene) in scenes.enumerated() {
            DispatchQueue.main.asyncAfter(deadline:.now() + delay) {
                let entry = entries[i]
                self.prefs.topPreview = scene
                self.prefs.options.top.sizeMode = scene == .topWash ? .cozy : scene == .butterfly ? .keepSize : .fitNotch
                // 跨越或穿过刘海时，当前帧是过渡动作，点名的场景仍应精确匹配。
                guard entry.tag == scene.rawValue, entry.isEnabled, let action = entry.action,
                      NSApp.sendAction(action,to:entry.target,from:entry), pet.passesClicks,
                      pet.topScene == scene else {
                    print("top menu failed",entry.title,entry.isEnabled,pet.topScene as Any,pet.topScenario as Any,pet.diagnostics)
                    exit(15)
                }
                print("top menu",entry.title,"scene",pet.topScene as Any,"phase",pet.topScenario as Any,pet.diagnostics)
                let sample: Double
                switch scene {
                case .butterfly: sample = 2.57
                case .boxHide, .belly, .birdWatch, .flutter: sample = 1.85
                case .topSleep, .drink: sample = 1.6
                case .chase, .beg, .pray, .sploot, .startle, .yawn: sample = 1.08
                default: sample = 0.86
                }
                DispatchQueue.main.asyncAfter(deadline:.now()+sample) {
                    let mode = pet.options.top.sizeMode
                    if mode == .keepSize && pet.topSize != pet.options.size { exit(20) }
                    if mode == .cozy && !(54...pet.options.size).contains(pet.topSize) { exit(21) }
                    print("top size",mode,pet.topSize)
                    self.snapshot("top-\(i)")
                }
            }
            delay += [.butterfly,.boxHide,.topSleep,.belly,.drink].contains(scene) ? 3.6 : interval
        }
        let finish = delay
        DispatchQueue.main.asyncAfter(deadline:.now()+finish) {
            // 用「逗一逗」入口点名，不能打断仅顶部模式或把猫送回桌面。
            guard let knead = self.toyCommands.first(where:{ $0.tag == Pastime.knead.rawValue }),
                  knead.isEnabled, let action = knead.action,
                  NSApp.sendAction(action,to:knead.target,from:knead),
                  pet.topScenario == .knead, pet.options.top.scope == .topOnly else { exit(70) }
            self.prefs.perform?(.belly)
            guard pet.topScenario == .belly, self.prefs.playsOnTop, !self.prefs.canPlay(.perch) else { exit(73) }
            self.callBack()
            self.menuWillOpen(menu)
            guard pin.state == .off, pet.options.top.scope == .both, pet.topScenario == nil,
                  pet.framesSubmitted > 20 else { exit(16) }
            self.prefs.options.top = TopPlayOptions(freeRoam:false,notchZone:false,trayZone:false)
            self.menuWillOpen(menu)
            guard entries.allSatisfy({ !$0.isEnabled }) else { exit(17) }
            self.prefs.topPreview = .notchPeek
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+finish+0.65) { self.snapshot("top-disabled") }
        DispatchQueue.main.asyncAfter(deadline:.now()+finish+1.4) {
            print("verified top controls, click-through, recall and disabled zones")
            NSApp.terminate(nil)
        }
    }

    @MainActor private func checkInputs(_ pet: Desktop) {
        pet.beginInputCheck()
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
                self.prefs.page = .playground
            } else if CommandLine.arguments.contains("--office") {
                self.prefs.page = .general
            } else if CommandLine.arguments.contains("--habits") {
                self.prefs.page = .habits
            } else {
                self.prefs.page = .motion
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
                if self.prefs.page == .habits { verifyPractice(in:settings) }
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
