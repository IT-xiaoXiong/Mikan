import AppKit
import SwiftUI

private struct BubbleCard: View {
    let message: CompanionMessage
    let count: Int
    let perform: (Bool) -> Void

    var body: some View {
        let kind = message.cardKind
        let callback = message.callbackURL.flatMap { CompanionMessage.allowedCallback($0) ? $0 : nil }
        let approvalColor = Color(red:0.80,green:0.25,blue:0.10)
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:6) {
                Label(message.source,systemImage:message.sticky ? "bell.fill" : "pawprint.fill")
                    .font(.system(size:11,weight:.semibold)).lineLimit(1)
                    .foregroundStyle(message.sticky ? accent : teal)
                    .padding(.horizontal,9).padding(.vertical,4)
                    .background((message.sticky ? accent : teal).opacity(0.11),in:Capsule())
                if kind == .approval {
                    Text("等待审批").font(.system(size:11,weight:.bold)).fixedSize()
                        .foregroundStyle(.white).padding(.horizontal,9).padding(.vertical,4)
                        .background(approvalColor,in:Capsule())
                }
                Spacer(minLength:4)
                if count > 0 {
                    Text("还有 \(count) 条").font(.caption).foregroundStyle(ink.opacity(0.66)).fixedSize()
                }
                if kind == .announcement {
                    Button { perform(false) } label: {
                        Image(systemName:"xmark").font(.system(size:11,weight:.semibold))
                            .frame(width:22,height:22).background(ink.opacity(0.07),in:Circle())
                    }.buttonStyle(.plain).accessibilityLabel("关闭").help("关闭")
                }
            }
            VStack(alignment:.leading,spacing:4) {
                if (kind != .approval || message.title != "等待审批") &&
                    (message.title != message.source || message.body.isEmpty) {
                    Text(message.title).font(.system(size:16,weight:.bold)).lineLimit(2)
                }
                if !message.body.isEmpty {
                    Text(message.body).font(.system(size:13)).lineSpacing(2).lineLimit(4)
                        .fixedSize(horizontal:false,vertical:true).help(message.body)
                }
            }
            if kind != .announcement || callback != nil {
                HStack(spacing:11) {
                    if kind == .reminder {
                        Button("✓ 已完成") { perform(false) }.buttonStyle(.borderedProminent).tint(teal)
                        Button("\(message.effectiveSnoozeMinutes) 分钟后") { perform(true) }.buttonStyle(.borderless)
                    } else if kind == .notice || kind == .approval {
                        Button("知道了") { perform(false) }.buttonStyle(.bordered)
                    }
                    Spacer(minLength:0)
                    if let callback {
                        if kind == .approval {
                            Button { NSWorkspace.shared.open(callback) } label: {
                                Text("去审批 ↗").fontWeight(.semibold).foregroundStyle(.white)
                                    .padding(.horizontal,10).padding(.vertical,4)
                                    .background(approvalColor,in:RoundedRectangle(cornerRadius:7))
                            }.buttonStyle(.plain).help(callback.absoluteString)
                        } else {
                            Button("跳转会话 ↗") { NSWorkspace.shared.open(callback) }
                                .buttonStyle(.borderless).foregroundStyle(teal).help(callback.absoluteString)
                        }
                    }
                }.font(.system(size:12,weight:.medium)).controlSize(.small)
            }
        }
        .padding(.horizontal,17).padding(.vertical,14).frame(width:332,alignment:.leading)
        .foregroundStyle(ink)
        .background(RoundedRectangle(cornerRadius:19).fill(Color(red:1,green:0.971,blue:0.9)))
        .overlay(RoundedRectangle(cornerRadius:19).strokeBorder(.white,lineWidth:3))
        .environment(\.colorScheme,.light)
    }
}

// The tail is a sibling of the SwiftUI content. Moving it at an edge
// never replaces a button while the user is trying to click it.
private final class SpeechTail: NSView {
    static let height: CGFloat = 12
    var pointsUp = false { didSet { if oldValue != pointsUp { needsDisplay = true } } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x:x,y:pointsUp ? bounds.height-y : y) }
        let path = NSBezierPath()
        path.move(to:p(2,14.5))
        path.curve(to:p(12,2),controlPoint1:p(9,12),controlPoint2:p(11,6))
        path.curve(to:p(32,14.5),controlPoint1:p(21,4),controlPoint2:p(26,8))
        NSColor(srgbRed:1,green:0.971,blue:0.9,alpha:1).setFill()
        path.fill()
        NSColor.white.setStroke()
        path.lineWidth = 3
        path.lineJoinStyle = .round
        path.stroke()
    }
}

private final class BubbleHost: NSHostingView<BubbleCard> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class BubblePanel: NSPanel {
    private var shown: CompanionMessage?
    private var pending = 0
    private var cardView: BubbleHost?
    private let tail = SpeechTail()
    private var pinnedLastTime = false
    private(set) var tailAtBottom = false
    var hasTail: Bool { isVisible && !tail.isHidden }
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

    func display(_ message: CompanionMessage, count: Int, at anchor: V2, below: Float, pinned: Bool, onTop: Bool, screen: NSScreen) {
        let changed = shown != message || pending != count || pinned != pinnedLastTime
        if changed {
            pinnedLastTime = pinned
            shown = message
            pending = count
            let view = BubbleHost(rootView:BubbleCard(message:message,count:count) { [weak self] snooze in
                self?.respond?(message,snooze)
            })
            let size = view.fittingSize
            let container = NSView(frame:NSRect(origin:.zero,size:NSSize(width:size.width,
                height:size.height + (pinned ? 0 : SpeechTail.height))))
            view.frame = NSRect(origin:.zero,size:size)
            cardView = view
            container.addSubview(view)
            tail.removeFromSuperview()
            tail.isHidden = pinned
            if !pinned { container.addSubview(tail) }
            let panelSize = container.frame.size
            contentView = container
            setContentSize(panelSize)
        }
        let visible = screen.visibleFrame.insetBy(dx:12,dy:12)
        // 桌面跟随时，指针接近按钮就暂时固定卡片，避免猫把按钮带走。
        if !changed && !pinned && isVisible && visible.contains(frame) &&
            frame.insetBy(dx:-38,dy:-38).contains(NSEvent.mouseLocation) { return }
        let right = visible.maxX - frame.width
        let upper = min(visible.maxY,screen.frame.maxY-screen.safeAreaInsets.top-12) - frame.height
        let x = pinned ? right : CGFloat(anchor.x) - (onTop ? frame.width/2 : 48)
        let pointX = max(visible.minX,min(x,right))
        let aboveY = CGFloat(anchor.y) + 4
        let belowY = CGFloat(below) - frame.height - 4
        tailAtBottom = !pinned && !onTop && (aboveY <= upper || belowY < visible.minY)
        let y = pinned || onTop ? upper : tailAtBottom ? aboveY : belowY
        let point = NSPoint(x:pointX,y:max(visible.minY,min(y,upper)))
        let offset = tailAtBottom ? SpeechTail.height : 0
        if cardView?.frame.minY != offset { cardView?.setFrameOrigin(NSPoint(x:0,y:offset)) }
        if !pinned {
            tail.pointsUp = !tailAtBottom
            let tip = max(28,min(frame.width-36,CGFloat(anchor.x)-pointX))
            let tailRect = NSRect(x:tip-12,y:tailAtBottom ? 0 : frame.height-18,width:36,height:18)
            if tail.frame != tailRect { tail.frame = tailRect }
        }
        if frame.origin != point { setFrameOrigin(point) }
        if !isVisible {
            let animate = !pinned && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            alphaValue = animate ? 0 : 1
            orderFrontRegardless()
            if animate {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.14
                    animator().alphaValue = 1
                }
            }
        }
    }
}
