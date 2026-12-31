import AppKit
import SwiftUI
import UniformTypeIdentifiers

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

// 所有轨道和滑块在布局时就绪。跟手移动用同一次无动画提交，松手后才更新配方。
struct TraitSlider: NSViewRepresentable {
    let label: String
    @Binding var value: Float

    final class Control: NSView {
        let percent = NSTextField(labelWithString:"")
        private let rail = CALayer()
        private let fill = CALayer()
        private let thumb = CALayer()
        private var binding: Binding<Float>?
        private var position: CGFloat = 0
        private var grabOffset: CGFloat?
        private let radius: CGFloat = 9
        private var travel: CGFloat { max(1,bounds.width-2*radius) }
        var showsKeyboardFocus: Bool { thumb.borderWidth > 0 }

        override init(frame: NSRect) {
            super.init(frame:frame)
            wantsLayer = true
            // 系统焦点环会缓存滑块的旧位置。键盘提示直接画在随动的滑块上。
            focusRingType = .none
            rail.backgroundColor = NSColor.systemGray.withAlphaComponent(0.3).cgColor
            fill.backgroundColor = NSColor(teal).cgColor
            rail.cornerRadius = 3
            fill.cornerRadius = 3
            thumb.backgroundColor = NSColor.white.cgColor
            thumb.borderColor = NSColor.keyboardFocusIndicatorColor.cgColor
            thumb.cornerRadius = radius
            thumb.bounds = CGRect(x:0,y:0,width:2*radius,height:2*radius)
            thumb.shadowOpacity = 0.24
            thumb.shadowOffset = CGSize(width:0,height:-1)
            thumb.shadowRadius = 2
            for part in [rail,fill,thumb] { layer?.addSublayer(part) }
            setAccessibilityElement(true)
            setAccessibilityRole(.slider)
            setAccessibilityMinValue(0)
            setAccessibilityMaxValue(1)
        }

        required init?(coder: NSCoder) { fatalError("性格滑块由代码创建") }

        override var intrinsicContentSize: NSSize { NSSize(width:NSView.noIntrinsicMetric,height:22) }
        override var acceptsFirstResponder: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        private func showKeyboardFocus(_ visible: Bool) {
            guard visible != showsKeyboardFocus else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            thumb.borderWidth = visible ? 2 : 0
            CATransaction.commit()
        }

        override func becomeFirstResponder() -> Bool {
            guard super.becomeFirstResponder() else { return false }
            showKeyboardFocus(window?.keyViewSelectionDirection != .directSelection)
            return true
        }

        override func resignFirstResponder() -> Bool {
            showKeyboardFocus(false)
            return super.resignFirstResponder()
        }

        override func layout() {
            super.layout()
            displayValue(position)
        }

        func sync(_ value: Binding<Float>) {
            binding = value
            if grabOffset == nil { displayValue(CGFloat(value.wrappedValue)) }
        }

        private func displayValue(_ next: CGFloat) {
            position = min(1,max(0,next))
            let x = radius+position*travel
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rail.frame = CGRect(x:0,y:bounds.midY-3,width:bounds.width,height:6)
            fill.frame = CGRect(x:0,y:bounds.midY-3,width:x,height:6)
            thumb.position = CGPoint(x:x,y:bounds.midY)
            let text = "\(Int((position*100).rounded()))%"
            if percent.stringValue != text { percent.stringValue = text }
            CATransaction.commit()
        }

        override func mouseDown(with event: NSEvent) {
            (window?.firstResponder as? Control)?.showKeyboardFocus(false)
            // 按住滑块边缘时保留抓取位置，点击轨道则直接跳到点击处。
            let x = convert(event.locationInWindow,from:nil).x
            let offset = x-thumb.position.x
            grabOffset = abs(offset) <= radius ? offset : 0
            if grabOffset == 0 { displayValue((x-radius)/travel) }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let grabOffset else { return }
            displayValue((convert(event.locationInWindow,from:nil).x-grabOffset-radius)/travel)
        }

        override func mouseUp(with event: NSEvent) {
            mouseDragged(with:event)
            grabOffset = nil
            commit(position)
            window?.makeFirstResponder(self)
        }

        private func commit(_ next: CGFloat) {
            let rounded = (min(1,max(0,next))*100).rounded()/100
            displayValue(rounded)
            if binding?.wrappedValue != Float(rounded) { binding?.wrappedValue = Float(rounded) }
        }

        override func keyDown(with event: NSEvent) {
            switch event.keyCode {
            case 123,125: commit(position-0.01)
            case 124,126: commit(position+0.01)
            default: super.keyDown(with:event); return
            }
            showKeyboardFocus(true)
        }

        override func accessibilityValue() -> Any? { NSNumber(value:Double(position)) }
        override func setAccessibilityValue(_ value: Any?) {
            if let n = value as? NSNumber, n.doubleValue.isFinite { commit(CGFloat(n.doubleValue)) }
        }
        override func accessibilityPerformIncrement() -> Bool { commit(position+0.01); return true }
        override func accessibilityPerformDecrement() -> Bool { commit(position-0.01); return true }
    }

    func makeCoordinator() -> Control { Control(frame:.zero) }

    func makeNSView(context: Context) -> NSStackView {
        let slider = context.coordinator
        slider.setAccessibilityLabel(label)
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
