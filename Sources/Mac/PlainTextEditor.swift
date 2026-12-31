import AppKit
import SwiftUI

// 保留 JSON 直引号、分享码中的连字符和多行原文。
struct PlainTextEditor: NSViewRepresentable {
    final class Controller {
        fileprivate weak var editor: Editor?

        @discardableResult func paste(replaceAll: Bool = false) -> Bool {
            guard let editor, editor.isEditable else { return false }
            editor.window?.makeFirstResponder(editor)
            guard let value = editor.editingPasteboard.string(forType:.string), !value.isEmpty else { return false }
            if replaceAll { editor.selectAll(nil) }
            editor.pasteAsPlainText(nil)
            return true
        }
    }

    @Binding var text: String
    let label: String
    var autofocus = true
    var controller: Controller? = nil

    // 从性格页切换时，SwiftUI 可能先创建编辑器再将它装入窗口。
    final class Editor: NSTextView {
        var autofocus = true
        // 独立的撤销栈避免导入弹窗与外层草稿、同窗其他输入框共用编辑记录。
        private let history = UndoManager()
        override var undoManager: UndoManager? { history }

        // QA 注入私有粘贴板，按键、文本替换和撤销仍走同一条原生编辑路径。
        var editingPasteboard: NSPasteboard = .general

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let flags = event.modifierFlags.intersection([.command,.shift,.control,.option])
            guard window?.firstResponder === self, flags == .command || flags == [.command,.shift] else {
                return super.performKeyEquivalent(with:event)
            }
            let key = event.charactersIgnoringModifiers?.lowercased()
            if key == "z" {
                if flags.contains(.shift) { redo(nil) }
                else { undo(nil) }
                return true
            }
            guard flags == .command else { return super.performKeyEquivalent(with:event) }
            switch key {
            case "a": selectAll(nil)
            case "c": copy(nil)
            case "x": cut(nil)
            case "v": pasteAsPlainText(nil)
            default: return super.performKeyEquivalent(with:event)
            }
            return true
        }

        // 直接调用撤销管理器后同步 SwiftUI 绑定，否则文字恢复了，导入按钮仍可能禁用。
        @objc func undo(_ sender: Any?) {
            history.undo()
            didChangeText()
        }

        @objc func redo(_ sender: Any?) {
            history.redo()
            didChangeText()
        }

        override func copy(_ sender: Any?) {
            guard selectedRange().length > 0 else { return }
            editingPasteboard.clearContents()
            editingPasteboard.setString((string as NSString).substring(with:selectedRange()),forType:.string)
        }

        override func cut(_ sender: Any?) {
            guard isEditable, selectedRange().length > 0 else { return }
            copy(sender)
            replaceSelection(with:"")
        }

        override func paste(_ sender: Any?) { pasteAsPlainText(sender) }

        override func pasteAsPlainText(_ sender: Any?) {
            guard isEditable, let value = editingPasteboard.string(forType:.string) else { return }
            replaceSelection(with:value)
        }

        private func replaceSelection(with value: String) {
            // 动画窗口持续刷新时，同一轮 RunLoop 可能合并多次编辑。剪切和粘贴各自可撤销。
            breakUndoCoalescing()
            history.groupsByEvent = false
            history.beginUndoGrouping()
            insertText(value,replacementRange:selectedRange())
            history.endUndoGrouping()
            history.groupsByEvent = true
            breakUndoCoalescing()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard autofocus, window != nil else { return }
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
        let editor = scroll.documentView as! Editor
        editor.autofocus = autofocus
        editor.isRichText = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.allowsUndo = true
        editor.font = .monospacedSystemFont(ofSize:12,weight:.regular)
        editor.textContainerInset = NSSize(width:4,height:7)
        editor.setAccessibilityLabel(label)
        editor.delegate = context.coordinator
        controller?.editor = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let editor = scroll.documentView as! Editor
        controller?.editor = editor
        if !editor.hasMarkedText(), editor.string != text { editor.string = text }
    }
}
