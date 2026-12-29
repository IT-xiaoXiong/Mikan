import AppKit
import SwiftUI
import UniformTypeIdentifiers

// 蜜柑没有常驻的“编辑”菜单。只在工坊文本框有焦点时转发标准编辑命令。
final class CatStudioWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        guard let editor = firstResponder as? NSTextView, flags == .command || flags == [.command,.shift]
        else { return super.performKeyEquivalent(with:event) }
        let key = event.charactersIgnoringModifiers?.lowercased()
        if key == "z" {
            if flags.contains(.shift) { editor.undoManager?.redo() }
            else { editor.undoManager?.undo() }
            return true
        }
        guard flags == .command else { return super.performKeyEquivalent(with:event) }
        switch key {
        case "a": editor.selectAll(nil)
        case "c": editor.copy(nil)
        case "x": editor.cut(nil)
        case "v": editor.pasteAsPlainText(nil)
        default: return super.performKeyEquivalent(with:event)
        }
        return true
    }
}

// 直接从拖放粘贴板读取 Finder 文件或图片字节，拖放会话结束后不再访问粘贴板。
final class CatStudioHost: NSHostingView<CatStudioView> {
    static let imageTypes = [NSPasteboard.PasteboardType.fileURL,.png,.tiff] +
        [UTType.jpeg,.heic,.webP,.gif,.image].map { NSPasteboard.PasteboardType($0.identifier) }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingPasteboard.availableType(from:Self.imageTypes) != nil else { return [] }
        rootView.draft.dropping = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { rootView.draft.dropping = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        rootView.draft.dropping = false
        let board = sender.draggingPasteboard
        let draft = rootView.draft
        if let path = board.string(forType:.fileURL), let url = URL(string:path), url.isFileURL {
            draft.sample(.file(url))
        } else if let type = board.availableType(from:Array(Self.imageTypes.dropFirst())), let data = board.data(forType:type) {
            draft.sample(.bytes(data))
        } else {
            draft.report("无法读取拖入的照片，请点击选择本地图片。",failed:true)
            return false
        }
        return true
    }
}

// 保留 JSON 直引号、分享码中的连字符和多行原文。
struct RecipeEditor: NSViewRepresentable {
    @Binding var text: String

    // 从性格页切换时，SwiftUI 可能先创建编辑器再将它装入窗口。
    final class Editor: NSTextView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { text.wrappedValue = editor.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = Editor.scrollableTextView()
        let editor = scroll.documentView as! NSTextView
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.allowsUndo = true
        editor.font = .monospacedSystemFont(ofSize:12,weight:.regular)
        editor.textContainerInset = NSSize(width:4,height:7)
        editor.setAccessibilityLabel("AI 回复或 MIKAN1- 分享码")
        editor.delegate = context.coordinator
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let editor = scroll.documentView as! NSTextView
        if !editor.hasMarkedText(), editor.string != text { editor.string = text }
    }
}

// 滑块和百分比在同一次 AppKit 拖动回调中更新，松手才把结果提交给 SwiftUI 草稿。
struct TraitSlider: NSViewRepresentable {
    let label: String
    @Binding var value: Float

    final class Control: NSSlider {
        let percent = NSTextField(labelWithString:"")
        private var value: Binding<Float>?
        private var thumbWidth: CGFloat?

        func sync(_ binding: Binding<Float>) {
            value = binding
            guard thumbWidth == nil else { return }
            if floatValue != binding.wrappedValue { floatValue = binding.wrappedValue }
            showPercent()
        }

        private func track(_ event: NSEvent) {
            guard let width = thumbWidth else { return }
            let x = convert(event.locationInWindow,from:nil).x
            let next = min(1,max(0,(x-width/2)/max(1,bounds.width-width)))
            guard doubleValue != next else { return }
            doubleValue = next
            showPercent()
        }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            thumbWidth = (cell as? NSSliderCell)?.knobRect(flipped:isFlipped).width ?? 18
            track(event)
        }

        override func mouseDragged(with event: NSEvent) { track(event) }

        override func mouseUp(with event: NSEvent) {
            track(event)
            thumbWidth = nil
            commit()
        }

        private func showPercent() {
            let text = "\(Int((floatValue*100).rounded()))%"
            if percent.stringValue != text { percent.stringValue = text }
        }

        // 键盘和辅助功能直接触发 action，不经过鼠标跟踪。
        @objc func changed() {
            showPercent()
            commit()
        }

        private func commit() {
            let rounded = (floatValue*100).rounded()/100
            if value?.wrappedValue != rounded { value?.wrappedValue = rounded }
        }
    }

    func makeCoordinator() -> Control { Control() }

    func makeNSView(context: Context) -> NSStackView {
        let slider = context.coordinator
        slider.setAccessibilityLabel(label)
        slider.minValue = 0
        slider.maxValue = 1
        slider.target = slider
        slider.action = #selector(Control.changed)
        slider.setContentHuggingPriority(.defaultLow,for:.horizontal)
        let name = NSTextField(labelWithString:label)
        name.widthAnchor.constraint(equalToConstant:44).isActive = true
        slider.percent.widthAnchor.constraint(equalToConstant:44).isActive = true
        slider.percent.alignment = .right
        slider.percent.font = .monospacedDigitSystemFont(ofSize:NSFont.systemFontSize,weight:.regular)
        let stack = NSStackView(views:[name,slider,slider.percent])
        stack.spacing = 12
        stack.orientation = .horizontal
        stack.alignment = .centerY
        return stack
    }

    func updateNSView(_ view: NSStackView, context: Context) {
        context.coordinator.sync($value)
    }
}
