import AppKit
import SwiftUI

// A visit never goes through CustomCatStore.save. Drop the editor (including
// its undo history) when the prompt closes, even if the window is reused.
final class GuestInvitation: NSWindow {
    private var invite: ((CustomCatRecipe) -> Bool)?

    func present(_ invite: @escaping (CustomCatRecipe) -> Bool) {
        self.invite = invite
        if !isVisible {
            title = tr("串门 5 分钟")
            isReleasedWhenClosed = false
            contentView = NSHostingView(rootView:GuestForm(submit:{ [weak self] text in
                self?.submit(text) ?? false
            },cancel:{ [weak self] in self?.close() }))
            center()
        }
        makeKeyAndOrderFront(nil)
    }

    func submit(_ text: String) -> Bool {
        guard text.utf8.count <= 65536, text.contains("MIKAN1-") || text.contains("MIKAN2-"),
              let cat = try? RecipeShareCode.importDraft(from:text), invite?(cat) == true else { return false }
        close()
        return true
    }

    override func close() {
        invite = nil
        contentView = nil
        super.close()
    }
}

private struct GuestForm: View {
    let submit: (String) -> Bool
    let cancel: () -> Void
    @State private var code = ""
    @State private var failed = false
    @State private var editor = PlainTextEditor.Controller()

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(tr("猫咪分享码")).font(.headline)
                Spacer()
                Button(tr("粘贴")) { _ = editor.paste(replaceAll:true) }.controlSize(.small)
            }
            PlainTextEditor(text:$code,label:tr("猫咪分享码"),controller:editor)
                .frame(height:90)
                .clipShape(RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).stroke(.secondary.opacity(0.3)).allowsHitTesting(false))
                .onChange(of:code) { _ in failed = false }
            Text(tr(failed ? "请检查猫咪分享码，并确认桌面陪伴已开启。" : "只来串门 5 分钟，不保存，也不更换你的猫。"))
                .font(.callout)
                .foregroundColor(failed ? .red : .secondary)
            HStack {
                Spacer()
                Button(tr("取消"),action:cancel).keyboardShortcut(.cancelAction)
                Button(tr("邀请串门")) { if !submit(code) { failed = true } }
                    .keyboardShortcut(.defaultAction).disabled(code.isEmpty)
            }
        }
        .padding(18)
        .frame(width:460)
    }
}
