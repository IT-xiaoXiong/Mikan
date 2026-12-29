import AppKit
import ApplicationServices
import Carbon.HIToolbox
import QuartzCore

// Only a reason for the most recent decision reaches Preferences, never the
// foreground application's name, an element identifier or a key.
enum LetterState: String {
    case waiting = "等待小键盘展开"
    case working = "已收到字母键"
    case heldLetter = "已识别按住的字母键"
    case otherKey = "收到空格或其他非字母键"
    case rhythm = "系统只提供了打字节奏"
    case awaitingKey = "多行编辑区就绪，等待字母键"
    case timeout = "编辑区响应超时，仅跟随节奏"
    case noFocus = "当前没有输入焦点，仅跟随节奏"
    case password = "密码框，已暂停跟打"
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
    var protect: ((Bool) -> Void)?
    var changed: ((LetterState) -> Void)?
    private var state = LetterState.waiting {
        didSet { if oldValue != state { changed?(state) } }
    }
    private var observer: Any?
    private var count: UInt32?
    // Match a delayed observer callback to its counter tick without
    // retaining the key. Dropped callbacks still animate the rhythm.
    struct PendingBeat {
        let at: CFTimeInterval
        private let field: AXUIElement

        init?(at: CFTimeInterval, previous: UInt32?, total: UInt32, field: AXUIElement?, flags: NSEvent.ModifierFlags) {
            guard let field, let previous, total &- previous == 1,
                  flags.intersection(Typing.shortcuts).isEmpty else { return nil }
            self.at = at
            self.field = field
        }

        func maySample(at now: CFTimeInterval, focus: AXUIElement?, sameApp: Bool, secure: Bool) -> Bool {
            guard !secure, sameApp, let focus, (0.016..<0.095).contains(now-at) else { return false }
            return CFEqual(field,focus)
        }
    }
    private var pendingBeat: PendingBeat?
    private var recoveredAt: TimeInterval = -1
    private var nextSample: CFTimeInterval = 0
    private var nextLocation: CFTimeInterval = 0
    private var nextFocus: CFTimeInterval = 0
    private var eligible = false
    private var front: pid_t?
    private var caret: V2?
    private var protected = false

    private static func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,attribute as CFString,&value) == .success else { return nil }
        return value
    }

    // Only the two role attributes are inspected. A failed read is never
    // permission to show letters. No selection or value is requested here.
    static func classify(role: String?, subrole: String?, geometryOnly: Bool = false) -> LetterState? {
        if subrole == kAXSecureTextFieldSubrole { return .password }
        if role == kAXTextAreaRole || (geometryOnly && role == kAXTextFieldRole) { return nil }
        return .unsupported
    }

    private func focus(geometryOnly: Bool = false) -> (field: AXUIElement?, reason: LetterState?) {
        guard !IsSecureEventInputEnabled() else { return (nil,.secure) }
        guard AXIsProcessTrusted() else { return (nil,.noTrust) }
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
              geometryOnly || app.processIdentifier == front, let id = app.bundleIdentifier?.lowercased(),
              !["terminal","iterm","wezterm","kitty","alacritty","ghostty","warp","1password","keychain",
                "passwords","bitwarden","keepass","lastpass"].contains(where: id.contains) else { return (nil,.restricted) }
        let process = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(process,0.006)
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(process,kAXFocusedUIElementAttribute as CFString,&focused)
        if status == .cannotComplete { return (nil,.timeout) }
        if status == .noValue { return (nil,.noFocus) }
        guard status == .success, let raw = focused,
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return (nil,.unsupported) }
        let field = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(field,0.006)
        // Query both attributes in one round trip, including during IME composition.
        var attributes: CFArray?
        let keys = [kAXRoleAttribute, kAXSubroleAttribute] as CFArray
        let readStatus = AXUIElementCopyMultipleAttributeValues(field,keys,[],&attributes)
        if readStatus == .cannotComplete { return (nil,.timeout) }
        guard readStatus == .success, let pair = attributes as? [Any], pair.count == 2 else { return (nil,.unsupported) }
        // Combining the requests can return an error in a single slot.
        // An absent optional subrole is normal. A timed-out one is not.
        if let reason = Self.roleFailure(pair[1] as CFTypeRef) { return (nil,reason) }
        if let reason = Self.classify(role:pair[0] as? String,subrole:pair[1] as? String,geometryOnly:geometryOnly) {
            return (nil,reason)
        }
        return (field,nil)
    }

    static func roleFailure(_ value: CFTypeRef) -> LetterState? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let box = value as! AXValue
        var failure = AXError.success
        guard AXValueGetType(box) == .axError, AXValueGetValue(box,.axError,&failure) else { return .unsupported }
        if failure == .attributeUnsupported || failure == .noValue { return nil }
        return failure == .cannotComplete ? .timeout : .unsupported
    }

    private func protectFocus(_ reason: LetterState?) {
        let enabled = reason == .password || reason == .secure
        guard enabled != protected else { return }
        protected = enabled
        stopLetters()
        caret = nil
        nextLocation = 0
        eligible = false
        endInput?()
        protect?(enabled)
        state = enabled ? (reason ?? .secure) : .waiting
    }

    // Optional fallback when the window top has no headroom. This path
    // asks for the outer rectangle only. It never prompts for permission
    // and does not make a single-line field eligible for letter input.
    func focusedBounds() -> V4? {
        guard let field=focus(geometryOnly:true).field,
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
        guard observer != nil else { return }
        // A late duplicate must not consume the next pending beat.
        // NSEvent timestamps and systemUptime both use seconds since boot.
        guard event.timestamp > recoveredAt else { return }
        count = CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
        pendingBeat = nil
        guard !event.isARepeat,
              event.modifierFlags.intersection([.command,.option,.control]).isEmpty else { return }
        let now = CACurrentMediaTime()
        // The periodic probe can start the observer, but cannot authorize a
        // key. Check the actual focus again for each event before decoding.
        let current = focus()
        guard let field = current.field else {
            protectFocus(current.reason)
            if let reason = current.reason { state = reason }
            stopLetters()
            eligible = false
            caret = nil
            clear?()
            if !protected && !IsSecureEventInputEnabled() { beat?(nil,0,false) }
            return
        }
        if now >= nextLocation {
            caret = insertionPoint(field)
            nextLocation = now + 0.44
        }
        guard !IsSecureEventInputEnabled() else { protectFocus(.secure); return }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == front else { clear?(); return }
        // For cross-app typing use the physical ANSI key only. Pinyin can
        // consume text events or replace them with a composition/candidate.
        // Never ask for characters, marked text, or the resulting word.
        let key = Self.liveKey(code:event.keyCode)
        if event.modifierFlags.contains(.function) && Self.nonLetter(event.keyCode) == nil { return }
        state = (1...26).contains(key) ? .working : key == 0 ? .rhythm : .otherKey
        beat?(caret,key,event.modifierFlags.contains(.shift))
    }

    private static let shortcuts: NSEvent.ModifierFlags = [.command,.option,.control,.function]

    static func singleHeldLetter(flags: NSEvent.ModifierFlags, isDown: (UInt16) -> Bool) -> UInt8? {
        guard flags.intersection(shortcuts).isEmpty else { return nil }
        var single: UInt8?
        for (code,id) in physical where isDown(code) {
            if single != nil { return nil }
            single = id
        }
        // Do not mistake a key still being released for an IME confirmation.
        guard single != nil, !compositionControls.contains(where:isDown) else { return nil }
        return single
    }

    private static let compositionControls = [kVK_Space,kVK_Return,kVK_ANSI_KeypadEnter,kVK_Tab,
        kVK_Delete,kVK_ForwardDelete,kVK_Escape,kVK_LeftArrow,kVK_RightArrow,kVK_UpArrow,kVK_DownArrow].map(UInt16.init)

    static func liveKey(code: UInt16) -> UInt8 {
        physical[code] ?? nonLetter(code) ?? 0
    }

    // Only our own focused practice button can use a local layout hint.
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
        pendingBeat = nil
        recoveredAt = -1
    }

    func stop() {
        stopLetters()
        state = .waiting
        count = nil
        nextSample = 0
        nextLocation = 0
        nextFocus = 0
        eligible = false
        protectFocus(nil)
        front = nil
        caret = nil
        endInput?()
    }

    func poll(now: CFTimeInterval, enabled: Bool, letters: Bool, showing: Bool, beatsOnly: Bool = false) {
        guard enabled else {
            if count != nil { stop() }
            return
        }
        if observer != nil && (!letters || !showing || beatsOnly) { stopLetters() }
        guard now >= nextSample else { return }
        nextSample = now + (letters && showing ? 0.014 : 0.046)
        let total = CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
        // In a menu-bar scene count beats only. Do not inspect other apps.
        let secure = IsSecureEventInputEnabled()
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // An app switch invalidates both the old editor and its event count.
        let previous = pid == front ? count : nil
        count = total
        if pid != front {
            front = pid
            caret = nil
            nextLocation = 0
            nextFocus = 0
            eligible = false
            stopLetters()
            endInput?()
        }
        if beatsOnly || pid == nil || pid == getpid() {
            if observer != nil { stopLetters() }
            protectFocus(nil)
            if beatsOnly && !secure && pid != nil && pid != getpid(), let previous, total > previous {
                for _ in 0..<min(6,total-previous) { beat?(nil,0,false) }
            }
            return
        }
        if secure {
            protectFocus(.secure)
            nextFocus = 0
            return
        }
        let tapped = previous != nil && previous != total
        // Detect entry even before the first key. An untrusted process can
        // still respect Secure Event Input and never asks for new permissions.
        let due = pendingBeat.map { now-$0.at >= 0.016 } ?? false
        var verifiedField: AXUIElement?
        if now >= nextFocus || tapped || due {
            nextFocus = now + (showing || protected ? 0.15 : 0.38)
            let current = focus()
            verifiedField = current.field
            protectFocus(current.reason)
            if protected { return }
            eligible = current.field != nil
            if !eligible {
                caret = nil
                if observer != nil { stopLetters() }
                if letters && showing { clear?() }
            }
            if letters && showing, let reason = current.reason { state = reason }
            if tapped && now >= nextLocation {
                nextLocation = now + 0.44
                caret = current.field.flatMap(insertionPoint)
            }
        }
        guard !protected else { return }
        let wantsObserver = letters && showing && eligible && AXIsProcessTrusted()
        if wantsObserver && observer == nil {
            observer = NSEvent.addGlobalMonitorForEvents(matching:.keyDown) { [weak self] in self?.event($0) }
            state = observer == nil ? .unavailable : .awaitingKey
            return
        } else if !wantsObserver && observer != nil {
            stopLetters()
            clear?()
        }
        guard observer != nil else {
            if tapped { beat?(caret,0,false) }
            return
        }
        if tapped {
            // Normal NSEvent delivery cancels this on the next run-loop turn.
            pendingBeat = PendingBeat(at:now,previous:previous,total:total,field:verifiedField,
                                      flags:NSEvent.modifierFlags)
            return
        }
        guard due, let pending = pendingBeat else { return }
        pendingBeat = nil
        guard pending.maySample(at:now,focus:verifiedField,
                                sameApp:NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                                secure:IsSecureEventInputEnabled()) else {
            clear?()
            return
        }
        // No fallback for denied access. Sample at most once per missed
        // beat, never on idle frames. A chord or a released key is ambiguous.
        let flags = NSEvent.modifierFlags
        guard CGPreflightListenEventAccess(), AXIsProcessTrusted(),
              let id = Self.singleHeldLetter(flags:flags,isDown: {
                  CGEventSource.keyState(.combinedSessionState,key:$0)
              }) else {
            state = .rhythm
            beat?(nil,0,false)
            return
        }
        guard !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
              total == CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
              else { clear?(); return }
        recoveredAt = ProcessInfo.processInfo.systemUptime
        state = .heldLetter
        beat?(caret,id,flags.contains(.shift))
    }
}
