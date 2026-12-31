import AppKit
import SwiftUI

private struct BubblePalette {
    let dark: Bool
    var paper: NSColor {
        dark ? NSColor(srgbRed:0.145,green:0.142,blue:0.158,alpha:1) :
            NSColor(srgbRed:1,green:0.971,blue:0.9,alpha:1)
    }
    var border: NSColor { dark ? NSColor(srgbRed:0.36,green:0.34,blue:0.36,alpha:1) : .white }
}

// 非激活面板由原生按钮直接命中，不要求小猫或设置窗口先获得焦点。
private struct ReminderButton: NSViewRepresentable {
    let title: String
    let snooze: Bool
    let perform: (Bool) -> Void

    final class Button: NSButton {
        var respond: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var acceptsFirstResponder: Bool { false }
        @objc func pressed() { respond?() }
    }

    func makeNSView(context: Context) -> Button {
        let button = Button(title:title,target:nil,action:#selector(Button.pressed))
        button.target = button
        button.identifier = NSUserInterfaceItemIdentifier(snooze ? "snooze" : "complete")
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.bezelColor = snooze ? nil : NSColor(teal)
        return button
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Button, context: Context) -> CGSize? {
        CGSize(width:proposal.width ?? nsView.intrinsicContentSize.width,height:32)
    }

    func updateNSView(_ button: Button, context: Context) {
        button.title = title
        button.respond = { perform(snooze) }
    }
}

private struct BubbleCard: View {
    let palette: BubblePalette
    let message: CompanionMessage
    let count: Int
    let perform: (Bool) -> Void

    var body: some View {
        let textColor = palette.dark ? Color(red:1,green:0.95,blue:0.88) : ink
        let badge = palette.dark ? (message.sticky ? Color.orange : Color.mint) : (message.sticky ? accent : teal)
        let kind = message.cardKind
        let callback = message.callbackURL.flatMap { CompanionMessage.allowedCallback($0) ? $0 : nil }
        let approvalColor = Color(red:0.80,green:0.25,blue:0.10)
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:6) {
                Label(message.source,systemImage:message.sticky ? "bell.fill" : "pawprint.fill")
                    .font(.system(size:11,weight:.semibold)).lineLimit(1)
                    .foregroundStyle(badge)
                    .padding(.horizontal,9).padding(.vertical,4)
                    .background(badge.opacity(0.11),in:Capsule())
                if kind == .approval {
                    Text(tr("等待审批")).font(.system(size:11,weight:.bold)).fixedSize()
                        .foregroundStyle(.white).padding(.horizontal,9).padding(.vertical,4)
                        .background(approvalColor,in:Capsule())
                }
                Spacer(minLength:4)
                if count > 0 {
                    Text(String(format:tr("还有 %d 条"),count)).font(.caption).foregroundStyle(textColor.opacity(0.66)).fixedSize()
                }
                if kind == .announcement {
                    Button { perform(false) } label: {
                        Image(systemName:"xmark").font(.system(size:11,weight:.semibold))
                            .frame(width:22,height:22).background(textColor.opacity(0.07),in:Circle())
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
                        ReminderButton(title:tr("✓ 已完成"),snooze:false,perform:perform)
                            .controlSize(.large).frame(width:82,height:32)
                        ReminderButton(title:String(format:tr("%d 分钟后"),message.effectiveSnoozeMinutes),
                                       snooze:true,perform:perform).controlSize(.large).frame(width:94,height:32)
                    } else if kind == .notice || kind == .approval {
                        Button(tr("知道了")) { perform(false) }.buttonStyle(.bordered)
                    }
                    Spacer(minLength:0)
                    if let callback {
                        if kind == .approval {
                            Button { NSWorkspace.shared.open(callback) } label: {
                                Text(tr("去审批 ↗")).fontWeight(.semibold).foregroundStyle(.white)
                                    .padding(.horizontal,10).padding(.vertical,4)
                                    .background(approvalColor,in:RoundedRectangle(cornerRadius:7))
                            }.buttonStyle(.plain).help(callback.absoluteString)
                        } else {
                            Button(tr("跳转会话 ↗")) { NSWorkspace.shared.open(callback) }
                                .buttonStyle(.borderless).foregroundStyle(palette.dark ? Color.mint : teal).help(callback.absoluteString)
                        }
                    }
                }.font(.system(size:12,weight:.medium)).controlSize(.small)
            }
        }
        .padding(.horizontal,17).padding(.vertical,14).frame(width:332,alignment:.leading)
        .foregroundStyle(textColor)
        .background(RoundedRectangle(cornerRadius:19).fill(Color(nsColor:palette.paper)))
        .overlay(RoundedRectangle(cornerRadius:19).strokeBorder(Color(nsColor:palette.border),lineWidth:3))
        .environment(\.colorScheme,palette.dark ? .dark : .light)
    }
}

// The tail is a sibling of the SwiftUI content. Moving it at an edge
// never replaces a button while the user is trying to click it.
private final class SpeechTail: NSView {
    static let height: CGFloat = 12
    var palette = BubblePalette(dark:false) { didSet { needsDisplay = true } }
    var pointsUp = false { didSet { if oldValue != pointsUp { needsDisplay = true } } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x:x,y:pointsUp ? bounds.height-y : y) }
        let path = NSBezierPath()
        path.move(to:p(2,14.5))
        path.curve(to:p(12,2),controlPoint1:p(9,12),controlPoint2:p(11,6))
        path.curve(to:p(32,14.5),controlPoint1:p(21,4),controlPoint2:p(26,8))
        palette.paper.setFill()
        path.fill()
        palette.border.setStroke()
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
        becomesKeyOnlyIfNeeded = true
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

    private(set) var catFrame = NSRect.zero
    private(set) var isDark = false

    func isNear(_ point: NSPoint) -> Bool {
        isVisible && frame.insetBy(dx:-38,dy:-38).contains(point)
    }

    func display(_ message: CompanionMessage, count: Int, center: V2, size: Float, hasHat: Bool, hasBottomPanel: Bool,
                 pinned: Bool, onTop: Bool, screen: NSScreen, theme: BubbleTheme, hovering: Bool) {
        let dark = theme == .dark || (theme == .system &&
            NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua)
        let changed = shown != message || pending != count || pinned != pinnedLastTime || dark != isDark
        if changed {
            isDark = dark
            tail.palette = BubblePalette(dark:dark)
            pinnedLastTime = pinned
            shown = message
            pending = count
            let view = BubbleHost(rootView:BubbleCard(palette:tail.palette,message:message,count:count) { [weak self] snooze in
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
        let upper = min(visible.maxY,screen.frame.maxY-screen.safeAreaInsets.top-12)
        let layout = BubbleClearance(catCenter:center,effectiveSize:size,hasHat:hasHat,hasBottomPanel:hasBottomPanel,
                                     onTop:onTop,pinned:pinned,
                                     cardSize:V2(Float(frame.width),Float(frame.height)),visibleFrame:visible.edges,
                                     topLimitY:Float(upper))
        let cat = layout.catBounds
        catFrame = NSRect(x:CGFloat(cat.x),y:CGFloat(cat.y),width:CGFloat(cat.z-cat.x),height:CGFloat(cat.w-cat.y))
        // 两个场地都为即将点击的指针固定卡片，换屏或体型改变时仍保留猫咪净空。
        if hovering && !changed && !pinned && visible.contains(frame) && !frame.intersects(catFrame) &&
            (!onTop || frame.maxY <= catFrame.minY-CGFloat(layout.bottomGap)) { return }
        tailAtBottom = layout.tail == .bottom
        tail.isHidden = !(tailAtBottom || layout.tail == .top)
        let y = CGFloat(layout.cardOrigin.y).rounded(tailAtBottom ? .up : .down)
        let point = NSPoint(x:CGFloat(layout.cardOrigin.x),y:y)
        let offset = tailAtBottom ? SpeechTail.height : 0
        if cardView?.frame.minY != offset { cardView?.setFrameOrigin(NSPoint(x:0,y:offset)) }
        if !tail.isHidden {
            tail.pointsUp = !tailAtBottom
            let tailRect = NSRect(x:CGFloat(layout.tip)-12,y:tailAtBottom ? 0 : frame.height-18,width:36,height:18)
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
