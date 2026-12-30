import AppKit
import SwiftUI
import Carbon.HIToolbox

extension ShortcutBinding {
    static func recorded(_ event: NSEvent) -> ShortcutBinding? {
        guard event.keyCode != kVK_Escape else { return nil }
        let flags = event.modifierFlags
        var mask = 0, label = ""
        if flags.contains(.control) { mask |= controlKey; label += "⌃" }
        if flags.contains(.option) { mask |= optionKey; label += "⌥" }
        if flags.contains(.shift) { mask |= shiftKey; label += "⇧" }
        if flags.contains(.command) { mask |= cmdKey; label += "⌘" }
        guard mask != 0 else { return nil }
        let special = [kVK_Space:"Space", kVK_Return:"↩", kVK_Tab:"⇥", kVK_Delete:"⌫",
                       kVK_UpArrow:"↑", kVK_DownArrow:"↓", kVK_LeftArrow:"←", kVK_RightArrow:"→"]
        let text = event.charactersIgnoringModifiers?.uppercased() ?? ""
        let name = special[Int(event.keyCode)] ?? (text.isEmpty ? "Key \(event.keyCode)" : text)
        return ShortcutBinding(keyCode:UInt32(event.keyCode),modifiers:UInt32(mask),label:label+name)
    }
}

// 仅在点击录制后接收本窗口的下一次组合键，取消、切页或失焦立即卸载。
struct ShortcutRecorder: View {
    @Binding var binding: ShortcutBinding?
    @State private var observer: Any?
    @State private var invalid = false

    var body: some View {
        HStack(spacing:6) {
            Button(observer == nil ? (binding ?? .standard).label : tr(invalid ? "需修饰键" : "请按组合键")) {
                if observer != nil { stop(); return }
                observer = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { event in
                    guard event.window === NSApp.keyWindow else { return event }
                    if event.keyCode == kVK_Escape { stop(); return nil }
                    guard let captured = ShortcutBinding.recorded(event) else { invalid = true; return nil }
                    stop()
                    binding = captured
                    return nil
                }
            }.help(tr("点击录制，至少使用一个修饰键，按 Esc 取消。"))
            Button { stop(); binding = nil } label: { Image(systemName:"arrow.counterclockwise") }
                .help(tr("恢复默认快捷键")).accessibilityLabel(tr("恢复默认快捷键"))
        }.controlSize(.small)
            .onDisappear { stop() }
            .onReceive(NotificationCenter.default.publisher(for:NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func stop() {
        if let observer { NSEvent.removeMonitor(observer) }
        observer = nil
        invalid = false
    }
}
