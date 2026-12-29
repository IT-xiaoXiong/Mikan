import AppKit
import Metal
import QuartzCore

final class PetView: NSView {
    private let surface = CAMetalLayer()
    private let viewport = CALayer()
    private let prop = WorldPropLayer()
    private let onDesktop: Bool
    private let renderer: Renderer
    private let scratches: [RenderScratch]
    private var slotIndex = 0
    // Main thread only. Never exhaust all three drawables waiting for main
    // queue callbacks, even when a display change interrupts presentation.
    private var pendingFrames = 0
    private var submission = 0
    private var displayed = 0
    private let slots = DispatchSemaphore(value: 3)
    #if MIKAN_QA
    var presented = 0
    var presentationTimes: [CFTimeInterval] = []
    var waitTime = 0.0
    var drawTime = 0.0
    #endif

    init(_ renderer: Renderer, onDesktop: Bool = false) {
        self.onDesktop = onDesktop
        self.renderer = renderer
        self.scratches = (0..<3).compactMap { _ in renderer.scratch(fieldRes: 160) }
        super.init(frame: .zero)
        surface.device = renderer.device
        surface.pixelFormat = .bgra8Unorm
        surface.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        surface.framebufferOnly = false
        surface.isOpaque = false
        surface.maximumDrawableCount = 3
        surface.backgroundColor = NSColor.clear.cgColor
        surface.allowsNextDrawableTimeout = true
        if onDesktop {
            // A clear, layer-hosting view without a full-screen drawing surface.
            // Only the small child CAMetalLayer owns textures.
            let host = CALayer()
            host.isOpaque = false
            host.backgroundColor = CGColor.clear
            host.addSublayer(viewport)
            viewport.addSublayer(surface)
            viewport.addSublayer(prop)
            surface.presentsWithTransaction = true
            layer = host
        } else {
            surface.addSublayer(prop)
            layer = surface
        }
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }
    override var isOpaque: Bool { false }

    func discardPendingFrames() {
        // A display change or pause makes earlier screen-local positions stale.
        displayed = submission
        surface.isHidden = true
        prop.update(nil,scale:1)
    }

    @discardableResult
    func draw(_ pose: Pose, options: Options, span: Float = canvasSpan, frame: CGRect? = nil,
              clip: CGRect? = nil, actor: WorldActor? = nil) -> Bool {
        guard bounds.width > 0, window != nil, !scratches.isEmpty, pendingFrames < 2,
              slots.wait(timeout: .now()) == .success
        else { return false }
        let scale = window?.backingScaleFactor ?? 2
        let size = max(64, min(640, Int(((frame?.width ?? bounds.width) * scale).rounded())))
        if Int(surface.drawableSize.width) != size || Int(surface.drawableSize.height) != size {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surface.drawableSize = CGSize(width: size, height: size)
            CATransaction.commit()
        }
        let scratch = scratches[slotIndex % scratches.count]
        slotIndex = (slotIndex + 1) % scratches.count
        #if MIKAN_QA
        let before = CACurrentMediaTime()
        #endif
        guard let drawable = surface.nextDrawable(), drawable.texture.width == size,
              let cmd = renderer.encode(pose, options: options, span: span, scratch: scratch, target: drawable.texture)
        else {
            slots.signal()
            return false
        }
        #if MIKAN_QA
        waitTime += CACurrentMediaTime() - before
        drawable.addPresentedHandler { [weak self] drawable in
            let when = drawable.presentedTime
            DispatchQueue.main.async {
                if when > 0 {
                    self?.presented += 1
                    self?.presentationTimes.append(when)
                }
            }
        }
        cmd.addCompletedHandler { [weak self] b in
            let duration = b.gpuEndTime - b.gpuStartTime
            DispatchQueue.main.async { self?.drawTime += duration }
        }
        #endif
        let sem = slots
        cmd.addCompletedHandler { _ in sem.signal() }
        if onDesktop, let frame {
            // Commit pose and position together. Skipping a busy drawable leaves
            // both at the previous sample, so planted feet cannot slide a frame.
            submission += 1
            let sample = submission
            pendingFrames += 1
            cmd.addScheduledHandler { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pendingFrames -= 1
                    guard self.window?.isVisible == true, sample > self.displayed,
                          Int(self.surface.drawableSize.width) == size else { return }
                    self.displayed = sample
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    // 只限制猫和道具的发光、阴影等边缘，独立光标层仍覆盖整屏。
                    let region = clip ?? self.bounds
                    if self.viewport.bounds != region {
                        self.viewport.bounds = region
                        self.viewport.position = CGPoint(x:region.midX,y:region.midY)
                    }
                    self.viewport.masksToBounds = clip != nil
                    self.prop.update(actor,scale:scale)
                    if self.surface.frame != frame { self.surface.frame = frame }
                    self.surface.isHidden = false
                    drawable.present()
                    CATransaction.commit()
                }
            }
            cmd.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            prop.update(actor,scale:scale)
            CATransaction.commit()
            cmd.present(drawable)
            cmd.commit()
        }
        return true
    }
}
