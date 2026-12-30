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
    case awaitingKey = "可显示字母，等待按键"
    case timeout = "编辑区响应超时，仅跟随节奏"
    case noFocus = "当前没有输入焦点，仅跟随节奏"
    case password = "密码框，已暂停跟打"
    case noTrust = "需要辅助功能授权"
    case restricted = "受保护的应用或输入框，仅跟随节奏"
    case secure = "安全输入已暂停跟打"
    case unsupported = "无法确认输入区域，仅跟随节奏"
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
    // A counter tick and a delayed AppKit callback can describe the same
    // press. Keep timing and a count only. A real callback takes priority
    // over an anonymous beat while it is still in transit.
    struct CallbackWindow {
        private var last: TimeInterval = -1
        private var waiting: (deadline: CFTimeInterval, total: UInt32)?

        mutating func accept(_ timestamp: TimeInterval) -> Bool {
            guard timestamp > last else { return false }
            last = timestamp
            waiting = nil
            return true
        }
        mutating func recovered(at time: TimeInterval) {
            last = max(last,time)
            waiting = nil
        }
        mutating func deferRhythm(at time: CFTimeInterval, total: UInt32) {
            waiting = (time+0.095,total)
        }
        mutating func due(at time: CFTimeInterval, total: UInt32) -> Bool {
            guard let beat = waiting else { return false }
            if total != beat.total { waiting = nil; return false }
            guard time >= beat.deadline else { return false }
            waiting = nil
            return time-beat.deadline < 0.06
        }
    }
    private var callbacks = CallbackWindow()
    private var nextSample: CFTimeInterval = 0
    private var nextLocation: CFTimeInterval = 0
    private var nextFocus: CFTimeInterval = 0
    // All animation targets stay on the main thread. The AX worker only
    // needs the PID, a ticket and the remaining time budget.
    enum Purpose {
        case refresh
        case strike(UInt8, Bool)
        case missed(PendingBeat, UInt32)

        var letter: Bool {
            if case .strike(let id,_) = self { return (1...26).contains(id) }
            return false
        }
    }

    // A second tap must not invalidate the result for a tap already being
    // checked. Keep one next animation, never events, text or a key history.
    struct FocusChecks {
        struct Ticket {
            let id: UInt64
            let expires: CFTimeInterval
        }
        private var serial: UInt64 = 0
        private var checking: Purpose?
        private var next: (purpose: Purpose, expires: CFTimeInterval)?
        var busy: Bool { checking != nil }
        var hasQueuedStrike: Bool { next != nil }

        mutating func submit(_ purpose: Purpose, at now: CFTimeInterval) -> Ticket? {
            let expires = now + Typing.checkLifetime
            if busy {
                guard case .strike = purpose else { return nil }
                // An IME space can arrive before the last letter clears AX.
                if next?.purpose.letter == true && !purpose.letter { return nil }
                next = (purpose,expires)
                return nil
            }
            return begin(purpose,expires:expires)
        }

        private mutating func begin(_ purpose: Purpose, expires: CFTimeInterval) -> Ticket {
            serial &+= 1
            checking = purpose
            return Ticket(id:serial,expires:expires)
        }

        mutating func take(_ ticket: Ticket) -> Purpose? {
            guard serial == ticket.id else { return nil }
            defer { checking = nil }
            return checking
        }

        mutating func resume(at now: CFTimeInterval) -> Ticket? {
            guard !busy, let queued = next else { return nil }
            next = nil
            guard now < queued.expires else { return nil }
            return begin(queued.purpose,expires:queued.expires)
        }

        mutating func cancel() {
            serial &+= 1
            checking = nil
            next = nil
        }
    }
    private let focusQueue = DispatchQueue(label:"local.mikan.editor",qos:.userInitiated)
    private var editor: AXUIElement?
    private var checks = FocusChecks()
    private var keyboardActive = false
    private var strictInput = true
    // One AX lookup may cross an IME update. Reserve time for both role
    // calls without extending the much shorter held-key sampling window.
    static let checkLifetime: CFTimeInterval = 0.15
    private var front: pid_t?
    private var caret: V2?
    private var protected = false

    private static func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,attribute as CFString,&value) == .success else { return nil }
        return value
    }

    // Windowless Finder containers require a separate desktop check below.
    // Never trust a generic window, web area or group as an ordinary editor.
    private static let containers = [kAXScrollAreaRole,kAXListRole,kAXGridRole,kAXGroupRole]
    private static let nonEditors = [kAXButtonRole,kAXCheckBoxRole,kAXRadioButtonRole,kAXStaticTextRole,kAXImageRole]

    static func classify(role: String?, subrole: String?, geometryOnly: Bool = false,
                         strictInput: Bool = true, finderDesktop: Bool = false) -> LetterState? {
        if subrole == kAXSecureTextFieldSubrole || role == kAXSecureTextFieldSubrole { return .password }
        if role == kAXTextAreaRole || (geometryOnly && role == kAXTextFieldRole) { return nil }
        guard !strictInput, !geometryOnly, let role else { return .unsupported }
        if role == kAXTextFieldRole && (subrole == nil || subrole == kAXSearchFieldSubrole) { return nil }
        if subrole == nil && nonEditors.contains(role) { return nil }
        if finderDesktop && containers.contains(role) && (subrole == nil || subrole == "AXDesktop") { return nil }
        return .unsupported
    }

    enum Focus {
        case editor(AXUIElement), surface(AXUIElement), blocked(LetterState)
        var field: AXUIElement? {
            switch self {
            case .editor(let field), .surface(let field): return field
            case .blocked: return nil
            }
        }
        var reason: LetterState? {
            if case let .blocked(reason) = self { return reason }
            return nil
        }
    }

    private func denied(_ app: NSRunningApplication? = NSWorkspace.shared.frontmostApplication,
                        geometryOnly: Bool = false) -> LetterState? {
        guard !IsSecureEventInputEnabled() else { return .secure }
        guard AXIsProcessTrusted() else { return .noTrust }
        guard let app, app.processIdentifier != getpid(),
              geometryOnly || app.processIdentifier == front, let id = app.bundleIdentifier?.lowercased(),
              !["terminal","iterm","wezterm","kitty","alacritty","ghostty","warp","1password","keychain",
                "passwords","bitwarden","keepass","lastpass"].contains(where: id.contains) else { return .restricted }
        return nil
    }

    private func focus(geometryOnly: Bool = false) -> Focus {
        let app = NSWorkspace.shared.frontmostApplication
        if let reason = denied(app,geometryOnly:geometryOnly) { return .blocked(reason) }
        guard let pid = app?.processIdentifier else { return .blocked(.noFocus) }
        return Self.readFocus(pid,geometryOnly:geometryOnly,timeout:0.006)
    }

    private static func readFocus(_ pid: pid_t, geometryOnly: Bool, timeout: Float,
                                  until expires: CFTimeInterval? = nil,
                                  strictInput: Bool = true, finder: Bool = false) -> Focus {
        let process = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(process,timeout)
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(process,kAXFocusedUIElementAttribute as CFString,&focused)
        if status == .cannotComplete { return .blocked(.timeout) }
        if status == .noValue { return .blocked(.noFocus) }
        guard status == .success, let raw = focused,
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return .blocked(.unsupported) }
        let field = raw as! AXUIElement
        let remaining = expires.map { Float($0-CACurrentMediaTime()) } ?? timeout
        guard remaining > 0 else { return .blocked(.timeout) }
        AXUIElementSetMessagingTimeout(field,min(timeout,remaining))
        // Query both attributes in one round trip, including during IME composition.
        var attributes: CFArray?
        let keys = [kAXRoleAttribute, kAXSubroleAttribute] as CFArray
        let readStatus = AXUIElementCopyMultipleAttributeValues(field,keys,[],&attributes)
        if readStatus == .cannotComplete { return .blocked(.timeout) }
        guard readStatus == .success, let pair = attributes as? [Any], pair.count == 2 else { return .blocked(.unsupported) }
        let subrole = pair[1] as? String
        if subrole == kAXSecureTextFieldSubrole { return .blocked(.password) }
        // Combining the requests can return an error in a single slot.
        // An absent optional subrole is normal. A timed-out one is not.
        if let reason = Self.roleFailure(pair[0] as CFTypeRef) ?? Self.roleFailure(pair[1] as CFTypeRef) {
            return .blocked(reason)
        }
        guard let role = pair[0] as? String, pair[1] is String || pair[1] is NSNull ||
              CFGetTypeID(pair[1] as CFTypeRef) == AXValueGetTypeID() else { return .blocked(.unsupported) }
        var desktop = false
        if finder && !strictInput && !geometryOnly && containers.contains(role), let expires {
            // A missing *focus* never grants access. Require a focused Finder
            // surface and explicit absence of both its window and a focused window.
            func noWindow(_ element: AXUIElement, _ attribute: String) -> Bool {
                let budget = Float(expires-CACurrentMediaTime())
                guard budget > 0 else { return false }
                AXUIElementSetMessagingTimeout(element,min(budget,timeout))
                var window: CFTypeRef?
                return AXUIElementCopyAttributeValue(element,attribute as CFString,&window) == .noValue
            }
            desktop = noWindow(field,kAXWindowAttribute) && noWindow(process,kAXFocusedWindowAttribute)
        }
        if let reason = classify(role:role,subrole:subrole,geometryOnly:geometryOnly,
                                 strictInput:strictInput,finderDesktop:desktop) { return .blocked(reason) }
        return role == kAXTextAreaRole || role == kAXTextFieldRole ? .editor(field) : .surface(field)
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
        if let reason = denied() { reject(reason); return }
        // A late duplicate must not consume the next pending beat.
        // NSEvent timestamps and systemUptime both use seconds since boot.
        guard callbacks.accept(event.timestamp) else { return }
        count = CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
        pendingBeat = nil
        guard !event.isARepeat,
              event.modifierFlags.intersection([.command,.option,.control]).isEmpty else { return }
        guard editor != nil else { return }
        if event.modifierFlags.contains(.function) && Self.nonLetter(event.keyCode) == nil { return }
        // Only an animation target survives this callback. The active
        // editor must be verified again before it reaches either paw.
        check(.strike(Self.liveKey(code:event.keyCode),event.modifierFlags.contains(.shift)))
    }

    private func reject(_ reason: LetterState) {
        let hadEditor = editor != nil
        stopLetters()
        caret = nil
        if hadEditor { clear?() }
        protectFocus(reason)
        state = reason
    }

    // During composition an editor can be busy with the candidate window
    // for longer than a frame. Never wait for that IPC on the render thread.
    private func check(_ purpose: Purpose) {
        if let reason = denied() { reject(reason); return }
        if let ticket = checks.submit(purpose,at:CACurrentMediaTime()) { verify(ticket) }
    }

    // A composing editor may briefly block its AX queue. Only a transport
    // timeout is retryable. Both attempts share the original expiry.
    static func verifiedFocus(until expires: CFTimeInterval,
                              clock: () -> CFTimeInterval = CACurrentMediaTime,
                              read: (Float) -> Focus) -> Focus {
        for attempt in 0...1 {
            let budget = expires-clock()
            guard budget > 0 else { break }
            let result = read(Float(min(0.090,budget)))
            if result.reason != .timeout || attempt == 1 { return result }
        }
        return .blocked(.timeout)
    }

    private func verify(_ ticket: FocusChecks.Ticket) {
        guard let pid = front else { checks.cancel(); return }
        let strict = strictInput
        let app = NSWorkspace.shared.frontmostApplication
        let finder = !strict && app?.processIdentifier == pid && app?.bundleIdentifier == "com.apple.finder"
        nextFocus = CACurrentMediaTime() + 0.15
        focusQueue.async { [weak self] in
            let current = Self.verifiedFocus(until:ticket.expires) { limit in
                guard !IsSecureEventInputEnabled() else { return .blocked(.secure) }
                guard AXIsProcessTrusted() else { return .blocked(.noTrust) }
                return Self.readFocus(pid,geometryOnly:false,timeout:limit,until:ticket.expires,
                                      strictInput:strict,finder:finder)
            }
            DispatchQueue.main.async { [weak self] in
                self?.complete(current,ticket:ticket)
            }
        }
    }

    static func sameEditor(_ old: AXUIElement?, _ current: AXUIElement?) -> Bool {
        guard let old, let current else { return false }
        return CFEqual(old,current)
    }

    private func complete(_ current: Focus, ticket: FocusChecks.Ticket) {
        guard let purpose = checks.take(ticket) else { return }
        defer {
            // A new strike requires a focus check that started after it.
            if let next = checks.resume(at:CACurrentMediaTime()) { verify(next) }
        }
        if let reason = denied() { reject(reason); return }
        let now = CACurrentMediaTime()
        guard let field = current.field, now < ticket.expires, observer == nil || Self.sameEditor(editor,field) else {
            // The global counter may have been consumed before the focus
            // changed. Keep the rhythm, never the stroke's identity.
            let anonymous: Bool
            switch purpose {
            case .strike: anonymous = true
            case .missed(let pending,_): anonymous = pendingBeat?.at == pending.at
            case .refresh: anonymous = checks.hasQueuedStrike
            }
            reject(current.reason ?? (now >= ticket.expires ? .timeout : .noFocus))
            if anonymous && !protected { beat?(nil,0,false) }
            return
        }
        if observer == nil {
            guard case .refresh = purpose else { return }
            editor = field
            // Do not accept a delayed event from a previous field/session.
            callbacks.recovered(at:ProcessInfo.processInfo.systemUptime)
            observer = NSEvent.addGlobalMonitorForEvents(matching:.keyDown) { [weak self] in self?.event($0) }
            if observer == nil { editor = nil; state = .unavailable }
            else { state = .awaitingKey }
            return
        }
        switch purpose {
        case .refresh: return
        case .strike(let key,let shift):
            if case .surface = current {
                caret = nil
            } else if now >= nextLocation {
                AXUIElementSetMessagingTimeout(field,0.006)
                caret = insertionPoint(field)
                nextLocation = now + 0.44
            }
            if let reason = denied() { reject(reason); return }
            guard CACurrentMediaTime() < ticket.expires else {
                reject(.timeout)
                beat?(nil,0,false)
                return
            }
            state = (1...26).contains(key) ? .working : key == 0 ? .rhythm : .otherKey
            beat?(caret,key,shift)
        case .missed(let pending,let total):
            // The normal event may have arrived while this AX lookup ran.
            guard pendingBeat?.at == pending.at else { return }
            pendingBeat = nil
            guard total == CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown) else { return }
            guard pending.maySample(at:now,focus:field,
                                    sameApp:NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                                    secure:IsSecureEventInputEnabled()) else {
                callbacks.deferRhythm(at:pending.at,total:total)
                return
            }
            recover(total,at:pending.at)
        }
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
        editor = nil
        checks.cancel()
        pendingBeat = nil
        callbacks = CallbackWindow()
    }

    func stop() {
        stopLetters()
        state = .waiting
        count = nil
        nextSample = 0
        keyboardActive = false
        nextLocation = 0
        nextFocus = 0
        protectFocus(nil)
        front = nil
        caret = nil
        endInput?()
    }

    func poll(now: CFTimeInterval, enabled: Bool, letters: Bool, showing: Bool,
              beatsOnly: Bool = false, strictInput: Bool = true) {
        guard enabled else {
            if count != nil { stop() }
            return
        }
        let active = letters && showing && !beatsOnly
        if active != keyboardActive || self.strictInput != strictInput {
            if keyboardActive { stopLetters(); clear?() }
            self.strictInput = strictInput
            keyboardActive = active
            nextFocus = 0
            nextSample = 0
            nextLocation = 0
            caret = nil
        }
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
        if active && !protected {
            if callbacks.due(at:now,total:total), observer != nil {
                if let reason = denied() { reject(reason); return }
                state = .rhythm
                beat?(nil,0,false)
            }
            // A counter tick can precede its AppKit callback. Do not ask
            // the composing editor twice or tear down the monitor mid-key.
            if tapped && observer != nil {
                pendingBeat = PendingBeat(at:now,previous:previous,total:total,field:editor,
                                          flags:NSEvent.modifierFlags)
                if pendingBeat == nil && NSEvent.modifierFlags.intersection(Self.shortcuts).isEmpty {
                    callbacks.deferRhythm(at:now,total:total)
                }
            } else if let pending = pendingBeat {
                if now-pending.at >= 0.095 {
                    pendingBeat = nil
                    callbacks.deferRhythm(at:pending.at,total:total)
                } else if now-pending.at >= 0.016 && !checks.busy {
                    check(.missed(pending,total))
                }
            } else if !checks.busy && (now >= nextFocus || (tapped && observer == nil)) {
                check(.refresh)
            }
            if tapped && observer == nil && !protected { beat?(nil,0,false) }
            return
        }
        // The default path, including the first beats before a keyboard
        // appears, uses only the count and optional caret geometry.
        if now >= nextFocus || tapped {
            nextFocus = now + (protected ? 0.15 : 0.38)
            let current = focus()
            protectFocus(current.reason)
            if protected { return }
            if current.field == nil { caret = nil }
            if tapped && now >= nextLocation {
                nextLocation = now + 0.44
                caret = current.field.flatMap(insertionPoint)
            }
        }
        if tapped && !protected { beat?(caret,0,false) }
    }

    private func recover(_ total: UInt32, at time: CFTimeInterval) {
        // No fallback for denied access. Sample at most once per missed
        // beat, never on idle frames. A chord or a released key is ambiguous.
        let flags = NSEvent.modifierFlags
        guard CGPreflightListenEventAccess(), AXIsProcessTrusted(),
              let id = Self.singleHeldLetter(flags:flags,isDown: {
                  CGEventSource.keyState(.combinedSessionState,key:$0)
              }) else {
            callbacks.deferRhythm(at:time,total:total)
            return
        }
        guard !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
              total == CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
              else { clear?(); return }
        callbacks.recovered(at:ProcessInfo.processInfo.systemUptime)
        state = .heldLetter
        beat?(caret,id,flags.contains(.shift))
    }
}
