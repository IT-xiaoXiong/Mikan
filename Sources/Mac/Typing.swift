import AppKit
import ApplicationServices
import Carbon.HIToolbox
import QuartzCore

// Only a reason for the most recent decision reaches Preferences, never the
// foreground application's name, an element identifier or a key.
enum LetterState: String {
    case waiting = "等待小键盘展开"
    case working = "已识别多行编辑区，字母可用"
    case noTrust = "需要辅助功能授权"
    case restricted = "受保护的应用或输入框，仅跟随节奏"
    case secure = "安全输入已暂停跟打"
    case unsupported = "未识别到多行编辑区，仅跟随节奏"
    case unavailable = "系统未能启动字母观察，仅跟随节奏"
}

// The default path samples only a counter. Letter events are opt-in, short
// lived, and scoped to the interval when the cat actually has its keyboard.
final class Typing {
    var beat: ((V2?, UInt8, Bool) -> Void)?
    var clear: (() -> Void)?
    var endInput: (() -> Void)?
    var changed: ((LetterState) -> Void)?
    private var state = LetterState.waiting {
        didSet { if oldValue != state { changed?(state) } }
    }
    private var observer: Any?
    private var count: UInt32?
    private var nextSample: CFTimeInterval = 0
    private var lastLetterEvent: CFTimeInterval = -1
    private var nextLocation: CFTimeInterval = 0
    private var checkFocusUntil: CFTimeInterval = 0
    private var front: pid_t?
    private var caret: V2?
    private var secure = false

    private static func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,attribute as CFString,&value) == .success else { return nil }
        return value
    }

    /// Never request AXValue, selected text or surrounding text. Unknown roles
    /// and single-line inputs are ineligible for visible characters.
    private func editor(report: Bool = false, geometryOnly: Bool = false) -> AXUIElement? {
        func reject(_ reason: LetterState) -> AXUIElement? {
            if report { state = reason }
            return nil
        }
        guard !IsSecureEventInputEnabled() else { return reject(.secure) }
        guard AXIsProcessTrusted() else { return reject(.noTrust) }
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
              geometryOnly || app.processIdentifier == front, let id = app.bundleIdentifier?.lowercased(),
              !["terminal","iterm","wezterm","kitty","alacritty","ghostty","warp","1password","keychain",
                "passwords","bitwarden","keepass","lastpass"].contains(where: id.contains) else { return reject(.restricted) }
        let process = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(process,0.006)
        guard let raw = Self.read(process,kAXFocusedUIElementAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return reject(.unsupported) }
        let field = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(field,0.006)
        guard Self.read(field,kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { return reject(.restricted) }
        let role = Self.read(field,kAXRoleAttribute) as? String
        guard role == kAXTextAreaRole || (geometryOnly && role == kAXTextFieldRole) else { return reject(.unsupported) }
        if report { state = .working }
        return field
    }

    // Optional fallback when the window top has no headroom. This path
    // asks for the outer rectangle only. It never prompts for permission
    // and does not make a single-line field eligible for letter input.
    func focusedBounds() -> V4? {
        guard let field=editor(geometryOnly:true),
              let location=Self.read(field,kAXPositionAttribute),
              let size=Self.read(field,kAXSizeAttribute),
              CFGetTypeID(location)==AXValueGetTypeID(), CFGetTypeID(size)==AXValueGetTypeID(),
              let top=NSScreen.screens.first?.frame.maxY else { return nil }
        var origin=CGPoint.zero, span=CGSize.zero
        guard AXValueGetValue(location as! AXValue,.cgPoint,&origin),
              AXValueGetValue(size as! AXValue,.cgSize,&span),
              span.width>=120, span.height>=12 else { return nil }
        return V4(Float(origin.x),Float(top-origin.y-span.height),
                  Float(origin.x+span.width),Float(top-origin.y))
    }

    private func insertionPoint(_ field: AXUIElement) -> V2? {
        guard let range = Self.read(field,kAXSelectedTextRangeAttribute),
              CFGetTypeID(range) == AXValueGetTypeID() else { return nil }
        var rect: CFTypeRef?
        var box = CGRect.zero
        guard AXUIElementCopyParameterizedAttributeValue(field,kAXBoundsForRangeParameterizedAttribute as CFString,
                                                         range,&rect) == .success,
              let raw = rect, CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(raw as! AXValue,.cgRect,&box),box.height > 0,box.height < 180,
              box.width <= 40, box.midX.isFinite, box.midY.isFinite,
              let top = NSScreen.screens.first?.frame.maxY else { return nil }
        return V2(Float(box.midX),Float(top-box.midY))
    }

    private func event(_ event: NSEvent) {
        guard observer != nil, !event.isARepeat,
              event.modifierFlags.intersection([.command,.option,.control]).isEmpty else { return }
        let now = CACurrentMediaTime()
        guard now-lastLetterEvent >= 0.067 else { return }
        lastLetterEvent = now
        // Resolve a single key only after checking focus for this event.
        guard let field = editor(report:true) else {
            clear?()
            caret = nil
            if !IsSecureEventInputEnabled() { beat?(nil,0,false) }
            return
        }
        if now >= nextLocation {
            caret = insertionPoint(field)
            nextLocation = now + 0.44
        }
        guard !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == front else { clear?(); return }
        // macOS includes the function flag on the arrow cluster.
        let cap = Self.nonLetter(event.keyCode)
        if event.modifierFlags.contains(.function) && cap == nil { return }
        let key = Self.resolve(code:event.keyCode,characters:cap == nil ? event.charactersIgnoringModifiers : nil)
        beat?(caret,key,event.modifierFlags.contains(.shift))
    }

    // Called only after a trusted focus check, or on a key delivered to our
    // own focused practice button. Do not decode or retain composition text.
    static func resolve(code: UInt16, characters: String?) -> UInt8 {
        if let cap = nonLetter(code) { return cap }
        if let text = characters, text.utf8.count == 1, let byte = text.utf8.first {
            let id = letter(byte)
            if id != 0 { return id }
        }
        return physical[code] ?? 0
    }

    // Carbon key codes identify physical positions even with a different
    // input method. No number or punctuation text is needed or displayed.
    static let physical: [UInt16:UInt8] = {
        let codes = [kVK_ANSI_A,kVK_ANSI_B,kVK_ANSI_C,kVK_ANSI_D,kVK_ANSI_E,kVK_ANSI_F,
                     kVK_ANSI_G,kVK_ANSI_H,kVK_ANSI_I,kVK_ANSI_J,kVK_ANSI_K,kVK_ANSI_L,
                     kVK_ANSI_M,kVK_ANSI_N,kVK_ANSI_O,kVK_ANSI_P,kVK_ANSI_Q,kVK_ANSI_R,
                     kVK_ANSI_S,kVK_ANSI_T,kVK_ANSI_U,kVK_ANSI_V,kVK_ANSI_W,kVK_ANSI_X,
                     kVK_ANSI_Y,kVK_ANSI_Z]
        return Dictionary(uniqueKeysWithValues:zip(codes.map(UInt16.init),UInt8(1)...26))
    }()
    private static let symbols: [UInt16:UInt8] = {
        let codes = [kVK_ANSI_Grave,kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,
                     kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9,kVK_ANSI_0,
                     kVK_ANSI_Minus,kVK_ANSI_Equal,kVK_ANSI_LeftBracket,kVK_ANSI_RightBracket,
                     kVK_ANSI_Backslash,kVK_ANSI_Semicolon,kVK_ANSI_Quote,kVK_ANSI_Comma,
                     kVK_ANSI_Period,kVK_ANSI_Slash]
        return Dictionary(uniqueKeysWithValues: zip(codes.map(UInt16.init),"`1234567890-=[]\\;',./".utf8))
    }()

    static func nonLetter(_ code: UInt16) -> UInt8? {
        switch Int(code) {
        case kVK_Space: return KeyLayout.space
        case kVK_Return, kVK_ANSI_KeypadEnter: return KeyLayout.enter
        case kVK_Delete, kVK_ForwardDelete: return KeyLayout.erase
        case kVK_Tab: return KeyLayout.tab
        case kVK_LeftArrow: return KeyLayout.left
        case kVK_RightArrow: return KeyLayout.right
        case kVK_UpArrow: return KeyLayout.up
        case kVK_DownArrow: return KeyLayout.down
        default: return symbols[code]
        }
    }

    static func letter(_ byte: UInt8) -> UInt8 {
        switch byte {
        case 65...90: return byte-64
        case 97...122: return byte-96
        default: return 0
        }
    }

    private func stopLetters() {
        if let observer { NSEvent.removeMonitor(observer) }
        observer = nil
    }

    func stop() {
        stopLetters()
        state = .waiting
        count = nil
        nextSample = 0
        nextLocation = 0
        checkFocusUntil = 0
        front = nil
        caret = nil
        endInput?()
    }

    func poll(now: CFTimeInterval, enabled: Bool, letters: Bool, showing: Bool, beatsOnly: Bool = false) {
        guard enabled else {
            if count != nil { stop() }
            return
        }
        if observer != nil && !showing { stopLetters() }
        guard now >= nextSample else { return }
        nextSample = now + 0.046
        let total = CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
        let previous = count
        count = total
        // Nothing can be on screen after the typing timeout and the board
        // fade. Idle samples only need the counter. Always refresh focus
        // before the next beat and while a monitor or bubble can be active.
        if previous != total || showing { checkFocusUntil = now + 3 }
        guard now < checkFocusUntil else { return }
        let isSecure = IsSecureEventInputEnabled()
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if isSecure != secure || front != pid {
            secure = isSecure
            front = pid
            caret = nil
            nextLocation = 0
            lastLetterEvent = -1
            stopLetters()
            endInput?()
        }
        if secure && letters { state = .secure }
        guard pid != nil && pid != getpid() && !secure else { return }
        if beatsOnly {
            // 顶部不查询编辑器，也不安装键盘事件监听。一次采样只需区分是否达到六拍。
            if let previous, total > previous {
                for _ in 0..<min(6,total-previous) { beat?(nil,0,false) }
            }
            return
        }
        if letters && showing && AXIsProcessTrusted() {
            if observer == nil {
                observer = NSEvent.addGlobalMonitorForEvents(matching:.keyDown) { [weak self] in self?.event($0) }
                if observer == nil { state = .unavailable }
            }
        } else if observer != nil {
            stopLetters()
            if showing { clear?() }
        }
        // Once the monitor owns the beat, do not race a real letter with
        // an anonymous tap from the counter on the preceding display tick.
        if letters && showing && !AXIsProcessTrusted() { state = .noTrust }
        guard let previous, total != previous, observer == nil else { return }
        if now >= nextLocation {
            nextLocation = now + 0.44
            caret = editor().flatMap(insertionPoint)
        }
        beat?(caret,0,false)
    }
}
