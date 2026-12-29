import AppKit
import SwiftUI

private struct BubbleCard: View {
    let message: CompanionMessage
    let count: Int
    let perform: (Bool) -> Void

    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:6) {
                Label(message.source,systemImage:message.sticky ? "bell.fill" : "pawprint.fill")
                    .font(.system(size:11,weight:.semibold)).lineLimit(1)
                    .foregroundStyle(message.sticky ? accent : teal)
                    .padding(.horizontal,9).padding(.vertical,4)
                    .background((message.sticky ? accent : teal).opacity(0.11),in:Capsule())
                Spacer(minLength:4)
                if count > 0 {
                    Text("还有 \(count) 条").font(.caption).foregroundStyle(ink.opacity(0.66)).fixedSize()
                }
            }
            VStack(alignment:.leading,spacing:4) {
                Text(message.title).font(.system(size:16,weight:.bold)).lineLimit(2)
                if !message.body.isEmpty {
                    Text(message.body).font(.system(size:13)).lineSpacing(2).lineLimit(4)
                        .fixedSize(horizontal:false,vertical:true).help(message.body)
                }
            }
            HStack(spacing:11) {
                Button("✓ 已完成") { perform(false) }
                    .buttonStyle(.borderedProminent).tint(teal)
                Button("\(message.effectiveSnoozeMinutes) 分钟后") { perform(true) }.buttonStyle(.borderless)
                Spacer(minLength:0)
                if let callback = message.callbackURL, CompanionMessage.allowedCallback(callback) {
                    Button("跳转会话 ↗") { NSWorkspace.shared.open(callback) }
                        .buttonStyle(.borderless).foregroundStyle(teal).help(callback.absoluteString)
                }
            }.font(.system(size:12,weight:.medium)).controlSize(.small)
        }
        .padding(.horizontal,17).padding(.vertical,14).frame(width:332,alignment:.leading)
        .foregroundStyle(ink)
        .background(RoundedRectangle(cornerRadius:19).fill(Color(red:1,green:0.971,blue:0.9)))
        .overlay(RoundedRectangle(cornerRadius:19).strokeBorder(.white,lineWidth:3))
        .environment(\.colorScheme,.light)
    }
}

private final class BubbleHost: NSHostingView<BubbleCard> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class BubblePanel: NSPanel {
    private var shown: CompanionMessage?
    private var pending = 0
    var respond: ((CompanionMessage,Bool) -> Void)?

    init() {
        super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        isExcludedFromWindowsMenu = true
        isRestorable = false
    }

    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }

    func hide() {
        if isVisible { orderOut(nil) }
        shown = nil
    }

    func display(_ message: CompanionMessage, count: Int, at anchor: V2, pinned: Bool, onTop: Bool, screen: NSScreen) {
        if shown != message || pending != count {
            shown = message
            pending = count
            let view = BubbleHost(rootView:BubbleCard(message:message,count:count) { [weak self] snooze in
                self?.respond?(message,snooze)
            })
            contentView = view
            setContentSize(view.fittingSize)
        }
        let visible = screen.visibleFrame.insetBy(dx:12,dy:12)
        // 桌面跟随时，指针接近按钮就暂时固定卡片，避免猫把按钮带走。
        if !pinned && !onTop && isVisible && visible.contains(frame) &&
            frame.insetBy(dx:-38,dy:-38).contains(NSEvent.mouseLocation) { return }
        let right = visible.maxX - frame.width
        let upper = min(visible.maxY,screen.frame.maxY-screen.safeAreaInsets.top-12) - frame.height
        let x = pinned ? right : CGFloat(anchor.x) - (onTop ? frame.width/2 : 48)
        let y = pinned || onTop ? upper : CGFloat(anchor.y) + 8
        let point = NSPoint(x:max(visible.minX,min(x,right)),y:max(visible.minY,min(y,upper)))
        if frame.origin != point { setFrameOrigin(point) }
        if !isVisible { orderFrontRegardless() }
    }
}
