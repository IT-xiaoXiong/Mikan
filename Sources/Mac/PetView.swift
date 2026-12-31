import AppKit
import Metal
import QuartzCore

final class PetView: NSView {
    private let surface = CAMetalLayer()
    private let viewport = CALayer()
    private let prop = WorldPropLayer()
    private let extraProp = WorldPropLayer()
    private let onDesktop: Bool
    private let renderer: Renderer
    private var scratches: [RenderScratch]
    // The window server can take several refresh intervals to recycle a
    // drawable. Only the acquisition runs off-main. Keep the latest pose,
    // position and prop together while it waits, never a backlog of frames.
    private let acquire = DispatchQueue(label:"Mikan.drawable",qos:.userInteractive,autoreleaseFrequency:.workItem)
    private struct Sample {
        let pose: Pose
        let options: Options
        let span: Float
        let frame, clip: CGRect?
        let actor: WorldActor?
        let extra: WorldActor?
        let size: Int
        let scale: CGFloat
    }
    private var latest: Sample?
    private var waiting = false
    // Main thread only. Never exhaust all three drawables waiting for main
    // queue callbacks, even when a display change interrupts presentation.
    private var pendingFrames = 0
    private var submission = 0
    private var displayed = 0
    #if MIKAN_QA
    var presented = 0
    var presentingPair: Bool { !prop.isHidden && !extraProp.isHidden }
    var presentingExtra: Bool { !extraProp.isHidden }
    var presentingAnyProp: Bool { !prop.isHidden || !extraProp.isHidden }
    var presentationTimes: [CFTimeInterval] = []
    var acquireCosts: [Double] = []
    var encodeCosts: [Double] = []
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
            viewport.addSublayer(extraProp)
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
        latest = nil
        surface.isHidden = true
        prop.update(nil,scale:1)
        extraProp.update(nil,scale:1)
    }

    @discardableResult
    func draw(_ pose: Pose, options: Options, span: Float = canvasSpan, frame: CGRect? = nil,
              clip: CGRect? = nil, actor: WorldActor? = nil, extra: WorldActor? = nil) -> Bool {
        guard bounds.width > 0, window != nil, !scratches.isEmpty, pendingFrames < 2 else { return false }
        let scale = window?.backingScaleFactor ?? 2
        let size = max(64, min(640, Int(((frame?.width ?? bounds.width) * scale).rounded())))
        if Int(surface.drawableSize.width) != size || Int(surface.drawableSize.height) != size {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surface.drawableSize = CGSize(width: size, height: size)
            CATransaction.commit()
        }
        latest = Sample(pose:pose,options:options,span:span,frame:frame,clip:clip,actor:actor,extra:extra,size:size,scale:scale)
        guard !waiting else { return false }
        waiting = true
        acquire.async { [weak self, surface] in
            #if MIKAN_QA
            let before = CACurrentMediaTime()
            #endif
            let drawable = surface.nextDrawable()
            #if MIKAN_QA
            let wait = CACurrentMediaTime()-before
            #endif
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.waiting = false
                #if MIKAN_QA
                self.acquireCosts.append(wait*1000)
                self.waitTime += wait
                #endif
                let sample = self.latest
                self.latest = nil
                guard let sample, let drawable, drawable.texture.width == sample.size,
                      self.window != nil else { return }
                self.submit(sample,to:drawable)
            }
        }
        return true
    }

    private func submit(_ request: Sample, to drawable: CAMetalDrawable) {
        let size = request.size, scale = request.scale
        let clip = request.clip, actor = request.actor, extra = request.extra
        #if MIKAN_QA
        let begin = CACurrentMediaTime()
        #endif
        guard let scratch = scratches.popLast() else { return }
        guard let cmd = renderer.encode(request.pose,options:request.options,span:request.span,
                                        scratch:scratch,target:drawable.texture) else {
            scratches.append(scratch)
            return
        }
        #if MIKAN_QA
        let encoding = CACurrentMediaTime()-begin
        waitTime += encoding
        encodeCosts.append(encoding*1000)
        drawable.addPresentedHandler { [weak self] drawable in
            let when = drawable.presentedTime
            DispatchQueue.main.async {
                if when > 0 {
                    self?.presented += 1
                    self?.presentationTimes.append(when)
                }
            }
        }
        #endif
        cmd.addCompletedHandler { [weak self] b in
            #if MIKAN_QA
            let duration = b.gpuEndTime - b.gpuStartTime
            #endif
            DispatchQueue.main.async {
                self?.scratches.append(scratch)
                #if MIKAN_QA
                self?.drawTime += duration
                #endif
            }
        }
        if onDesktop, let frame = request.frame {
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
                    self.extraProp.update(extra,scale:scale)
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
            extraProp.update(extra,scale:scale)
            CATransaction.commit()
            cmd.present(drawable)
            cmd.commit()
        }
    }
}
