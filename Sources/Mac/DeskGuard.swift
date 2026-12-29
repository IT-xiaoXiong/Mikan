import AppKit
import Carbon.HIToolbox

// Register just one OS shortcut. No general keyboard monitor or input
// permission is required for this optional control.
private final class HideShortcut {
    private var handler: EventHandlerRef?
    private var key: EventHotKeyRef?
    var action: (() -> Void)?

    func setEnabled(_ enabled: Bool) -> Bool {
        guard enabled else { clear(); return true }
        if key != nil { return true }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, ref in
            guard let ref, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                    nil,MemoryLayout<EventHotKeyID>.size,nil,&id) == noErr,
                  id.signature == 0x4D494B4E, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            Unmanaged<HideShortcut>.fromOpaque(ref).takeUnretainedValue().action?()
            return noErr
        },1,&type,Unmanaged.passUnretained(self).toOpaque(),&handler)
        guard result == noErr else { clear(); return false }
        let id = EventHotKeyID(signature:0x4D494B4E,id:1)
        guard RegisterEventHotKey(UInt32(kVK_ANSI_M),UInt32(controlKey|optionKey),id,
                                  GetApplicationEventTarget(),0,&key) == noErr else {
            clear()
            return false
        }
        return true
    }
    func clear() {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
        key = nil
        handler = nil
    }
    deinit { clear() }
}

final class DeskGuard: NSObject {
    private let shortcut = HideShortcut()
    private var timer: Timer?
    private var rules: DeskRules?
    var visibility: ((Bool) -> Void)?
    var toggle: (() -> Void)? { didSet { shortcut.action = toggle } }
    private var listening = false

    func configure(_ next: DeskRules) -> Bool {
        let available = shortcut.setEnabled(next.shortcut)
        guard next != rules else { return available }
        rules = next
        timer?.invalidate()
        timer = nil
        let hub = NSWorkspace.shared.notificationCenter
        if listening { hub.removeObserver(self) }
        listening = next.fullscreen || !next.applications.isEmpty
        guard listening else { visibility?(false); return available }
        for event in [NSWorkspace.didActivateApplicationNotification,NSWorkspace.activeSpaceDidChangeNotification,
                      NSWorkspace.didWakeNotification] {
            hub.addObserver(self,selector:#selector(refresh),name:event,object:nil)
        }
        // Fullscreen can change within the same application without any
        // activation event. App-only exclusions are entirely event driven.
        if next.fullscreen {
            let clock = Timer(timeInterval:0.8,repeats:true) { [weak self] _ in self?.refresh() }
            clock.tolerance = 0.12
            RunLoop.main.add(clock,forMode:.common)
            timer = clock
        }
        refresh()
        return available
    }

    @objc private func refresh() {
        guard let rules, let front=NSWorkspace.shared.frontmostApplication else { return }
        let id = front.bundleIdentifier
        if id == Bundle.main.bundleIdentifier { visibility?(false); return }
        let window = rules.fullscreen ? DesktopHints.bounds(of:front.processIdentifier) : nil
        let displays = window == nil ? [] : NSScreen.screens.map { screen -> V4 in
            let f=screen.frame
            return V4(Float(f.minX),Float(f.minY),Float(f.maxX),Float(f.maxY))
        }
        visibility?(rules.shouldHide(appID:id,window:window,displays:displays))
    }

    func stop() {
        shortcut.clear()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        timer?.invalidate()
        timer = nil
    }
}
