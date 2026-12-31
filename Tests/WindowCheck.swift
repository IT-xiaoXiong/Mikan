import AppKit
import Metal
import ScreenCaptureKit

// QA-only, compiled out of the desktop app. Only the test process's specified windows are eligible.
@available(macOS 14.4, *)
func captureOurWindows(_ windows: [Int:String]) {
    Task { @MainActor in
        do { try await captureFrames(windows) }
        catch { print("Window check",error) }
    }
}

// 系统偶尔会在窗口刚切换时拒绝启动截图流。只为这个错误重试，耗尽后保留原始失败。
@available(macOS 14.4, *)
@MainActor private func captureLayer(_ filter: SCContentFilter, _ configuration: SCStreamConfiguration) async throws -> CGImage {
    for attempt in 1...3 {
        do { return try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:configuration) }
        catch let error as NSError where error.domain == "com.apple.ScreenCaptureKit.SCStreamErrorDomain" &&
            error.code == -3811 && attempt < 3 {
            print("retry ScreenCaptureKit",attempt,error.code)
            try await Task.sleep(for:.milliseconds(350))
        }
    }
    throw RenderError.buffer
}

@available(macOS 14.4, *)
@MainActor private func captureFrames(_ windows: [Int:String], cropAround center: V2? = nil,
                                      screenFrame: CGRect = .zero) async throws {
    var captured = 0
    let content = try await SCShareableContent.currentProcess
    for w in content.windows {
        guard let name=windows[Int(w.windowID)], w.owningApplication?.processID == getpid() else { continue }
        let filter=SCContentFilter(desktopIndependentWindow:w)
        let configuration=SCStreamConfiguration()
        configuration.width=Int(w.frame.width*2)
        configuration.height=Int(w.frame.height*2)
        configuration.showsCursor=false
        configuration.ignoreShadowsSingleWindow=true
        let rep: NSBitmapImageRep
        if let sheet = NSApp.window(withWindowNumber:Int(w.windowID)), sheet.sheetParent != nil,
           let view = sheet.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
            // Sheet 没有独立 Metal 图层，直接取自己的内容视图，避免窗口合并时流启动失败。
            view.cacheDisplay(in:view.bounds,to:bitmap)
            guard let context = NSGraphicsContext(bitmapImageRep:bitmap) else { throw RenderError.buffer }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            view.effectiveAppearance.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                view.bounds.fill(using:.destinationOver)
            }
            NSGraphicsContext.restoreGraphicsState()
            rep = bitmap
        } else {
            let shot = try await captureLayer(filter,configuration)
            if let center {
                // 猫咪窗口覆盖整屏，只导出当前猫和贴纸所在的区域。
                let region = CGRect(x:2*(CGFloat(center.x)-screenFrame.minX)-360,
                                    y:2*(screenFrame.maxY-CGFloat(center.y))-280,width:720,height:560)
                guard let cropped = shot.cropping(to:region.integral) else { throw RenderError.buffer }
                rep = NSBitmapImageRep(cgImage:cropped)
            } else { rep = NSBitmapImageRep(cgImage:shot) }
        }
        let path=URL(fileURLWithPath:".build/\(name).png")
        guard let bytes = rep.representation(using:.png,properties:[:]) else { throw RenderError.buffer }
        try bytes.write(to:path)
        captured += 1
        print("sampled",name,rep.pixelsWide,rep.pixelsHigh)
    }
    if captured != windows.count { throw RenderError.buffer }
}

@MainActor
func verifyLinks(_ prefs: Preferences, open: (URL) -> Void) {
    let center = prefs.reminders
    let notify = URL(string:"mikan://notify?title=QA&text=hello&source=Cursor&id=qa-link")!
    open(notify)
    guard center.queue.active == nil else { exit(87) }
    center.enabled = true
    open(notify)
    guard center.queue.active?.id == "qa-link" else { exit(88) }
    center.dismiss("qa-link")
    open(URL(string:"mikan://status?state=waitingApproval&source=QA&callback=cursor%3A%2F%2Fsession")!)
    guard center.queue.active?.callbackURL?.scheme == "cursor", center.queue.active?.sticky == true else { exit(89) }
    open(URL(string:"mikan://status?state=idle&source=QA")!)
    let cat = CustomCatRecipe(name:"橘子",pattern:.tabby,hat:.orange)
    let code = try! RecipeShareCode.encode(cat)
    open(URL(string:"mikan://import-cat?code=" + code)!)
    guard let studio = prefs.customCats.studio, studio.window?.isVisible == true,
          studio.draft.cat.name == cat.name, studio.draft.cat.hat == .orange, center.queue.active == nil else { exit(90) }
    studio.close()
    let native = String(decoding:try! JSONEncoder().encode(cat),as:UTF8.self)
    let draft = try! prefs.customCats.importDraft(from:native)
    guard draft.id != cat.id, draft.pattern == cat.pattern, draft.fur == cat.fur, draft.hat == cat.hat else { exit(91) }
    print("verified URL dispatch, opt-in, approval link, share code preview and native recipe import")
}

// Python 回环测试使用一次性目录控制 QA 实例，不读取用户的 Token，也不注册额外的网络路由。
@MainActor
func verifyBridge(_ prefs: Preferences, settings: NSWindow, directory: URL, bridge: AgentBridge, cleanup: @escaping () -> Void) {
    let center = prefs.reminders
    let files = FileManager.default
    let deadline = Date().addingTimeInterval(60)
    let approval = directory.appendingPathComponent("approval-visible")
    let parallel = directory.appendingPathComponent("task-visible")
    var sampled = false
    Task { @MainActor in
        do {
            while Date() < deadline {
                try await Task.sleep(nanoseconds:150_000_000)
                if files.fileExists(atPath:directory.appendingPathComponent("stop").path) {
                    guard sampled, prefs.customCats.cats.isEmpty else { exit(86) }
                    cleanup()
                    NSApp.terminate(nil)
                    return
                }
                for name in ["rotate","disable","enable"] {
                    let file = directory.appendingPathComponent(name)
                    guard files.fileExists(atPath:file.path) else { continue }
                    try? files.removeItem(at:file)
                    if name == "rotate" { try bridge.rotateForQA() }
                    else { center.enabled = name == "enable" }
                }
                if let card = center.queue.active, card.cardKind == .approval, card.source == "Claude",
                   card.body.contains("Edit"), center.panel.isVisible {
                    if !files.fileExists(atPath:approval.path) { try Data().write(to:approval) }
                } else if files.fileExists(atPath:approval.path) {
                    try files.removeItem(at:approval)
                }
                if let card = center.queue.active, card.cardKind == .approval, card.id == "status@review-2/Codex",
                   card.source == "Codex · review-2", card.body == "Check", center.panel.isVisible {
                    if !files.fileExists(atPath:parallel.path) { try Data().write(to:parallel) }
                } else if files.fileExists(atPath:parallel.path) {
                    try files.removeItem(at:parallel)
                }
                if !sampled, center.ready, let window = prefs.customCats.studio?.window, window.isVisible {
                    do {
                        if #available(macOS 14.4, *) {
                            // 等工坊完成首帧提交，截取成功之后才通知客户端继续。
                            try await Task.sleep(nanoseconds:850_000_000)
                            try await captureFrames([window.windowNumber:"reminders-preview",
                                                     settings.windowNumber:"reminders-enabled"])
                        }
                        try Data("preview".utf8).write(to:directory.appendingPathComponent("preview"))
                        sampled = true
                    } catch {
                        print("Bridge QA",error)
                        cleanup()
                        exit(92)
                    }
                }
            }
        } catch {
            print("Bridge QA",error)
            cleanup()
            exit(92)
        }
        print("Bridge QA timed out")
        cleanup()
        exit(93)
    }
}

// 只检查本进程的独立气泡、设置和透明猫咪窗口。
@MainActor
private func clickWindow(_ window: NSWindow, x: CGFloat, y: CGFloat) {
    for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
        let event = NSEvent.mouseEvent(with:type,location:NSPoint(x:x,y:y),modifierFlags:[],
            timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,
            eventNumber:1,clickCount:1,pressure:1)!
        NSApp.postEvent(event,atStart:false)
    }
}

// Compare only synthetic render targets. A blink opens the eye on one
// side, even for a coat normally drawn by the lighter composite pipeline.
private func verifyEyeOpening(_ renderer: Renderer) throws {
    let side = 320
    guard let target = renderer.texture(side,shared:true), let scratch = renderer.scratch() else { throw RenderError.buffer }
    func draw(_ peek: Float, _ options: Options) throws -> [UInt8] {
        var pose = Pose()
        pose.yaw = 0
        pose.sit = 1
        pose.slowBlink = 1
        pose.expression.peek = peek
        guard let command = renderer.encode(pose,options:options,scratch:scratch,target:target) else { throw RenderError.buffer }
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { throw error }
        var data = [UInt8](repeating:0,count:side*side*4)
        data.withUnsafeMutableBytes {
            target.getBytes($0.baseAddress!,bytesPerRow:side*4,from:MTLRegionMake2D(0,0,side,side),mipmapLevel:0)
        }
        return data
    }
    for coat in [0,Coat.lihua.rawValue] {
        let options = Options(coatIndex:coat)
        let before = try draw(0,options)
        var sides = Set<Int>()
        for peek: Float in [-0.54,0.54] {
            let after = try draw(peek,options)
            var changed = [0,0]
            for index in stride(from:0,to:after.count,by:4) {
                let delta = (0..<3).reduce(0) { $0+abs(Int(before[index+$1])-Int(after[index+$1])) }
                if delta > 60 { changed[index/4%side < side/2 ? 0 : 1] += 1 }
            }
            guard max(changed[0],changed[1]) > 18, min(changed[0],changed[1]) == 0 else {
                print("unexpected blink",coat,peek,changed)
                exit(132)
            }
            sides.insert(changed[0] == 0 ? 1 : 0)
        }
        guard sides.count == 2 else { exit(133) }
    }
    print("PASS separate left and right eyelid motion on both Metal pipelines")
}

@MainActor
func verifyVisit(_ prefs: Preferences, pet: Desktop, guests: NSMenu, refresh: () -> Void) async {
    let store = prefs.customCats
    let resident = pet.options
    try! verifyEyeOpening(store.renderer)
    let guest = try! store.importDraft(from:RecipeShareCode.encode(CustomCatRecipe(name:"金豆",pattern:.tabby,hat:.orange)))
    try! store.save(guest)
    // Adopting through Cat Studio normally selects the saved cat. Re-select
    // the resident so the stored friend, not the resident, is a menu choice.
    prefs.options = resident
    refresh()
    func choose(_ entry: NSMenuItem) {
        guard let selector = entry.action, NSApp.sendAction(selector,to:entry.target,from:entry) else { exit(114) }
    }
    guard !guests.items.contains(where:{ $0.tag == resident.coatIndex && !$0.isSeparatorItem && $0.representedObject == nil }),
          let custom = guests.items.first(where:{ ($0.representedObject as? String) == guest.id }) else { exit(115) }
    choose(custom)
    for _ in 0..<50 where !pet.qaGuestPresented { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaGuestPresented, pet.guestID == "custom-"+guest.id, pet.passesClicks,
          pet.options == resident, store.cats == [guest] else { exit(116) }
    refresh()
    guard let stop = guests.items.first, stop.title == tr("送客") else { exit(117) }
    choose(stop)
    guard pet.guestID == nil, !pet.qaHasVisitorWindow, pet.options == resident else { exit(118) }
    refresh()
    guard let official = guests.items.first(where:{ $0.tag == Coat.ginkgo.rawValue }) else { exit(119) }
    choose(official)
    for _ in 0..<50 where !pet.qaGuestPresented { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaGuestPresented else { exit(120) }
    pet.setPaused(true)
    guard !pet.qaHasVisitorWindow, !pet.qaVisible, pet.guestID == nil else { exit(121) }
    pet.setPaused(false)
    guard pet.qaVisible && !pet.qaHasVisitorWindow && pet.options == resident else { exit(122) }
    refresh()
    guard let fromCode = guests.items.first(where:{ $0.tag == -2 }) else { exit(123) }
    choose(fromCode)
    try? await Task.sleep(nanoseconds:300_000_000)
    guard let prompt = NSApp.windows.compactMap({ $0 as? GuestInvitation }).first,
          prompt.isVisible, let editor = prompt.firstResponder as? PlainTextEditor.Editor,
          editor.string.isEmpty, !prompt.submit("MIKAN1-damaged"), !prompt.submit("{\"name\":\"Test\"}"),
          prompt.isVisible, pet.guestID == nil else { exit(124) }
    var friend = guest
    friend.whiteChin = !guest.socks
    let code = try! RecipeShareCode.encode(friend)
    editor.insertText(code,replacementRange:NSRange(location:0,length:0))
    guard code.hasPrefix("MIKAN2-"), prompt.submit(editor.string), !prompt.isVisible else { exit(125) }
    for _ in 0..<50 where !pet.qaGuestPresented { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaGuestPresented, pet.guestID != "custom-"+guest.id, pet.options == resident,
          store.cats == [guest], prompt.contentView == nil else { exit(126) }
    pet.endVisit()

    prefs.options.workmateMode = .partner
    pet.together(.pass)
    for _ in 0..<50 where (pet.qaProp?.reveal ?? 0) < 0.88 { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaProp?.kind == .yarn else { exit(128) }
    func update(_ state: AgentState) {
        prefs.reminders.update(AgentPresence(state:state,source:"QA",ttl:60,taskID:"pair"),message:nil)
    }
    update(.working)
    for _ in 0..<75 where pet.qaWorkPanel.reveal < 0.91 { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaWorkPanel.reveal > 0.9, let parked = pet.qaParkedToy, parked.kind == .yarn,
          let screen = NSScreen.main?.visibleFrame else { exit(129) }
    // An idle pointer may already be resting on the toy. Probe both positions
    // deliberately, including visibility on the actual secondary layer.
    let x = CGFloat(parked.position.x)
    let y = CGFloat(parked.position.y)
    pet.testPointer = NSPoint(x:x,y:y)
    for _ in 0..<40 where pet.qaParkedToy?.opacity != 0 || pet.qaToyPresented {
        try? await Task.sleep(nanoseconds:40_000_000)
    }
    guard pet.qaParkedToy?.opacity == 0, !pet.qaToyPresented else { exit(134) }
    let away = (x < screen.midX ? screen.maxX : screen.minX) + (x < screen.midX ? -64 : 64)
    pet.testPointer = NSPoint(x:away,y:screen.midY)
    for _ in 0..<40 where (pet.qaParkedToy?.opacity ?? 0) < 0.48 || !pet.qaToyPresented {
        try? await Task.sleep(nanoseconds:40_000_000)
    }
    guard pet.qaToyPresented, (pet.qaParkedToy?.opacity ?? 0) >= 0.48,
          pet.qaParkedToy?.position == parked.position else { exit(135) }
    print("PASS the toy layer clears the pointer and restores the same parked ball")
    update(.error)
    for _ in 0..<75 where !pet.qaPairPresented { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaPairPresented, pet.qaProp?.kind == .bug, pet.qaParkedToy?.kind == .yarn else { exit(130) }
    update(.idle)
    for _ in 0..<75 where pet.qaProp?.kind != .yarn { try? await Task.sleep(nanoseconds:80_000_000) }
    guard pet.qaProp?.kind == .yarn, pet.qaParkedToy == nil else { exit(131) }
    pet.lure(nil)
    for _ in 0..<25 where pet.qaProp != nil || pet.qaAnyPropPresented { try? await Task.sleep(nanoseconds:40_000_000) }
    guard pet.qaProp == nil, pet.qaParkedToy == nil, !pet.qaAnyPropPresented else { exit(136) }
    print("PASS put toys away retires the resumed game and its layer")
    pet.recall()
    prefs.options = resident
    print("PASS parked toy, live work display, two presented props after error and single yarn on return")

    let suite = "local.mikan.visits.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName:suite)!
    let isolated = CustomCatStore(renderer:store.renderer,defaults:defaults)
    try! isolated.save(guest)
    let guestKey = LifeNote.storageKey("custom-"+guest.id)
    let residentKey = LifeNote.storageKey(resident.appearanceIdentity)
    defaults.set(123,forKey:guestKey)
    defaults.set(456,forKey:residentKey)
    try! isolated.delete(guest.id)
    let removed = defaults.object(forKey:guestKey) == nil && defaults.integer(forKey:residentKey) == 456
    defaults.removePersistentDomain(forName:suite)
    guard removed else { exit(127) }
    print("PASS official, saved and one-off code visits, secondary Metal presentation, click-through, exit, pause and per-cat deletion")
    NSApp.terminate(nil)
}

@available(macOS 14.4, *)
@MainActor private func verifyCustomSize(_ prefs: Preferences, pet: Desktop, window: NSWindow, language: String) async throws {
    let desktop = prefs.options.size
    let suffix = language == "zh" ? "" : "-en"
    pet.testPointer = NSPoint(x:420,y:280)
    prefs.options.top.scope = .topOnly
    prefs.options.top.avoidance = .none
    prefs.options.top.hideInFullscreen = false
    prefs.topPreview = .notchPeek
    pet.triggerTop(.loaf)
    try await Task.sleep(for:.milliseconds(350))
    clickWindow(window,x:600,y:440)
    try await Task.sleep(for:.milliseconds(900))
    try await captureFrames([window.windowNumber:"top-custom-default\(suffix)"])
    guard prefs.options.top.sizeMode == .custom, prefs.options.top.customSize == 64, pet.topSize == 64 else {
        print("Missing custom size picker",prefs.options.top.sizeMode,pet.topSize); exit(196)
    }
    // 与用户操作相同，按下滑块、拖动、松开。只投递到 QA 进程的设置窗口。
    for (kind,x) in [(NSEvent.EventType.leftMouseDown,447),(.leftMouseDragged,496),(.leftMouseDragged,558),(.leftMouseUp,558)] {
        let event = NSEvent.mouseEvent(with:kind,location:NSPoint(x:x,y:415),modifierFlags:[],
            timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,
            eventNumber:1,clickCount:1,pressure:1)!
        NSApp.postEvent(event,atStart:false)
    }
    try await Task.sleep(for:.milliseconds(650))
    let dragged = prefs.options.top.customSize
    print("Custom top slider",dragged,"pet",pet.topSize,"desktop",prefs.options.size)
    guard dragged > 64, dragged.truncatingRemainder(dividingBy:2) == 0, pet.topSize == dragged, prefs.options.size == desktop,
          window.frame.height == 592 else { exit(197) }
    try await captureFrames([window.windowNumber:"top-custom-peek\(suffix)"])
    prefs.topPreview = .loaf
    try await Task.sleep(for:.seconds(1.5))
    try await captureFrames([window.windowNumber:"top-custom-size\(suffix)",pet.windowNumber:"top-custom-live\(suffix)"])
    for size: Float in [32,64,120,184] {
        prefs.options.top.customSize = size
        try await Task.sleep(for:.milliseconds(400))
        guard pet.topSize == size, pet.topScene != nil, pet.passesClicks, prefs.options.size == desktop else { exit(198) }
        try await captureFrames([window.windowNumber:"top-custom-\(Int(size))\(suffix)"])
    }
    print("Verified independent top size, live drag and unchanged desktop")
}

// Click the actual SwiftUI controls in our own QA window, including both
// directions of each sibling link. Never send a system-wide mouse event.
@MainActor
func verifyNavigation(_ prefs: Preferences, pet: Desktop, settings: NSWindow) async {
    settings.makeKey()
    let language = Interface.english ? "en" : "zh"
    let original = prefs.options
    let targets: [(CGFloat,CGFloat,SettingsPage)] = [
        (0,0,.appearance), (456,548,.motion), (635,508,.habits),
        (546,548,.playground), (456,548,.habits), (635,508,.motion),
        (635,548,.general), (635,508,.reminders), (370,548,.appearance),
        (635,548,.reminders), (635,508,.general), (456,548,.motion)
    ]
    do {
        var seen = Set<SettingsPage>()
        for (x,y,page) in targets {
            if x > 0 { clickWindow(settings,x:x,y:y) }
            try await Task.sleep(nanoseconds:x == 0 ? 1_600_000_000 : 380_000_000)
            guard prefs.page == page, prefs.options == original,
                  settings.frame.size == NSSize(width:708,height:SettingsView.height) else {
                print("Unexpected navigation",x,y,"wanted",page,"found",prefs.page)
                exit(141)
            }
            if page == .playground {
                guard !(settings.firstResponder is PracticeButton.Button) else { exit(144) }
                print("playground selected after key practice, responder",String(describing:settings.firstResponder.map { type(of:$0) }))
            }
            if seen.insert(page).inserted {
                if page == .habits {
                    try await Task.sleep(nanoseconds:1_100_000_000)
                    verifyPractice(in:settings)
                }
                if #available(macOS 14.4, *) {
                    try await captureFrames([settings.windowNumber:"navigation-\(language)-\(page)"])
                    if page == .playground {
                        for filter in TopActivityFilter.allCases {
                            prefs.options.top = TopPlayOptions(freeRoam:filter == .all || filter == .dailyOnly,
                                                               trayZone:filter == .all || filter == .dailyOnly)
                            prefs.options.top.activityFilter = filter
                            try await Task.sleep(for:.milliseconds(240))
                            try await captureFrames([settings.windowNumber:"filter-\(language)-\(filter)"])
                        }
                        prefs.options = original
                        try await verifyCustomSize(prefs,pet:pet,window:settings,language:language)
                        prefs.options = original
                        print("Verified four activity filters, edge-only puff and sitting still")
                    }
                }
            }
        }
        guard seen == Set(SettingsPage.allCases), SettingsSection.allCases.count == 4 else { exit(142) }
        print("Verified four sections, all pages, return selection and unchanged preferences",language)
        NSApp.terminate(nil)
    } catch { print("Settings navigation failed",error); exit(143) }
}

@MainActor
func verifyCustomActions(_ prefs: Preferences, pet: Desktop, settings: NSWindow, playFromMenu: () -> Bool) async {
    let language = Interface.english ? "en" : "zh"
    let suite = "local.mikan.skits.test." + UUID().uuidString
    let defaults = UserDefaults(suiteName:suite)!
    let board = NSPasteboard.withUniqueName()
    defer { defaults.removePersistentDomain(forName:suite); board.releaseGlobally() }
    do {
        try await Task.sleep(for:.seconds(1.2))
        guard let draft = prefs.actionDraft, let sheet = settings.attachedSheet,
              prefs.page == .habits, pet.passesClicks else { exit(153) }
        // 与提醒回归一样，用固定的测试指针，避免真实鼠标经过猫咪时中断试演。
        guard let screen = settings.screen else { exit(172) }
        pet.testPointer = NSPoint(x:screen.visibleFrame.midX-180,y:screen.visibleFrame.midY)
        prefs.options.top.scope = .desktopOnly
        let store = prefs.reminders.actions
        let initial = try draft.preset()
        let block = CustomActionDraft.Block(step:.wait(seconds:1))
        draft.blocks.append(block)
        draft.move(block.id,by:-1)
        guard draft.blocks[draft.blocks.count-2].id == block.id else { exit(154) }
        draft.blocks.removeAll { $0.id == block.id }
        draft.save(to:store)
        guard let saved = store.presets.first, initial.script == saved.script, !draft.failed else { exit(155) }
        let isolated = CustomActionStore(defaults:defaults)
        try isolated.save(saved)
        for _ in 1..<CustomActionStore.limit { try isolated.save(CustomActionPreset(name:saved.name,script:saved.script)) }
        do { try isolated.save(CustomActionPreset(name:saved.name,script:saved.script)); exit(156) } catch CustomActionStore.Failure.full {}
        try isolated.save(saved)
        let reopened = CustomActionStore(defaults:defaults)
        guard reopened.presets == isolated.presets && reopened.presets.count == 24 else { exit(157) }
        try reopened.delete(saved.id)
        guard CustomActionStore(defaults:defaults).presets.count == 23 else { exit(158) }
        print("Verified skit creation, reorder, deletion, persistence, full library and editing at capacity")
        func capture(_ label: String, withCat: Bool = false) async throws {
            try await Task.sleep(for:.milliseconds(400))
            if #available(macOS 14.4, *) {
                var windows = [sheet.windowNumber:"skit-\(language)-\(label)"]
                if withCat { windows[pet.windowNumber] = "skit-\(language)-\(label)-cat" }
                try await captureFrames(windows)
            }
        }
        try await capture("create")
        draft.preview(on:prefs.reminders)
        try await capture("preview",withCat:true)
        guard pet.qaScriptStep != nil, pet.topScene == nil else { exit(159) }
        // 系统可能追加听写、表情等菜单项，仅核对应用注册的命令和响应链。
        let commands = ["undo:":"z","redo:":"z","cut:":"x","copy:":"c","paste:":"v","selectAll:":"a"]
        guard let main = NSApp.mainMenu, let edit = main.items.first(where:{ $0.title == tr("编辑") })?.submenu,
              commands.allSatisfy({ action,key in
                  edit.items.contains { $0.action == NSSelectorFromString(action) && $0.target == nil &&
                      $0.keyEquivalent.lowercased() == key &&
                      $0.keyEquivalentModifierMask == (action == "redo:" ? [.command,.shift] : .command) }
              }), main.items.first?.submenu?.items.contains(where:{ $0.keyEquivalent == "q" }) == true else {
            for menu in NSApp.mainMenu?.items ?? [] {
                print("Menu",menu.title)
                for item in menu.submenu?.items ?? [] {
                    print(item.title,item.keyEquivalent,item.keyEquivalentModifierMask.rawValue,item.action as Any,item.target as Any)
                }
            }
            exit(188)
        }
        // 只向自己的 Sheet 发送真实编辑按键，命令使用私有粘贴板。
        func importText(_ value: String, label: String, checkCancel: Bool = false) async throws {
            sheet.makeKey()
            clickWindow(sheet,x:180,y:70)
            try await Task.sleep(for:.milliseconds(600))
            guard let dialog = sheet.attachedSheet, let editor = dialog.firstResponder as? PlainTextEditor.Editor,
                  editor.isEditable, editor.string.isEmpty,
                  editor.responds(to:#selector(NSTextView.pasteAsPlainText(_:))) else {
                print("Import window or editor missing",sheet.attachedSheet as Any,sheet.attachedSheet?.firstResponder as Any)
                exit(178)
            }
            if checkCancel, #available(macOS 14.4, *) {
                try await captureFrames([dialog.windowNumber:"skit-\(language)-import-empty"])
            }
            dialog.makeKey()
            guard !editor.isAutomaticQuoteSubstitutionEnabled, !editor.isAutomaticDashSubstitutionEnabled,
                  !editor.isAutomaticSpellingCorrectionEnabled, editor.allowsUndo else { exit(187) }
            editor.editingPasteboard = board
            func press(_ key: String, _ code: UInt16, shift: Bool = false) async throws {
                let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:shift ? [.command,.shift] : .command,
                    timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:dialog.windowNumber,context:nil,
                    characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:code)!
                guard dialog.firstResponder === editor, editor.performKeyEquivalent(with:event) else { exit(189) }
                try await Task.sleep(for:.milliseconds(70))
            }
            board.clearContents()
            board.setString(value,forType:.string)
            try await press("v",9)
            guard editor.string == value else { exit(179) }
            try await press("a",0)
            guard editor.selectedRange() == NSRange(location:0,length:value.utf16.count) else { exit(190) }
            board.clearContents()
            try await press("c",8)
            guard board.string(forType:.string) == value else { exit(191) }
            board.clearContents()
            try await press("x",7)
            guard editor.string.isEmpty, board.string(forType:.string) == value else { exit(192) }
            try await press("z",6)
            guard editor.string == value else { exit(193) }
            try await press("Z",6,shift:true)
            guard editor.string.isEmpty else { exit(194) }
            try await press("z",6)
            guard editor.string == value else { exit(195) }
            print("Verified Cmd-V/A/C/X/Z, Shift-Cmd-Z and final undo",label)
            if !checkCancel, #available(macOS 14.4, *) {
                try await captureFrames([dialog.windowNumber:"skit-\(language)-import-\(label)"])
            }
            clickWindow(dialog,x:dialog.frame.width-57,y:36)
            if checkCancel {
                try await Task.sleep(for:.milliseconds(550))
                guard sheet.attachedSheet === dialog, draft.editingID == saved.id,
                      try draft.preset() == saved else { exit(180) }
                if #available(macOS 14.4, *) {
                    try await captureFrames([dialog.windowNumber:"skit-\(language)-import-error"])
                }
                clickWindow(dialog,x:dialog.frame.width-(Interface.english ? 158 : 130),y:36)
            }
            for _ in 0..<40 {
                if sheet.attachedSheet == nil { break }
                try await Task.sleep(for:.milliseconds(50))
            }
            guard sheet.attachedSheet == nil else { print("Import still open",label); exit(181) }
        }
        try await importText(#"{"steps":[{"op":"exec"}]}"#,label:"error",checkCancel:true)
        guard try draft.preset() == saved else { exit(182) }
        draft.copy(to:board,prompt:false)
        try await capture("share")
        let code = try saved.shareCode()
        try await importText("✨ \(code)",label:"code")
        guard !draft.failed, draft.editingID == nil, try draft.preset().script == saved.script else { exit(161) }
        try await capture("import")
        draft.copy(to:board,prompt:true)
        let prompt = CustomActionPreset.aiActionPromptTemplate(english:Interface.english)
        guard let json = prompt.split(separator:"\n").last else { exit(162) }
        let intro = Interface.english ? "Here is your skit." : "为你编了一段短剧。"
        try await importText("\(intro)\n```json\n\(json)\n```",label:"json")
        guard !draft.failed, draft.blocks.count == 5, store.presets.count == 1 else { exit(163) }
        try await capture("ai")
        // 新姿态和道具通过真实草稿、分享码与当前桌面实例试演。
        prefs.options.size = 160
        let steps: [ScriptStep] = [
            .pose(kind:"console",duration:2),.prop(kind:"butterfly",duration:1.6),
            .pose(kind:"belly",duration:2),.prop(kind:"yarn",duration:1.6),
            .prop(kind:"bird",duration:1.6),.prop(kind:"water",duration:1.6),
            .prop(kind:"fish",duration:1.6),.prop(kind:"box",duration:1.6),.prop(kind:"heart",duration:1.6),
            .say(text:Interface.english ? "A little break?" : "一起歇一歇吧！",duration:2.2),.wait(seconds:1.8)
        ]
        let expanded = try CustomActionPreset(name:Interface.english ? "Play break" : "工间小剧场",script:ActionScript(steps:steps))
        try await importText(expanded.shareCode(),label:"catalog")
        guard !draft.failed, try draft.preset().script == expanded.script else { exit(173) }
        try await capture("catalog")
        draft.preview(on:prefs.reminders)
        var maxMouth: Float = 0, maxPaw: Float = 0
        for step in steps {
            for _ in 0..<120 {
                if pet.qaScriptStep == step {
                    if case .say = step { maxMouth = max(maxMouth,pet.qaPose.mouthOpen) }
                    if case .prop("yarn",_) = step { maxPaw = max(maxPaw,pet.qaPose.left,pet.qaPose.right) }
                }
                if pet.qaScriptStep == step && pet.qaScriptElapsed >= 0.88 { break }
                try await Task.sleep(for:.milliseconds(50))
            }
            guard pet.qaScriptStep == step, pet.qaScriptElapsed >= 0.88 else {
                print("Missing script step",step,pet.qaScriptStep as Any); exit(174)
            }
            let key: String
            switch step {
            case let .pose(kind,_):
                key = kind
                guard pet.qaProp == nil, kind != "console" || pet.qaWorkPanel.reveal > 0.9 else { exit(175) }
            case let .prop(kind,_):
                key = kind
                guard let actor = pet.qaProp, actor.kind == ScriptPropSpec.byKey[key]?.kind, actor.reveal > 0.9 else { exit(176) }
            case .say:
                key = "say"
                guard maxMouth > 0.45, pet.qaPose.happy > 0.35, prefs.reminders.panel.isVisible else { exit(183) }
            case .wait: key = "wait"
            case .move: exit(177)
            }
            // 先验证追踪，截图与收势采样独立进行，避免截图服务的重试耗尽剩余动作时间。
            if key == "butterfly" {
                guard pet.qaPose.interest > 0.5, abs(pet.qaPose.look) > 0.25 else { exit(184) }
            }
            let snapshot = Task { @MainActor in
                if #available(macOS 14.4, *) {
                    let name = "skit-\(language)-\(key)"
                    if key == "say" {
                        try await captureBubblePair(pet,screen:screen,name:name)
                    } else {
                        try await captureFrames([pet.windowNumber:name],cropAround:pet.qaCenter,screenFrame:screen.frame)
                    }
                }
            }
            if key == "butterfly" {
                for _ in 0..<100 {
                    if pet.qaScriptStep != step || pet.qaScriptElapsed >= step.duration-0.10 { break }
                    try await Task.sleep(for:.milliseconds(10))
                }
                guard pet.qaScriptStep == step, let reveal = pet.qaProp?.reveal, reveal > 0, reveal < 0.65 else { exit(185) }
                print("Butterfly release",reveal)
            }
            try await snapshot.value
        }
        guard maxPaw > 0.48 else { exit(186) }
        print("Verified prop tracking and release, yarn tap, speech, pause",maxPaw,maxMouth)
        print("Verified expanded catalog, console, belly and all six new props")
        prefs.options.size = 86
        prefs.options.top.scope = .topOnly
        try await Task.sleep(for:.seconds(1))
        guard playFromMenu() else { exit(164) }
        try await capture("top",withCat:true)
        guard pet.topScene != nil, pet.qaScriptStep != nil, pet.passesClicks else { exit(165) }
        print("Verified desktop and menu-bar playback, editable import sheet, cancellation, validation, JSON and MIKANACT1 round trip")
        prefs.actionDraft = nil
        prefs.page = .reminders
        prefs.reminders.rules[0].action = .custom
        prefs.reminders.rules[0].script = saved.script
        try await Task.sleep(for:.seconds(1))
        settings.makeKey()
        clickWindow(settings,x:642,y:436)
        try await Task.sleep(for:.milliseconds(800))
        guard let editor = settings.attachedSheet, editor !== sheet else { exit(166) }
        if #available(macOS 14.4, *) {
            try await captureFrames([editor.windowNumber:"skit-\(language)-reminder"])
        }
        clickWindow(editor,x:editor.frame.width-50,y:35)
        try await Task.sleep(for:.milliseconds(650))
        guard settings.attachedSheet == nil, prefs.reminders.rules[0].script == saved.script else { exit(168) }
        print("Verified custom reminder editor with saved script")
        defaults.removePersistentDomain(forName:suite)
        NSApp.terminate(nil)
    } catch { print("Skits QA",error); exit(167) }
}

// 对照同一只猫在栏上与桌面靠近上边缘时，气泡尖角与猫爪、键盘或光屏的实际距离。
@MainActor
private func verifyBubbleFit(_ pet: Desktop, screen: NSScreen) async throws {
    let reminders = pet.reminders, bubble = reminders.panel
    var options = pet.options
    options.top.hideInFullscreen = false
    reminders.placement = .followCat
    reminders.theme = .light
    for source in ["Claude","Codex"] {
        reminders.update(.init(state:.idle,source:source),message:nil)
    }
    let sizes: [(String,Float,TopSizeMode?)] = [
        ("fitNotch",122,.fitNotch),("cozy",122,.cozy),("keepSize",122,.keepSize),
        ("custom-32",32,.custom),("custom-64",64,.custom),("custom-120",120,.custom),("custom-184",184,.custom),
        ("desktop-56",56,nil),("desktop-86",86,nil),("desktop-184",184,nil)
    ]
    for (label,size,mode) in sizes {
        options.size = mode == .custom ? 86 : size
        if mode == .custom { options.top.customSize = size }
        options.top.scope = mode == nil ? .desktopOnly : .topOnly
        options.top.sizeMode = mode ?? .keepSize
        // 测量净空时将指针留在气泡 38 pt 的悬停范围外。悬停固定由前面的推迟按钮用例单独检查。
        pet.testPointer = NSPoint(x:screen.visibleFrame.midX-180,
                                  y:mode == nil ? screen.frame.maxY-4 : screen.visibleFrame.midY)
        pet.configure(options)
        try await Task.sleep(for:.milliseconds(350))
        for scene in ["sit","keyboard","console"] {
            let panel = scene != "sit"
            let message = CompanionMessage(id:scene == "console" ? "status-Codex" : "qa-fit",source:"蜜柑",
                title:"休息一下",body:"伸伸懒腰，抬头看看远处吧。",action:scene == "keyboard" ? .report : .water,
                createdAt:Date())
            if scene == "console" {
                reminders.update(.init(state:.working,source:"Codex",ttl:30),message:message)
            } else { reminders.notify(message) }
            try await Task.sleep(for:.seconds(1.8))
            let bottom = CGFloat(pet.qaCenter.y) - (panel ? 0.72 : 0.48)*CGFloat(pet.topSize)
            let upper = min(screen.visibleFrame.maxY,screen.frame.maxY-screen.safeAreaInsets.top)-12
            let limit = min(upper,bottom-(panel ? 8 : 6))
            print("bubble fit",label,scene,"center",pet.qaCenter,"size",pet.topSize,"limit",limit,"card",bubble.frame)
            guard mode != .custom || pet.topSize == size,
                  bubble.isVisible, bubble.hasTail, !bubble.tailAtBottom, !bubble.frame.intersects(bubble.catFrame),
                  abs(bubble.frame.maxY-limit) < 1.01, (pet.topScene != nil) == (mode != nil),
                  (pet.qaKeyboard > 0.99) == (scene == "keyboard"),
                  (pet.qaWorkPanel.reveal > 0.99) == (scene == "console") else { exit(171) }
            if #available(macOS 14.4, *) {
                try await captureBubblePair(pet,screen:screen,name:"fit-\(label)-\(scene)")
            }
            if scene == "console" { reminders.update(.init(state:.idle,source:"Codex"),message:nil) }
            else { reminders.dismiss(message.id) }
        }
    }
}

@MainActor
func verifyReminders(_ pet: Desktop, settings: NSWindow) async {
    let reminders = pet.reminders
    let bubble = reminders.panel
    guard let screen = settings.screen, !bubble.isVisible, !reminders.enabled,
          reminders.rules.count == 5, pet.passesClicks else { exit(80) }
    do {
        pet.testPointer = NSPoint(x:screen.visibleFrame.midX-280,y:screen.visibleFrame.midY-120)
        reminders.rules[0].schedule = .interval(minutes:1)
        let water = reminders.rules[0].message(at:Date())
        var pill = reminders.rules[1].message(at:Date())
        pill.callbackURL = URL(string:"cursor://session")
        reminders.notify(water)
        reminders.notify(pill)
        try await Task.sleep(nanoseconds:2_500_000_000)
        guard bubble.isVisible, !bubble.ignoresMouseEvents, !bubble.canBecomeKey, pet.passesClicks,
              bubble.styleMask.contains(.nonactivatingPanel), bubble.level.rawValue == NSWindow.Level.statusBar.rawValue+3,
              screen.visibleFrame.contains(bubble.frame), reminders.queue.active == pill, reminders.queue.pending == [water],
              settings.frame.size == NSSize(width:708,height:SettingsView.height) else { exit(81) }
        guard bubble.hasTail, !bubble.frame.intersects(bubble.catFrame), pill.effectiveSnoozeMinutes == 5 else { exit(93) }
        if #available(macOS 14.4, *) {
            try await captureBubblePair(pet,screen:screen,name:"v26-desktop")
            try await captureFrames([settings.windowNumber:"reminders-settings",bubble.windowNumber:"reminders-bubble",
                                     pet.windowNumber:"reminders-pill"])
        }
        func click(_ x: CGFloat, _ y: CGFloat = 24, in window: NSWindow = bubble) {
            let offset: CGFloat = window === bubble && y == 24 && bubble.tailAtBottom ? 12 : 0
            clickWindow(window,x:x,y:y+offset)
        }
        func snoozeRect(_ view: NSView) -> NSRect? {
            if let button = view as? NSButton, button.identifier?.rawValue == "snooze" {
                guard button.acceptsFirstMouse(for:nil), button.isEnabled else { exit(145) }
                return button.convert(button.bounds,to:nil)
            }
            for child in view.subviews {
                if let rect = snoozeRect(child) { return rect }
            }
            return nil
        }
        let pillClick = Date()
        guard let pillButton = snoozeRect(bubble.contentView!) else { exit(146) }
        clickWindow(bubble,x:pillButton.midX,y:pillButton.midY)
        try await Task.sleep(for:.milliseconds(180))
        guard reminders.queue.snapshot.deferred.first?.message == pill else { exit(147) }
        reminders.placement = .alwaysTopRight
        try await Task.sleep(nanoseconds:1_600_000_000)
        guard reminders.queue.active == water, bubble.isVisible, !bubble.hasTail, screen.visibleFrame.contains(bubble.frame),
              abs(bubble.frame.maxX-screen.visibleFrame.maxX+12) < 1,
              abs(bubble.frame.maxY-screen.visibleFrame.maxY+12) < 1 else { exit(82) }
        guard water.effectiveSnoozeMinutes == 1 else { exit(94) }
        if #available(macOS 14.4, *) {
            try await captureFrames([bubble.windowNumber:"reminders-pinned",pet.windowNumber:"reminders-cup"])
        }
        let waterClick = Date()
        guard let waterButton = snoozeRect(bubble.contentView!) else { exit(148) }
        clickWindow(bubble,x:waterButton.midX,y:waterButton.midY)
        try await Task.sleep(nanoseconds:250_000_000)
        // 用真实点击后的队列副本推进时间，不必让窗口测试等待五分钟。
        var queue = reminders.queue
        guard !bubble.isVisible, queue.active == nil else { exit(95) }
        queue.tick(now:waterClick.addingTimeInterval(59))
        guard queue.active == nil else { exit(96) }
        queue.tick(now:waterClick.addingTimeInterval(61))
        guard queue.active == water else { exit(97) }
        queue.tick(now:pillClick.addingTimeInterval(299))
        guard queue.active == nil else { exit(98) }
        queue.tick(now:pillClick.addingTimeInterval(301))
        guard queue.active == pill else { exit(99) }
        print("verified 1 and 5 minute snooze clicks and deadlines")
        let report = reminders.rules[2].message(at:Date())
        reminders.notify(report)
        try await Task.sleep(nanoseconds:250_000_000)
        guard reminders.queue.active?.cardKind == .reminder else { exit(125) }
        click(48)
        try await Task.sleep(nanoseconds:200_000_000)
        guard reminders.queue.active == nil, !bubble.isVisible else { exit(126) }

        // 即使旧客户端仍传 snoozeMinutes，外部常驻卡在原推迟按钮位置也没有操作。
        for linked in [false,true] {
            let notice = CompanionMessage(source:"Claude",title:"请查看方案",body:"有两处改动需要你确认。",
                                          sticky:true,snoozeMinutes:10,callbackURL:linked ? URL(string:"cursor://session") : nil,
                                          createdAt:Date())
            reminders.notify(notice)
            try await Task.sleep(nanoseconds:350_000_000)
            guard bubble.isVisible, reminders.queue.active?.cardKind == .notice else { exit(127) }
            if #available(macOS 14.4, *) {
                try await captureFrames([bubble.windowNumber:linked ? "reminders-notice-link" : "reminders-notice"])
            }
            click(126)
            try await Task.sleep(nanoseconds:200_000_000)
            guard bubble.isVisible, reminders.queue.active == notice else { exit(128) }
            click(45)
            try await Task.sleep(nanoseconds:200_000_000)
            guard !bubble.isVisible, reminders.queue.active == nil else { exit(129) }
        }
        print("verified local completion, sticky notices with acknowledgement only and optional callback")

        reminders.dismiss(water.id)
        reminders.dismiss(pill.id)
        let left = screen.visibleFrame.minX + screen.visibleFrame.width*0.26
        pet.testPointer = NSPoint(x:left,y:screen.visibleFrame.midY)
        var options = pet.options
        options.top.hideInFullscreen = false
        reminders.placement = .followCat
        for top in [false,true] {
            options.top.scope = top ? .topOnly : .desktopOnly
            options.top.sizeMode = .fitNotch
            pet.configure(options)
            let ten = ReminderRule.presets[0].message(at:Date())
            reminders.notify(ten)
            try await Task.sleep(for:.seconds(1.8))
            print("snooze target",top,bubble.isVisible,bubble.hasTail,bubble.isKeyWindow,ten.effectiveSnoozeMinutes,
                  pet.topScene as Any,bubble.contentView.flatMap(snoozeRect) as Any)
            guard bubble.isVisible, bubble.hasTail, !bubble.isKeyWindow, ten.effectiveSnoozeMinutes == 10,
                  let button = snoozeRect(bubble.contentView!), button.width >= 80, button.height >= 26,
                  (pet.topScene != nil) == top else { exit(149) }
            let frame = bubble.frame, center = pet.qaCenter
            // 先划过菜单栏避让带，再移入推迟按钮，模拟非激活面板的第一次按下和抬起。
            pet.testPointer = NSPoint(x:frame.midX,y:frame.maxY-2)
            try await Task.sleep(for:.milliseconds(400))
            pet.testPointer = bubble.convertPoint(toScreen:NSPoint(x:button.midX,y:button.midY))
            try await Task.sleep(for:.milliseconds(300))
            guard bubble.frame == frame, !bubble.frame.intersects(bubble.catFrame),
                  !top || abs(pet.qaCenter.x-center.x) < 1 else {
                print("hover displaced card",frame,bubble.frame,center,pet.qaCenter); exit(160)
            }
            if #available(macOS 14.4, *) {
                try await captureBubblePair(pet,screen:screen,name:top ? "ux-snooze-top" : "ux-snooze-desktop")
            }
            let before = Date()
            clickWindow(bubble,x:button.midX,y:button.midY)
            try await Task.sleep(for:.milliseconds(200))
            var after = reminders.queue
            guard !bubble.isVisible, !bubble.isKeyWindow, after.active == nil,
                  let item = after.snapshot.deferred.first, item.message == ten,
                  (600...600.3).contains(item.date.timeIntervalSince(before)) else { exit(161) }
            after.tick(now:item.date.addingTimeInterval(-0.01))
            guard after.active == nil else { exit(162) }
            after.tick(now:item.date)
            guard after.active == ten && after.snapshot.deferred.isEmpty else { exit(163) }
            print("verified first click on 10 minute snooze, stationary hover and exact deadline",top ? "top" : "desktop",button)
            reminders.dismiss(ten.id)
            pet.testPointer = NSPoint(x:left,y:screen.visibleFrame.midY)
        }
        let script = try ActionScript(steps:[.move(side:"pointer"),.wait(seconds:8)])
        reminders.notify(CompanionMessage(source:"Codex",title:"测试完成",body:"所有检查均已通过。",createdAt:Date(),script:script))
        try await Task.sleep(nanoseconds:1_800_000_000)
        let upper = min(screen.visibleFrame.maxY,screen.frame.maxY-screen.safeAreaInsets.top)-12
        guard pet.topScene == .topRoam, bubble.hasTail, !bubble.tailAtBottom, screen.visibleFrame.contains(bubble.frame),
              abs(bubble.frame.midX-left) < 1, abs(bubble.frame.maxY-min(upper,bubble.catFrame.minY-6)) < 1 else {
            print("顶部跟随失败",bubble.frame,left,upper); exit(100)
        }
        print("top follow",bubble.frame,"cat x",left)
        if #available(macOS 14.4, *) {
            try await captureFrames([bubble.windowNumber:"reminders-top-follow",pet.windowNumber:"reminders-top-cat"])
        }
        reminders.placement = .alwaysTopRight
        try await Task.sleep(nanoseconds:250_000_000)
        guard abs(bubble.frame.maxX-screen.visibleFrame.maxX+12) < 1, abs(bubble.frame.maxY-upper) < 1 else { exit(101) }
        print("top pinned",bubble.frame)
        // 普通播报没有底部操作。点旧按钮位置不应关闭，右上角关闭按钮才会收起。
        guard reminders.queue.active?.cardKind == .announcement else { exit(108) }
        if #available(macOS 14.4, *) {
            try await captureFrames([bubble.windowNumber:"reminders-announcement"])
        }
        click(48)
        click(126)
        try await Task.sleep(nanoseconds:200_000_000)
        guard bubble.isVisible else { exit(109) }
        click(bubble.frame.width-28,bubble.frame.height-25)
        try await Task.sleep(nanoseconds:250_000_000)
        guard !bubble.isVisible, reminders.queue.active == nil, pet.passesClicks else { exit(83) }
        print("verified reminders, priority, snooze, pinned bubble, acknowledgement and click-through",pet.diagnostics)
        reminders.notify(CompanionMessage(source:"Cursor",title:"报告已生成",body:"可以回到会话查看详情。",
                                         callbackURL:URL(string:"cursor://session"),createdAt:Date()))
        try await Task.sleep(nanoseconds:350_000_000)
        if #available(macOS 14.4, *) {
            try await captureFrames([bubble.windowNumber:"reminders-announcement-link"])
        }
        click(bubble.frame.width-28,bubble.frame.height-25)
        try await Task.sleep(nanoseconds:200_000_000)
        guard !bubble.isVisible, reminders.queue.active == nil else { exit(120) }
        func status(_ source: String, _ state: String) throws {
            let url = URL(string:"mikan://status?source=\(source)&state=\(state)&retryMinutes=2&callback=cursor%3A%2F%2Fsession")!
            guard case let .status(value,message) = try AgentRequest.parse(url:url,now:Date()) else { exit(110) }
            reminders.update(value,message:message)
        }
        try status("Codex","waitingApproval")
        try status("Claude","waitingApproval")
        try status("Cursor","working")
        try await Task.sleep(nanoseconds:400_000_000)
        guard let approval = reminders.queue.active, approval.source == "Codex", approval.cardKind == .approval,
              approval.expiresAt == nil, reminders.queue.pending.map(\.source) == ["Claude"] else { exit(111) }
        let replay = ReminderCenter(defaults:nil)
        replay.update(AgentPresence(state:.waitingApproval,source:"Codex"),message:approval)
        let now = Date()
        var motion = Motion(companionSeed:1)
        replay.advance(&motion,now:now)
        guard motion.delivery.action == .alert else { exit(121) }
        motion.cancelDelivery()
        replay.advance(&motion,now:now.addingTimeInterval(61))
        guard !motion.delivery.active, replay.queue.active == approval else { exit(122) }
        replay.advance(&motion,now:now.addingTimeInterval(120))
        guard motion.delivery.action == .alert else { exit(123) }
        print("verified approval survives 60 seconds and replays at retryMinutes")
        if #available(macOS 14.4, *) {
            try await captureFrames([bubble.windowNumber:"reminders-approval"])
        }
        click(126)
        try await Task.sleep(nanoseconds:200_000_000)
        guard reminders.queue.active == approval else { exit(112) }
        try status("Claude","working")
        guard reminders.queue.active == approval && reminders.queue.pending.isEmpty else { exit(113) }
        try status("Claude","waitingApproval")
        try status("Codex","working")
        try await Task.sleep(nanoseconds:300_000_000)
        guard reminders.queue.active?.source == "Claude" && reminders.queue.pending.isEmpty else { exit(114) }
        click(45)
        try await Task.sleep(nanoseconds:250_000_000)
        guard !bubble.isVisible && reminders.queue.active == nil else { exit(115) }
        print("verified announcement close, persistent approval, per-source withdrawal and acknowledgement")
        let board = ReminderSettings.pasteboard
        guard let path = Bundle.main.path(forResource:"mikan_mcp",ofType:"py"),
              FileManager.default.fileExists(atPath:path) else { exit(130) }
        guard pet.options.workmateMode == .clean else { exit(167) }
        for (x,mode) in [(438,WorkmateMode.partner),(480,.lively),(396,.clean)] {
            click(CGFloat(x),195,in:settings)
            try await Task.sleep(for:.milliseconds(200))
            guard pet.options.workmateMode == mode else { print("Missing helper mode",mode); exit(168) }
        }
        print("verified helper picker and live desktop settings")
        click(381,143,in:settings)
        try await Task.sleep(for:.milliseconds(300))
        guard let prompt = board.string(forType:.string) else { print("Missing MCP prompt"); exit(131) }
        click(505,143,in:settings)
        try await Task.sleep(for:.milliseconds(300))
        guard let text = board.string(forType:.string),
              let json = try JSONSerialization.jsonObject(with:Data(text.utf8)) as? [String:[String:[String:Any]]],
              json.count == 1, json["mcpServers"]?.count == 1, let server = json["mcpServers"]?["mikan"],
              server["command"] as? String == "python3", server["args"] as? [String] == [path], server.count == 2,
              prompt.contains(text), prompt == AgentRequest.mcpPrompt(json:text,english:Interface.english) else { exit(104) }
        for english in [false,true] {
            let value = AgentRequest.mcpPrompt(json:text,english:english)
            let instructions = value.replacingOccurrences(of:text,with:"")
            guard ["mikan_set_status","working","waitingApproval","mikan_say","mikan_remind","done","error"].allSatisfy(instructions.contains),
                  ["token","127.0.0.1","端口","--setup","terminal","终端","orca"].allSatisfy({ !instructions.lowercased().contains($0) })
                else { exit(106) }
        }
        board.releaseGlobally()
        print("verified MCP prompt and plain JSON with current bundle path, both languages, no setup sheet")
        var rule = ReminderRule.presets[0]
        rule.activeHours = 9..<18
        rule.sticky = true
        reminders.rules[0] = rule
        try await Task.sleep(nanoseconds:200_000_000)
        click(642,436,in:settings)
        try await Task.sleep(nanoseconds:600_000_000)
        guard let editor = settings.attachedSheet, editor.isVisible, editor.frame.height <= settings.frame.height,
              let root = editor.contentView else { exit(116) }
        if #available(macOS 14.4, *) {
            try await captureFrames([editor.windowNumber:"reminders-number-editor"])
        }
        func fields(_ view: NSView) -> [NSTextField] {
            if let field = view as? NSTextField, field.isEditable { return [field] }
            return view.subviews.flatMap(fields)
        }
        let inputs = fields(root)
        func enter(_ value: String, in field: NSTextField) {
            field.selectText(nil)
            guard let text = field.currentEditor() as? NSTextView else { exit(117) }
            text.insertText(value,replacementRange:NSRange(location:0,length:text.string.utf16.count))
        }
        guard let interval = inputs.first(where:{ $0.stringValue == "50" }),
              let start = inputs.first(where:{ $0.stringValue == "9" }),
              let end = inputs.first(where:{ $0.stringValue == "18" }),
              let retry = inputs.first(where:{ $0.stringValue == "5" }) else { exit(118) }
        for (field,invalid,valid) in [(interval,"1.5","1"),(start,"18","0"),(end,"25","24"),(retry,"0","15")] {
            enter(invalid,in:field)
            click(editor.frame.width-50,35,in:editor)
            try await Task.sleep(nanoseconds:200_000_000)
            guard settings.attachedSheet === editor, reminders.rules[0] == rule else { exit(124) }
            if field === retry, #available(macOS 14.4, *) {
                try await captureFrames([editor.windowNumber:"reminders-number-validation"])
            }
            enter(valid,in:field)
        }
        click(editor.frame.width-50,35,in:editor)
        try await Task.sleep(nanoseconds:600_000_000)
        let edited = reminders.rules[0]
        guard settings.attachedSheet == nil, edited.schedule == .interval(minutes:1),
              edited.activeHours == 0..<24, edited.retryMinutes == 15 else { exit(119) }
        print("verified numeric editing, rejected decimal, reversed hours, end 25 and retry 0, saved 1 min, 0-24 and retry 15")
        reminders.dismiss(water.id)
        reminders.dismiss(pill.id)
        reminders.placement = .followCat
        reminders.theme = .dark
        reminders.toggleFocus()
        for working in [false,true] {
            let scene = working ? "work-panel" : "keyboard"
            if working {
                reminders.update(AgentPresence(state:.working,source:"Codex",ttl:180),message:
                    CompanionMessage(id:"status-Codex",source:"Codex",title:"正在工作",body:"正在整理今天的测试记录。",
                                     callbackURL:URL(string:"https://example.com/session"),createdAt:Date()))
                reminders.update(AgentPresence(state:.thinking,source:"Claude",ttl:180),message:nil)
            }
            for mode in [TopSizeMode.fitNotch,.cozy,.keepSize] {
                if !working {
                    // 日报动作只播放一次，每个尺寸单独触发。
                    reminders.notify(CompanionMessage(id:"qa-report",source:"蜜柑",title:"写日报",
                                                       body:"记录今天的工作。",action:.report,createdAt:Date()))
                }
                options.top.sizeMode = mode
                options.size = 122
                pet.configure(options)
                try await Task.sleep(for:.seconds(1.7))
                let bottom = CGFloat(pet.qaCenter.y)-0.72*CGFloat(pet.topSize)
                let panel = pet.qaWorkPanel
                print("top",scene,mode,"center",pet.qaCenter,"size",pet.topSize,"keyboard",pet.qaKeyboard,
                      "work panel",panel.reveal,"bubble",bubble.frame,"limit",min(upper,bottom-8))
                guard bubble.isVisible, bubble.isDark,
                      bubble.frame.maxY <= min(upper,bottom-8)+0.6, !bubble.frame.intersects(bubble.catFrame) else { exit(136) }
                if working {
                    guard panel.reveal > 0.99, pet.qaKeyboard == 0, reminders.queue.active?.id == "status-Codex" else { exit(136) }
                    try await Task.sleep(for:.milliseconds(200))
                    guard pet.qaWorkPanel.phase != panel.phase else { exit(136) }
                } else {
                    guard pet.qaKeyboard > 0.99, panel.reveal == 0 else { exit(136) }
                }
                if #available(macOS 14.4, *) {
                    try await captureBubblePair(pet,screen:screen,name:"v26-\(scene)-\(mode)")
                    if working && mode == .cozy {
                        try await captureFrames([settings.windowNumber:"v26-focus",bubble.windowNumber:"v26-dark"])
                    }
                }
                if !working { reminders.dismiss("qa-report") }
            }
        }
        reminders.toggleFocus()
        guard reminders.focus.phase == .paused, reminders.activeSources.count >= 2 else { exit(137) }
        reminders.showingHistory = true
        try await Task.sleep(for:.milliseconds(700))
        guard let history = settings.attachedSheet, history.isVisible, !reminders.history.isEmpty else { exit(138) }
        if #available(macOS 14.4, *) { try await captureFrames([history.windowNumber:"v26-history"]) }
        reminders.showingHistory = false
        try await Task.sleep(for:.milliseconds(650))
        guard settings.attachedSheet == nil else { exit(142) }
        reminders.resetFocus()
        let suite = "mikan.qa.records.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let first = ReminderCenter(defaults:defaults)
        first.theme = .dark
        first.reminderSound = true
        first.notify(water)
        first.panel.respond?(water,true)
        first.notify(pill)
        let second = ReminderCenter(defaults:defaults)
        guard second.history.count == 2, second.theme == .dark, second.reminderSound,
              second.queue.active == pill, second.queue.snapshot.deferred.first?.message == water else { exit(139) }
        second.removeHistory(second.history[0].id)
        guard second.history.count == 1, second.queue.active == pill else { exit(140) }
        second.removeHistory()
        second.panel.respond?(pill,false)
        let third = ReminderCenter(defaults:defaults)
        guard third.history.isEmpty, third.queue.active == nil else { exit(141) }
        try await verifyBubbleFit(pet,screen:screen)
        print("verified history, callbacks, theme, sound, persisted sticky and snoozed cards, timer, keyboard and work panel clearance")
        NSApp.terminate(nil)
    } catch { print("Reminder QA",error); exit(84) }
}

// 只合成本进程的两个透明图层，保留它们的真实屏幕间距，绝不读取桌面背景。
@available(macOS 14.4, *)
@MainActor private func captureBubblePair(_ pet: Desktop, screen: NSScreen, name: String) async throws {
    let panel = pet.reminders.panel
    let region = panel.frame.union(panel.catFrame).insetBy(dx:-20,dy:-16).intersection(screen.frame)
    let content = try await SCShareableContent.currentProcess
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(region.width*2),pixelsHigh:Int(region.height*2),
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size = region.size
    let context = NSGraphicsContext(bitmapImageRep:bitmap)!
    for (number,frame) in [(pet.windowNumber,screen.frame),(panel.windowNumber,panel.frame)] {
        guard let window = content.windows.first(where:{ Int($0.windowID) == number &&
            $0.owningApplication?.processID == getpid() }) else { throw RenderError.buffer }
        let config = SCStreamConfiguration()
        config.width = Int(frame.width*2)
        config.height = Int(frame.height*2)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let shot = try await captureLayer(SCContentFilter(desktopIndependentWindow:window),config)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        if number == pet.windowNumber {
            NSColor(srgbRed:0.35,green:0.41,blue:0.46,alpha:1).setFill()
            NSRect(origin:.zero,size:region.size).fill()
            NSColor(srgbRed:0.25,green:0.30,blue:0.35,alpha:1).setFill()
            NSRect(x:0,y:screen.visibleFrame.maxY-region.minY,width:region.width,height:region.height).fill()
        }
        NSImage(cgImage:shot,size:frame.size).draw(in:frame.offsetBy(dx:-region.minX,dy:-region.minY))
        NSGraphicsContext.restoreGraphicsState()
    }
    guard let png = bitmap.representation(using:.png,properties:[:]) else { throw RenderError.buffer }
    try png.write(to:URL(fileURLWithPath:".build/\(name).png"))
    print("sampled",name,"clearance",panel.frame,"cat",panel.catFrame)
}

// Verify the displayed overlay in screen coordinates. The desktop, other
// apps and real pointer are excluded. Keep samples in memory only.
@available(macOS 14.4, *)
@MainActor
func verifyDesktopClearance(_ pet: Desktop, style: HoverStyle) {
    Task { @MainActor in
        do {
            let (target,frame)=pet.hoverTarget()
            let content=try await SCShareableContent.currentProcess
            guard let w=content.windows.first(where:{
                Int($0.windowID)==pet.windowNumber && $0.owningApplication?.processID == getpid()
            }) else { exit(20) }
            let filter=SCContentFilter(desktopIndependentWindow:w)
            let config=SCStreamConfiguration()
            config.width=Int(frame.width*2)
            config.height=Int(frame.height*2)
            config.showsCursor=false
            config.ignoreShadowsSingleWindow=true
            config.shouldBeOpaque=false
            func counts(_ delay: UInt64 = 350_000_000) async throws -> (inside:Int, outside:Int) {
                try await Task.sleep(nanoseconds:delay)
                let image=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
                let x=(target.x-frame.minX)*2, y=(frame.maxY-target.y)*2
                let sample=CGRect(x:round(x)-128,y:round(y)-128,width:256,height:256)
                guard let region=image.cropping(to:sample),region.width==256,region.height==256,
                      let c=CGContext(data:nil,width:256,height:256,bitsPerComponent:8,bytesPerRow:1024,
                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
                else { exit(21) }
                c.clear(CGRect(origin:.zero,size:sample.size))
                c.draw(region,in:CGRect(origin:.zero,size:sample.size))
                let bytes=c.data!.assumingMemoryBound(to:UInt8.self)
                var inside=0, outside=0
                for i in 0..<256*256 {
                    let dx=i%256-128, dy=i/256-128, r=dx*dx+dy*dy
                    if r<26*26 && bytes[4*i+3]>0 { inside+=1 }
                    if r>72*72 && bytes[4*i+3]>40 { outside+=1 }
                }
                return (inside,outside)
            }
            let before=try await counts()
            pet.testPointer=target
            let passing=try await counts(175_000_000)
            let over=try await counts(460_000_000)
            pet.testPointer=NSPoint(x:frame.midX-173,y:frame.midY)
            let after=try await counts()
            print("Own overlay pixels, before / passing / sustained / restored",before,passing,over,after)
            guard before.inside>1600, passing.inside>1600, after.inside>1600 else { exit(22) }
            switch style {
            case .solid: guard over.inside>1600 && over.outside>400 else { exit(22) }
            case .eraser: guard over.inside==0 && over.outside>400 else { exit(22) }
            case .outline:
                guard over.inside==0 && over.outside>80 && over.outside*3<before.outside else { exit(22) }
            }
            NSApp.terminate(nil)
        } catch { print("Own overlay check",error); exit(23) }
    }
}

// Feed AppKit's own queue only. Do not post to the session or change the system pointer.
@MainActor
func verifyEvents(_ pet:Desktop) {
    // Measure spacing from the preceding post. A slow application launch
    // must not put multiple independent clicks on the very same frame.
    @MainActor func post(_ i:Int) {
        DispatchQueue.main.asyncAfter(deadline:.now() + (i == 0 ? 0.95 : i > 3 ? 1.24 : 0.71)) {
            print("posting",i,"after frames",pet.framesSubmitted)
            let pair: [(CGEventType,CGEventType,CGMouseButton)] = [
                (.leftMouseDown,.leftMouseUp,.left),(.rightMouseDown,.rightMouseUp,.right),
                (.otherMouseDown,.otherMouseUp,.center)
            ]
            if i<3 {
                let (down,up,button)=pair[i]
                for type in [down,up] {
                    let e=CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:.zero,mouseButton:button)!
                    NSApp.postEvent(NSEvent(cgEvent:e)!,atStart:false)
                }
            } else {
                let samples:[(Int32,Int32)] = [(39,0),(-39,0),(0,39),(0,-39),(39,0)]
                let (dy,dx)=samples[i-3]
                let wheel=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:2,
                                  wheel1:dy,wheel2:dx,wheel3:0)!
                NSApp.postEvent(NSEvent(cgEvent:wheel)!,atStart:false)
            }
            if i < 7 { post(i + 1) }
            else { DispatchQueue.main.asyncAfter(deadline:.now()+1.07) { checkResults() } }
        }
    }
    @MainActor func checkResults() {
        print("AppKit inputs",pet.observed.sorted(),"pose responses",pet.responses.sorted())
        print("Wheel sequence",pet.wheelSequence)
        guard pet.observed == Set(0...6), pet.responses == Set(0...7),
              pet.wheelSequence == [3,4,5,6,7] else { pet.stop(); exit(4) }
        for byte in UInt8.min...UInt8.max {
            let glyph = Typing.letter(byte)
            let latin = (65...90).contains(byte) || (97...122).contains(byte)
            guard (latin && (1...26).contains(glyph)) || (!latin && glyph == 0) else { exit(11) }
        }
        print("Only Latin keys can map to a letter")
        let positions: [(UInt16,UInt8)] = [(49,KeyLayout.space),(36,KeyLayout.enter),(76,KeyLayout.enter),
            (51,KeyLayout.erase),(117,KeyLayout.erase),(48,KeyLayout.tab),(123,KeyLayout.left),
            (124,KeyLayout.right),(125,KeyLayout.down),(126,KeyLayout.up),(18,49),(29,48),(47,46)]
        guard positions.allSatisfy({ Typing.nonLetter($0.0) == $0.1 }),
              Typing.nonLetter(0) == nil, Typing.nonLetter(55) == nil else { exit(12) }
        print("Extended keyboard positions passed")
        guard Typing.physical.count == 26, Set(Typing.physical.values) == Set(UInt8(1)...26),
              Typing.resolve(code:12,characters:"拼") == 17,
              Typing.resolve(code:0,characters:nil) == 1,
              Typing.resolve(code:6,characters:"") == 26,
              Typing.resolve(code:12,characters:"w") == 23,
              Typing.resolve(code:36,characters:nil) == KeyLayout.enter,
              Typing.resolve(code:55,characters:nil) == 0 else { exit(13) }
        print("26 physical letter positions, IME fallback, layout override and Return passed")
        // Test only synthetic events in this process. A marked word or
        // empty characters must not change a cross-app A–Z key position.
        for text in ["", "喵", "miao", "M", " "] {
            for (code,id) in Typing.physical {
                let e=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                    windowNumber:0,context:nil,characters:text,charactersIgnoringModifiers:text,
                    isARepeat:false,keyCode:code)!
                precondition(Typing.liveKey(code:e.keyCode)==id)
            }
        }
        precondition(Typing.liveKey(code:49)==KeyLayout.space && Typing.liveKey(code:0xffff)==0)
        precondition(Typing.classify(role:kAXTextAreaRole,subrole:nil)==nil)
        precondition(Typing.classify(role:kAXTextAreaRole,subrole:kAXSecureTextFieldSubrole) == .password)
        precondition(Typing.classify(role:kAXTextFieldRole,subrole:kAXSecureTextFieldSubrole,geometryOnly:true) == .password)
        precondition(Typing.classify(role:kAXTextFieldRole,subrole:nil) == .unsupported)
        precondition(Typing.classify(role:nil,subrole:nil) == .unsupported)
        for strict in [false,true] {
            func decision(_ role: String?, _ subrole: String? = nil, desktop: Bool = false) -> LetterState? {
                Typing.classify(role:role,subrole:subrole,strictInput:strict,finderDesktop:desktop)
            }
            let ordinary: LetterState? = strict ? .unsupported : nil
            precondition(decision(kAXTextAreaRole) == nil)
            precondition(decision(kAXTextFieldRole) == ordinary)
            precondition(decision(kAXTextFieldRole,kAXSearchFieldSubrole) == ordinary)
            precondition(decision(kAXButtonRole) == ordinary && decision(kAXStaticTextRole) == ordinary)
            precondition(decision(kAXScrollAreaRole,desktop:true) == ordinary)
            precondition(decision(kAXScrollAreaRole) == .unsupported)
            precondition(decision(kAXTextFieldRole,kAXUnknownSubrole) == .unsupported)
            precondition(decision(nil,desktop:true) == .unsupported && decision(kAXWindowRole) == .unsupported)
            for role in [kAXTextAreaRole,kAXTextFieldRole,kAXButtonRole,kAXScrollAreaRole] {
                precondition(decision(role,kAXSecureTextFieldSubrole,desktop:true) == .password)
            }
        }
        print("Strict and ordinary editor, desktop, unknown focus and secure-field decisions passed")
        for (code,id) in Typing.physical {
            precondition(Typing.singleHeldLetter(flags:[],isDown:{ $0==code })==id)
        }
        for chord in [[UInt16](), [46,34], [0,49], [49], [36], [0,36], [0,48], [8,51], [0,123]] {
            precondition(Typing.singleHeldLetter(flags:[],isDown:chord.contains)==nil)
        }
        for modifier: NSEvent.ModifierFlags in [.command,.option,.control,.function] {
            precondition(Typing.singleHeldLetter(flags:modifier,isDown:{ _ in preconditionFailure() }) == nil)
        }
        let editor=AXUIElementCreateApplication(getpid())
        let other=AXUIElementCreateSystemWide()
        precondition(Typing.sameEditor(editor,editor) && !Typing.sameEditor(editor,other))
        precondition(!Typing.sameEditor(editor,nil) && !Typing.sameEditor(nil,nil))
        func pending(_ previous: UInt32?,_ total: UInt32,_ field: AXUIElement?,_ flags: NSEvent.ModifierFlags = []) -> Typing.PendingBeat? {
            Typing.PendingBeat(at:12,previous:previous,total:total,field:field,flags:flags)
        }
        precondition(pending(nil,1,editor)==nil && pending(1,1,editor)==nil && pending(1,3,editor)==nil)
        precondition(pending(1,2,nil)==nil && pending(1,2,editor,.command)==nil)
        let tick=pending(1,2,editor,.shift)!
        precondition(tick.maySample(at:12.028,focus:editor,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.008,focus:editor,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.100,focus:editor,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.028,focus:editor,sameApp:false,secure:false))
        precondition(!tick.maySample(at:12.028,focus:editor,sameApp:true,secure:true))
        precondition(!tick.maySample(at:12.028,focus:other,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.028,focus:nil,sameApp:true,secure:false))
        print("Missed beat: same editor only, app switch, lost focus, secure, latency and count guards passed")
        var timing = Typing.CallbackWindow()
        precondition(timing.accept(4) && !timing.accept(4))
        timing.deferRhythm(at:5,total:20)
        precondition(!timing.due(at:5.06,total:20) && timing.accept(5.02))
        precondition(!timing.due(at:5.1,total:20))
        timing.deferRhythm(at:6,total:21)
        precondition(!timing.due(at:6.1,total:22))
        timing.deferRhythm(at:7,total:23)
        precondition(timing.due(at:7.11,total:23) && !timing.due(at:7.12,total:23))
        timing.deferRhythm(at:8,total:24)
        precondition(!timing.due(at:8.2,total:24))
        timing.recovered(at:9.05)
        precondition(!timing.accept(9.02) && timing.accept(9.07))
        print("Delayed, repeated, superseded and recovered callback timing passed")
        verifyCompositionChecks(editor)
        var timeout = AXError.cannotComplete
        precondition(Typing.roleFailure(AXValueCreate(.axError,&timeout)!) == .timeout)
        print("130 IME / Latin events, 26 held keys, ambiguous keys, timeouts and field protection passed")
        for cue in Cue.allCases {
            guard let sound=NSSound(data:Foley.wave(cue)), sound.duration>0.06 else { pet.stop(); exit(5) }
            if cue == .scratch && abs(sound.duration-0.20) > 0.001 { exit(18) }
            if cue == .chirp && abs(sound.duration-0.19) > 0.001 { exit(19) }
        }
        print(Cue.allCases.count,"synthesized cues loaded")
        NSApp.terminate(nil)
    }
    post(0)
}

// No system input needed. Model overlapping physical-key callbacks, the
// confirmation space and delayed replies from the previous editing session.
private func verifyCompositionChecks(_ editor: AXUIElement) {
    var checks = Typing.FocusChecks()
    let first = checks.submit(.strike(13,false),at:10)!
    precondition(checks.submit(.strike(9,true),at:10.047) == nil)
    precondition(checks.submit(.refresh,at:10.052) == nil)
    precondition(checks.submit(.strike(KeyLayout.space,false),at:10.061) == nil)
    guard case .strike(13,false)? = checks.take(first) else { preconditionFailure("in-flight letter was lost") }
    let second = checks.resume(at:10.081)!
    precondition(checks.take(first) == nil && checks.busy)
    precondition(abs(second.expires-10.197) < 0.0001)
    guard case .strike(9,true)? = checks.take(second) else { preconditionFailure("confirmation displaced a letter") }
    precondition(!checks.busy && checks.resume(at:10.12) == nil)

    let refresh = checks.submit(.refresh,at:12)!
    precondition(checks.submit(.strike(1,false),at:12.001) == nil)
    precondition(checks.hasQueuedStrike)
    guard case .refresh? = checks.take(refresh) else { preconditionFailure() }
    precondition(checks.resume(at:12.16) == nil && !checks.busy)
    precondition(!checks.hasQueuedStrike)
    let old = checks.submit(.strike(15,false),at:13)!
    precondition(checks.submit(.strike(9,false),at:13.05) == nil)
    checks.cancel()
    precondition(!checks.hasQueuedStrike)
    let fresh = checks.submit(.refresh,at:13.06)!
    precondition(checks.take(old) == nil && checks.busy)
    guard case .refresh? = checks.take(fresh) else { preconditionFailure() }
    precondition(checks.resume(at:13.07) == nil && !checks.busy)

    var time: Double = 0, tries = 0
    let reply = Typing.verifiedFocus(until:0.15,clock:{ time }) { budget in
        tries += 1
        if tries == 1 {
            precondition(abs(budget-0.09) < 0.0001)
            time += 0.091
            return .blocked(.timeout)
        }
        precondition(budget > 0 && budget <= 0.0591)
        return .editor(editor)
    }
    precondition(tries == 2 && Typing.sameEditor(reply.field,editor))
    for reason: LetterState in [.secure,.password,.noTrust,.restricted,.unsupported,.noFocus,.timeout] {
        tries = 0
        let denied = Typing.verifiedFocus(until:0.15,clock:{ 0 }) { _ in
            tries += 1
            return .blocked(reason)
        }
        precondition(tries == (reason == .timeout ? 2 : 1) && denied.field == nil && denied.reason == reason)
    }
    let expired = Typing.verifiedFocus(until:0.15,clock:{ 0.16 }) { _ in preconditionFailure() }
    precondition(expired.field == nil && expired.reason == .timeout)
    print("IME overlap, confirmation, session change, bounded retry and denied editors passed")
}

// 使用独立临时套件模拟重启，工坊和菜单冒烟只操作当前 QA 进程。
@MainActor
func verifyStudio(_ prefs: Preferences, pet: Desktop, cats: NSMenu, settings: NSWindow, refresh: () -> Void) async {
    let store = prefs.customCats
    let suite = "local.mikan.studio.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName:suite)!
    defer { defaults.removePersistentDomain(forName:suite) }
    do {
        var cat = try store.importDraft(from:CustomCatRecipe.aiPromptTemplate.components(separatedBy:"示例").last!)
        guard cat.tailLength == nil else { exit(96) }
        cat.tailStyle = .long
        cat = try store.importDraft(from:RecipeShareCode.encode(cat))
        guard cat.tailStyle == .long, cat.earStyle == .folded, cat.legStyle == .short,
              cat.bodyBuild == .chubby, cat.eye2 == RGBColor(0xFFBA48) else { exit(97) }
        guard let url = Bundle.main.url(forResource:"Cats",withExtension:"png") else { exit(30) }
        let colors = try CustomCatStore.extractPalette(from:url)
        guard colors.fur != colors.stripe else { exit(31) }
        let isolated = Preferences(renderer:store.renderer,defaults:defaults)
        try isolated.customCats.save(cat)
        let relaunched = Preferences(renderer:store.renderer,defaults:defaults)
        guard relaunched.options.activeCustomCat == cat else { exit(32) }
        try relaunched.customCats.delete(cat.id)
        guard relaunched.options.customCatID == nil, relaunched.customCats.cats.isEmpty else { exit(33) }
        for _ in 0..<CustomCatStore.limit { try relaunched.customCats.save(CustomCatRecipe()) }
        do { try relaunched.customCats.save(CustomCatRecipe()); exit(34) }
        catch CustomCatStore.Failure.full {}
        print("verified local palette",colors.fur.hex,colors.stripe.hex,"import, persistence and limit")

        let original = prefs.options
        store.presentStudio(draft:cat)
        guard let studio = store.studio, let window = studio.window, window.isVisible else { exit(35) }
        // 自动回放时保持测试窗口可见，避免系统挂起完全被遮挡的 Metal 图层。
        window.level = .floating
        window.ignoresMouseEvents = true
        let draft = studio.draft
        guard let host = window.contentView as? CatStudioHost,
              host.registeredDraggedTypes.contains(.fileURL), host.registeredDraggedTypes.contains(.png) else { exit(47) }
        // 使用独立粘贴板，避免测试读写用户的剪贴板。
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let drop = StudioDrop(window,board)
        for file in [true,false] {
            board.clearContents()
            if file { board.writeObjects([url as NSURL]) }
            else { board.setData(try Data(contentsOf:url),forType:.png) }
            guard host.draggingEntered(drop) == .copy, draft.dropping else { exit(49) }
            guard host.prepareForDragOperation(drop), host.performDragOperation(drop), !draft.dropping else { exit(54) }
            for _ in 0..<250 {
                if !draft.sampling { break }
                try await Task.sleep(for:.milliseconds(20))
            }
            guard !draft.sampling, !draft.failed, draft.cat.fur == colors.fur, draft.cat.pat1 == colors.stripe,
                  draft.cat.pat2 == colors.stripe2, draft.cat.pattern == colors.pattern, draft.cat.socks == colors.socks,
                  draft.cat.personality == cat.personality, draft.cat.hat == cat.hat,
                  draft.cat.tailStyle == .long else { exit(50) }
            draft.apply(cat)
            draft.report("")
        }
        print("verified Finder file and PNG drops on studio host")
        let stages: [(Demo,Int,String,Double)] = [(.play,0,"studio-appearance",0.65),(.nap,1,"studio-personality",2.4),
                                                 (.topPeek,2,"studio-share",1.2),(.topButterfly,0,"studio-butterfly",2.6)]
        func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
            if let match = view as? T { return match }
            for child in view.subviews {
                if let match = find(type,in:child) { return match }
            }
            return nil
        }
        for (demo,tab,name,interval) in stages {
            // 切换到顶部相机时会重建 Metal 图层。被遮挡的图层不会收到显示回调。
            window.orderFrontRegardless()
            draft.demo = demo
            draft.tab = tab
            if demo == .nap { draft.cat.hat = .bow; draft.cat.neck = .scarf }
            if demo == .topPeek { draft.cat.hat = .crown; draft.cat.neck = .bowtie }
            if demo == .topButterfly { draft.cat.hat = .headphones; draft.cat.longHair = true }
            try await Task.sleep(for:.seconds(interval))
            guard prefs.options == original, store.cats.isEmpty else { exit(36) }
            guard let view = find(PetView.self,in:host) else { exit(48) }
            if view.presented <= 2 {
                print("等待预览显示",demo,view.presented,window.occlusionState.contains(.visible),view.bounds)
                window.orderFrontRegardless()
                for _ in 0..<40 {
                    if view.presented > 2 { break }
                    try await Task.sleep(for:.milliseconds(50))
                }
            }
            guard view.presented > 2 else { exit(48) }
            if tab == 2 {
                guard let editor = find(PlainTextEditor.Editor.self,in:host), editor.isEditable,
                      !editor.isAutomaticQuoteSubstitutionEnabled, !editor.isAutomaticDashSubstitutionEnabled,
                      window.firstResponder === editor else { exit(51) }
                editor.insertText("替换这段文字",replacementRange:editor.selectedRange())
                let selectAll = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.command,
                    timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,
                    characters:"a",charactersIgnoringModifiers:"a",isARepeat:false,keyCode:0)!
                guard window.performKeyEquivalent(with:selectAll), editor.selectedRange().length == 6 else { exit(52) }
                let reply = "识图结果\n" + CustomCatRecipe.aiPromptTemplate.components(separatedBy:"示例").last!
                board.clearContents()
                board.setString(reply,forType:.string)
                guard editor.readSelection(from:board), draft.reply == reply,
                      try store.importDraft(from:draft.reply).name == cat.name else { exit(53) }
                print("verified plain text editing, select all and multiline paste")
            }
            if demo == .play {
                guard draft.cat.socks && !draft.cat.whiteChin else { exit(151) }
                draft.cat.whiteChin = true
                try await Task.sleep(for:.milliseconds(400))
                if #available(macOS 14.4, *) { try await captureFrames([window.windowNumber:"studio-chin-on"]) }
                draft.cat.whiteChin = false
                try await Task.sleep(for:.milliseconds(400))
                guard draft.cat.socks && !draft.cat.whiteChin else { exit(152) }
                print("Verified independent chin and socks in Metal preview")
            }
            print("Metal",demo,view.presented)
            if #available(macOS 14.4, *) { try await captureFrames([window.windowNumber:name]) }
        }
        window.close()
        guard store.studio == nil, prefs.options == original else { exit(37) }
        var saved = draft.cat
        saved.hat = .orange
        try store.save(saved)
        guard let first = store.portrait(saved), first === store.portrait(saved),
              first.representations.first?.pixelsWide == 72 else { exit(38) }
        saved.hat = .crown
        try store.save(saved)
        guard first !== store.portrait(saved), store.cats == [saved], pet.options.activeCustomCat == saved else { exit(39) }
        refresh()
        guard let official = cats.item(withTag:Coat.ginkgo.rawValue), let action = official.action,
              NSApp.sendAction(action,to:official.target,from:official), pet.options.customCatID == nil else { exit(40) }
        refresh()
        guard let entry = cats.items.last, entry.title == saved.name, entry.image != nil, entry.state == .off,
              let choose = entry.action, NSApp.sendAction(choose,to:entry.target,from:entry),
              pet.options.activeCustomCat == saved, pet.passesClicks else { exit(41) }
        refresh()
        guard cats.items.last?.state == .on, official.state == .off else { exit(42) }
        print("verified editing, thumbnail cache, official and custom menu selection")
        try await Task.sleep(for:.seconds(1.2))
        if #available(macOS 14.4, *) {
            try await captureFrames([settings.windowNumber:"studio-library",pet.windowNumber:"studio-desktop"])
        }
        // 带着已保存的猫和设置页重开工坊，检查五条滑块的连续反馈与单次提交。
        store.presentStudio(draft:saved)
        guard let edit = store.studio, let editingWindow = edit.window else { exit(55) }
        edit.draft.tab = 1
        try await Task.sleep(for:.milliseconds(350))
        guard let root = editingWindow.contentView else { exit(56) }
        verifyTraitSliders(in:root,draft:edit.draft)
        guard store.cats == [saved], pet.options.activeCustomCat == saved else { exit(57) }
        if #available(macOS 14.4, *) {
            try await captureFrames([editingWindow.windowNumber:"studio-slider-release"])
        }
        editingWindow.close()
        try store.delete(draft.cat.id)
        refresh()
        guard cats.items.count == Coat.allCases.count, pet.options.customCatID == nil,
              pet.options.coat == .ginkgo, pet.framesSubmitted > 20 else { exit(45) }
        print("verified studio previews, cancel and deletion")
        NSApp.terminate(nil)
    } catch { print(error); exit(46) }
}

// 只将合成坐标交给测试窗口中的滑块，避免触碰系统光标或用户偏好。
@MainActor private func verifyTraitSliders(in root: NSView, draft: CatStudioDraft) {
    func collect(_ view: NSView) -> [TraitSlider.Control] {
        if let slider = view as? TraitSlider.Control { return [slider] }
        return view.subviews.flatMap(collect)
    }
    let sliders = collect(root).sorted { $0.convert($0.bounds,to:nil).midY > $1.convert($1.bounds,to:nil).midY }
    let fields: [WritableKeyPath<CatPersonality,Float>] = [\.appetite,\.playfulness,\.laziness,\.affection,\.shyness]
    guard sliders.count == fields.count else { exit(58) }
    var expected = draft.cat
    // 懒度、粘人度分别连续拖两次，再交替切换；第一次移动就应有反馈。
    for index in [2,2,3,3,2,3,0,1,4] {
        let slider = sliders[index], field = fields[index]
        func event(_ type: NSEvent.EventType, _ t: CGFloat) -> NSEvent {
            let p = NSPoint(x:slider.bounds.width*t,y:slider.bounds.midY)
            return NSEvent.mouseEvent(with:type,location:slider.convert(p,to:nil),modifierFlags:[],
                                      timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:root.window!.windowNumber,
                                      context:nil,eventNumber:1,clickCount:1,pressure:1)!
        }
        let start = CGFloat(expected.personality[keyPath:field])
        let previousFocus = root.window?.firstResponder
        let previousText = slider.percent.stringValue
        guard slider.acceptsFirstMouse(for:nil), !slider.mouseDownCanMoveWindow else { exit(62) }
        slider.mouseDown(with:event(.leftMouseDown,start))
        guard slider.percent.stringValue == previousText, !sliders.contains(where:{ $0.showsKeyboardFocus }) else { exit(63) }
        slider.mouseDragged(with:event(.leftMouseDragged,start > 0.5 ? start-0.05 : start+0.05))
        guard slider.percent.stringValue != previousText, root.window?.firstResponder === previousFocus,
              draft.cat == expected else { exit(64) }
        var values = Set<String>()
        for i in 0...100 {
            slider.mouseDragged(with:event(.leftMouseDragged,CGFloat(i)/100))
            values.insert(slider.percent.stringValue)
            guard draft.cat == expected else { exit(59) }
        }
        guard values.count > 80, slider.percent.stringValue == "100%" else { exit(60) }
        let end: CGFloat = start > 0.5 ? 0 : 1
        slider.mouseUp(with:event(.leftMouseUp,end))
        expected.personality[keyPath:field] = Float(end)
        guard draft.cat == expected, slider.focusRingType == .none, !slider.showsKeyboardFocus,
              root.window?.firstResponder === slider else { exit(61) }
        // 方向键可在鼠标松手后继续微调。下一次点击或换行拖动时应立即清除提示。
        let key = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                                   windowNumber:root.window!.windowNumber,context:nil,characters:"",
                                   charactersIgnoringModifiers:"",isARepeat:false,keyCode:end == 0 ? 124 : 123)!
        slider.keyDown(with:key)
        expected.personality[keyPath:field] = end == 0 ? 0.01 : 0.99
        guard slider.showsKeyboardFocus, draft.cat == expected else { exit(66) }
        slider.mouseDown(with:event(.leftMouseDown,0.5))
        slider.mouseUp(with:event(.leftMouseUp,0.5))
        expected.personality[keyPath:field] = 0.5
        guard draft.cat == expected, !slider.showsKeyboardFocus else { exit(67) }
    }
    let first = sliders[0]
    guard first.accessibilityPerformIncrement(), draft.cat.personality.appetite == 0.51,
          first.accessibilityPerformDecrement(), draft.cat == expected else { exit(65) }
    print("verified first drag, switching, mouse release without rings, keyboard focus and 1% accessibility steps")
}

// 用测试进程内的拖放会话回放文件和图片两种来源。
private final class StudioDrop: NSObject, NSDraggingInfo {
    let draggingDestinationWindow: NSWindow?
    let draggingPasteboard: NSPasteboard
    init(_ window: NSWindow, _ board: NSPasteboard) {
        draggingDestinationWindow = window
        draggingPasteboard = board
    }
    let draggingLocation = NSPoint(x:530,y:371)
    let draggingSourceOperationMask: NSDragOperation = .copy
    let draggingSequenceNumber = 1
    let draggedImageLocation = NSPoint.zero
    var draggingSource: Any? { nil }
    var draggedImage: NSImage? { nil }
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func resetSpringLoading() {}
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey:Any] = [:], using block: (NSDraggingItem,Int,UnsafeMutablePointer<ObjCBool>) -> Void) {}
}

// Hit only our own NSButton, synchronously, with synthetic test data.
@MainActor
func verifyPractice(in window:NSWindow) {
    func locate(_ v:NSView) -> PracticeButton.Button? {
        if let button = v as? PracticeButton.Button { return button }
        for child in v.subviews {
            if let button = locate(child) { return button }
        }
        return nil
    }
    guard let root=window.contentView, let button=locate(root),
          let practice=button.practice, !practice.active else { exit(14) }
    func send(_ code:UInt16, _ character:String) {
        let e=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
              windowNumber:window.windowNumber,context:nil,characters:character,
              charactersIgnoringModifiers:character,isARepeat:false,keyCode:code)!
        button.keyDown(with:e)
    }
    let examples:[(UInt16,String,UInt8)] = [(12,"q",17),(0,"拼",1),(6,"z",26),(35,"p",16),
        (49," ",KeyLayout.space),(36,"\r",KeyLayout.enter)]
    for (code,character,id) in examples {
        button.toggle()
        guard practice.active, window.firstResponder === button else { exit(15) }
        _=practice.sample(0)
        send(code,character)
        let p=practice.sample(TinyKeyboard.contact)
        let board=p.activity.keyboard
        let hand = KeyLayout.key(id)?.paw ?? 0
        guard board.press[hand] == 1, board.targets[hand] == (KeyLayout.key(id)?.center ?? KeyLayout.bar)
            else { exit(16) }
        send(53,"")
        guard !practice.active && practice.sample(0).activity.keyboard.bubbles.isEmpty else { exit(17) }
    }
    print("Focused practice Q/A/Z/P/Space/Return, composition and Esc passed")
}

// 只向当前进程发送组合键样本。用 QA 自己的应用标识触发真实的运行应用匹配。
@MainActor
func verifyOffice(_ prefs: Preferences, pet: Desktop, settings: NSWindow, guarding guarder: DeskGuard,
                  toggle: () -> Void) async {
    do {
        func sample(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags) -> ShortcutBinding? {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:modifiers,timestamp:0,
                windowNumber:settings.windowNumber,context:nil,characters:"p",charactersIgnoringModifiers:"p",
                isARepeat:false,keyCode:code)!
            return ShortcutBinding.recorded(event)
        }
        guard sample(35,[]) == nil, sample(53,.command) == nil,
              let binding = sample(35,[.command,.shift]), binding.keyCode == 35, binding.modifiers == 768 else { exit(150) }
        prefs.desk.shortcutKey = binding
        prefs.desk.shortcut = true
        prefs.desk.lowPowerCap30 = true
        guard pet.qaRate(120,conserving:true) == 30, pet.qaRate(12,conserving:true) == 12,
              pet.qaRate(120,conserving:false) >= 60 else { exit(151) }
        let center = prefs.reminders
        let card = center.rules[1].message(at:Date())
        center.notify(card)
        try await Task.sleep(for:.seconds(1))
        guard pet.qaVisible, center.panel.isVisible else { exit(152) }
        if #available(macOS 14.4, *) { try await captureFrames([settings.windowNumber:"v26-office"]) }
        toggle()
        guard prefs.meetingManual, prefs.paused, !pet.qaVisible, !center.panel.isVisible else { exit(153) }
        center.reminderSound = true
        center.notify(CompanionMessage(source:"QA",title:"会议期间",body:"稍后显示",createdAt:Date()))
        try await Task.sleep(for:.milliseconds(650))
        guard !pet.qaVisible, !center.panel.isVisible, center.queue.active == card, center.queue.pending.count == 1 else { exit(154) }
        if #available(macOS 14.4, *) { try await captureFrames([settings.windowNumber:"v26-meeting"]) }
        var rules = DeskRules()
        rules.autoHideInMeeting = true
        rules.meetingList = [Bundle.main.bundleIdentifier!:"QA"]
        guard guarder.configure(rules), prefs.meetingAuto else { exit(155) }
        toggle()
        guard prefs.paused, !prefs.meetingManual, !pet.qaVisible else { exit(156) }
        center.reminderSound = false
        rules.meetingList = [:]
        guard guarder.configure(rules), !prefs.meetingAuto, !prefs.paused else { exit(157) }
        try await Task.sleep(for:.seconds(1))
        guard pet.qaVisible, pet.passesClicks, center.panel.isVisible, center.queue.active == card else { exit(158) }
        print("verified modified shortcut, Esc and bare key rejection, 30/12/high refresh, manual and automatic privacy, hidden card queue and resume")
        NSApp.terminate(nil)
    } catch { print("Office QA",error); exit(159) }
}
