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

    final class Coordinator: NSObject, NSTextViewDelegate {
        let text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { text.wrappedValue = editor.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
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
        DispatchQueue.main.async { [weak editor] in
            guard let editor else { return }
            editor.window?.makeFirstResponder(editor)
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let editor = scroll.documentView as! NSTextView
        if !editor.hasMarkedText(), editor.string != text { editor.string = text }
    }
}
