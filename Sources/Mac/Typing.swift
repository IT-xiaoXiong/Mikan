import AppKit
import ApplicationServices
import Carbon.HIToolbox
import QuartzCore

// The default path samples only a counter. Letter events are opt-in, short
// lived, and scoped to the interval when the cat actually has its keyboard.
final class Typing {
    var beat: ((V2?, UInt8, Bool) -> Void)?
    var clear: (() -> Void)?
    var endInput: (() -> Void)?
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
    private func editor() -> AXUIElement? {
        guard !IsSecureEventInputEnabled(), AXIsProcessTrusted(),
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier == front, let id = app.bundleIdentifier?.lowercased(),
              !["terminal","iterm","wezterm","kitty","alacritty","ghostty","warp","1password","keychain",
                "passwords","bitwarden","keepass","lastpass"].contains(where: id.contains) else { return nil }
        let process = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(process,0.006)
        guard let raw = Self.read(process,kAXFocusedUIElementAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let field = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(field,0.006)
        guard Self.read(field,kAXRoleAttribute) as? String == kAXTextAreaRole,
              Self.read(field,kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { return nil }
        return field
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
        guard let field = editor() else {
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
        var key: UInt8 = cap ?? 0
        if cap == nil, let text = event.charactersIgnoringModifiers,
           text.utf8.count == 1, let byte = text.utf8.first {
            key = Self.letter(byte)
        }
        beat?(caret,key,event.modifierFlags.contains(.shift))
    }

    // Carbon key codes identify physical positions even with a different
    // input method. No number or punctuation text is needed or displayed.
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
            }
        } else if observer != nil {
            stopLetters()
            if showing { clear?() }
        }
        // Once the monitor owns the beat, do not race a real letter with
        // an anonymous tap from the counter on the preceding display tick.
        guard let previous, total != previous, observer == nil else { return }
        if now >= nextLocation {
            nextLocation = now + 0.44
            caret = editor().flatMap(insertionPoint)
        }
        beat?(caret,0,false)
    }
}
