import AppKit
import ScreenCaptureKit

// QA-only, compiled out of the desktop app. Only the test process's specified windows are eligible.
@available(macOS 14.4, *)
func captureOurWindows(_ windows: [Int:String]) {
    Task { @MainActor in
        do { try await captureFrames(windows) }
        catch { print("Window check",error) }
    }
}

@available(macOS 14.4, *)
@MainActor private func captureFrames(_ windows: [Int:String]) async throws {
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
        let img=try await SCScreenshotManager.captureImage(contentFilter:filter, configuration:configuration)
        let rep=NSBitmapImageRep(cgImage:img)
        let path=URL(fileURLWithPath:".build/\(name).png")
        guard let bytes = rep.representation(using:.png,properties:[:]) else { throw RenderError.buffer }
        try bytes.write(to:path)
        captured += 1
        print("sampled",name,img.width,img.height)
    }
    if captured != windows.count { throw RenderError.buffer }
}

// Feed AppKit's own queue only. Do not post to the session or change the system pointer.
@MainActor
func verifyEvents(_ pet:Desktop) {
    // Measure spacing from the preceding post. A slow application launch
    // must not put multiple independent clicks on the very same frame.
    @MainActor func post(_ i:Int) {
        DispatchQueue.main.asyncAfter(deadline:.now() + (i == 0 ? 0.95 : 0.71)) {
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
                let wheel=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:1,wheel1:39,wheel2:0,wheel3:0)!
                NSApp.postEvent(NSEvent(cgEvent:wheel)!,atStart:false)
            }
            if i < 3 { post(i + 1) }
            else { DispatchQueue.main.asyncAfter(deadline:.now()+1.07) { checkResults() } }
        }
    }
    @MainActor func checkResults() {
        print("AppKit inputs",pet.observed.sorted(),"pose responses",pet.responses.sorted())
        guard pet.observed==[0,1,2,3] && pet.responses==pet.observed else { pet.stop(); exit(4) }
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

// 使用独立临时套件模拟重启，工坊和菜单冒烟只操作当前 QA 进程。
@MainActor
func verifyStudio(_ prefs: Preferences, pet: Desktop, cats: NSMenu, settings: NSWindow, refresh: () -> Void) async {
    let store = prefs.customCats
    let suite = "local.mikan.studio.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName:suite)!
    defer { defaults.removePersistentDomain(forName:suite) }
    do {
        var cat = try store.importDraft(from:CustomCatRecipe.aiPromptTemplate.components(separatedBy:"示例").last!)
        cat = try store.importDraft(from:RecipeShareCode.encode(cat))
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
                  draft.cat.personality == cat.personality, draft.cat.hat == cat.hat else { exit(50) }
            draft.apply(cat)
            draft.report("")
        }
        print("verified Finder file and PNG drops on studio host")
        let stages: [(Demo,Int,String,Double)] = [(.play,0,"studio-appearance",1.1),(.nap,1,"studio-personality",2.4),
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
                guard let editor = find(NSTextView.self,in:host), editor.isEditable,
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
        try store.delete(draft.cat.id)
        refresh()
        guard cats.items.count == Coat.allCases.count, pet.options.customCatID == nil,
              pet.options.coat == .ginkgo, pet.framesSubmitted > 20 else { exit(45) }
        print("verified studio previews, cancel and deletion")
        NSApp.terminate(nil)
    } catch { print(error); exit(46) }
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
