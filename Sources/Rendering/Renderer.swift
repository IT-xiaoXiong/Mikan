import Foundation
import Metal

enum RenderError: LocalizedError {
    case unavailable, pipeline, buffer
    var errorDescription: String? {
        switch self {
        case .unavailable: return "未找到 Metal 设备。"
        case .pipeline: return "无法创建猫咪的着色器。"
        case .buffer: return "图形缓冲区不可用。"
        }
    }
}

final class RenderScratch {
    let fieldA: MTLTexture
    let fieldB: MTLTexture
    let uniforms: MTLBuffer
    let fieldRes: Int

    init?(device: MTLDevice, fieldRes: Int = 160) {
        self.fieldRes = fieldRes
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: fieldRes,
            height: fieldRes,
            mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private
        guard let a = device.makeTexture(descriptor: desc),
              let b = device.makeTexture(descriptor: desc),
              let buf = device.makeBuffer(length: Rig.uniformBytes, options: .storageModeShared)
        else { return nil }
        fieldA = a
        fieldB = b
        uniforms = buf
    }
}

final class Renderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let buildFields: MTLComputePipelineState
    private let blurH: MTLComputePipelineState
    private let blurV: MTLComputePipelineState
    private let composite: MTLComputePipelineState
    private let extendedComposite: MTLComputePipelineState
    private let workmates: MTLTexture

    // Both hosts upload the same premultiplied atlas once. Each quadrant
    // was downsampled in isolation to keep adjacent colors out of the mips.
    private static func workmateTexture(_ device: MTLDevice, shader: URL) throws -> MTLTexture {
        let url = shader.deletingLastPathComponent().appendingPathComponent("Workmates.rgba")
        let bytes = try Data(contentsOf:url)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,
                                                           width:256,height:256,mipmapped:true)
        desc.mipmapLevelCount = 5
        desc.usage = .shaderRead
        desc.storageMode = .shared
        guard bytes.count == 349184, let texture = device.makeTexture(descriptor:desc) else {
            throw RenderError.buffer
        }
        bytes.withUnsafeBytes { raw in
            var offset = 0
            for level in 0..<desc.mipmapLevelCount {
                let side = desc.width >> level
                texture.replace(region:MTLRegionMake2D(0,0,side,side),mipmapLevel:level,
                                withBytes:raw.baseAddress!.advanced(by:offset),bytesPerRow:side*4)
                offset += side*side*4
            }
        }
        return texture
    }

    init(shader: URL) throws {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue()
        else { throw RenderError.unavailable }
        self.device = device
        self.queue = queue
        workmates = try Self.workmateTexture(device,shader:shader)
        // Studio always sees the source under development. A packaged app
        // can use its own precompiled library when this device accepts it.
        let library: MTLLibrary
        if let url=Bundle.main.url(forResource:"Mikan",withExtension:"metallib"),
           url.deletingLastPathComponent()==shader.deletingLastPathComponent(),
           let binary=try? device.makeLibrary(URL:url) {
            library=binary
        } else {
            library = try device.makeLibrary(source:String(contentsOf:shader,encoding:.utf8),options:nil)
        }
        // Keep custom coats and atlas sampling out of the ordinary catalog shader.
        let custom = MTLCompileOptions()
        custom.preprocessorMacros = ["MIKAN_CUSTOM": NSNumber(value:1)]
        let customLibrary = try device.makeLibrary(source:String(contentsOf:shader,encoding:.utf8),options:custom)
        guard let fBuild = library.makeFunction(name: "buildFields"),
              let fBlurH = library.makeFunction(name: "blurFieldH"),
              let fBlurV = library.makeFunction(name: "blurFieldV"),
              let fComp = library.makeFunction(name: "compositeCat"),
              let fCustom = customLibrary.makeFunction(name: "compositeCat")
        else { throw RenderError.pipeline }
        buildFields = try device.makeComputePipelineState(function: fBuild)
        blurH = try device.makeComputePipelineState(function: fBlurH)
        blurV = try device.makeComputePipelineState(function: fBlurV)
        composite = try device.makeComputePipelineState(function:fComp)
        extendedComposite = try device.makeComputePipelineState(function:fCustom)
    }

    func texture(_ size: Int, shared: Bool = false) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: size,
            height: size,
            mipmapped: false
        )
        d.usage = [.shaderRead, .shaderWrite]
        d.storageMode = shared ? .shared : .private
        return device.makeTexture(descriptor: d)
    }

    func scratch(fieldRes: Int = 160) -> RenderScratch? {
        RenderScratch(device: device, fieldRes: fieldRes)
    }

    func encode(_ pose: Pose, options: Options, span: Float = canvasSpan,
                scratch: RenderScratch, target: MTLTexture) -> MTLCommandBuffer? {
        guard scratch.uniforms.length == Rig.uniformBytes,
              let cmd = queue.makeCommandBuffer(),
              let encoder = cmd.makeComputeCommandEncoder()
        else { return nil }
        let appearance = options.resolvedAppearance
        let params = Rig(pose, appearance: appearance).pack(options, pixels: Float(target.width), span: span, fieldRes: Float(scratch.fieldRes))
        _ = params.withUnsafeBytes { raw in
            precondition(raw.count == Rig.uniformBytes)
            return memcpy(scratch.uniforms.contents(), raw.baseAddress!, raw.count)
        }

        let block = MTLSize(width: 16, height: 8, depth: 1)
        let fGrid = MTLSize(width: scratch.fieldRes, height: scratch.fieldRes, depth: 1)
        let oGrid = MTLSize(width: target.width, height: target.height, depth: 1)

        // Pass 1: Analytical 2D ellipsoid & tapered-capsule smooth-union SDF.
        encoder.setComputePipelineState(buildFields)
        encoder.setBuffer(scratch.uniforms, offset: 0, index: 0)
        encoder.setTexture(scratch.fieldA, index: 0)
        encoder.dispatchThreads(fGrid, threadsPerThreadgroup: block)
        encoder.memoryBarrier(scope: .textures)

        // Pass 2: Separable Gaussian blur (2 passes for velvety liquid clay fusion).
        for _ in 0..<2 {
            encoder.setComputePipelineState(blurH)
            encoder.setTexture(scratch.fieldA, index: 0)
            encoder.setTexture(scratch.fieldB, index: 1)
            encoder.dispatchThreads(fGrid, threadsPerThreadgroup: block)
            encoder.memoryBarrier(scope: .textures)

            encoder.setComputePipelineState(blurV)
            encoder.setTexture(scratch.fieldB, index: 0)
            encoder.setTexture(scratch.fieldA, index: 1)
            encoder.dispatchThreads(fGrid, threadsPerThreadgroup: block)
            encoder.memoryBarrier(scope: .textures)
        }

        // Pass 3: Full-resolution Retina composite (sticker outline, flat cel stripes, rims, eyes, shadow, FX).
        let extended = appearance.material.custom || appearance.material == .legacy(.lihua) ||
            pose.expression.peek != 0 || pose.activity.workPanel.reveal > 0.001 || pose.activity.workmates != nil
        encoder.setComputePipelineState(extended ? extendedComposite : composite)
        encoder.setBuffer(scratch.uniforms, offset: 0, index: 0)
        encoder.setTexture(scratch.fieldA, index: 0)
        encoder.setTexture(target, index: 1)
        if extended { encoder.setTexture(workmates, index: 2) }
        encoder.dispatchThreads(oGrid, threadsPerThreadgroup: block)
        encoder.endEncoding()
        return cmd
    }
}
