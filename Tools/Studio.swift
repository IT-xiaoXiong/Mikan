import AppKit
import Metal
import ImageIO
import UniformTypeIdentifiers

struct Studio {
    let renderer: Renderer
    let output: MTLTexture
    let scratch: RenderScratch
    init(_ width: Int) throws {
        renderer = try Renderer(shader: URL(fileURLWithPath: "Resources/Mikan.metal"))
        guard let a = renderer.texture(width, shared: true),
              let s = renderer.scratch(fieldRes: 160)
        else { throw RenderError.buffer }
        output = a
        scratch = s
    }
    func render(_ pose: Pose, _ o: Options, _ span: Float = canvasSpan) throws -> CGImage {
        guard let cmd = renderer.encode(pose, options: o, span: span, scratch: scratch, target: output)
        else { throw RenderError.buffer }
        cmd.commit()
        cmd.waitUntilCompleted()
        if let err = cmd.error { throw err }
        let w = output.width
        var data = Data(count: w * w * 4)
        data.withUnsafeMutableBytes { ptr in
            output.getBytes(ptr.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, w), mipmapLevel: 0)
        }
        return CGImage(width: w, height: w, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
                       provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}

func png(_ image: CGImage, _ file: String) throws {
    let url = URL(fileURLWithPath: file)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw RenderError.buffer }
    CGImageDestinationAddImage(dest, image, nil)
    if !CGImageDestinationFinalize(dest) { throw RenderError.buffer }
}

@main struct StudioMain {
    static func main() throws {
        if CommandLine.arguments.contains("--keys") { try keyStudy(CommandLine.arguments.last!); return }
        if CommandLine.arguments.contains("--hover-movie") {
            try hoverStudy(CommandLine.arguments.last!,movie:true)
            return
        }
        if CommandLine.arguments.contains("--focus") { try pointerStudy(CommandLine.arguments.last!); return }
        if CommandLine.arguments.contains("--glance") { try glanceMovie(); return }
        if CommandLine.arguments.contains("--gestures") { try gestureMovie(); return }
        if CommandLine.arguments.contains("--rebound") { try reboundMovie(); return }
        if CommandLine.arguments.contains("--privacy") { try privacyMovie(); return }
        if CommandLine.arguments.contains("--finds") { try findsMovie(); return }
        if CommandLine.arguments.contains("--pursuit") { try pursuitMovie(); return }
        if CommandLine.arguments.contains("--ledge") { try ledgeMovie(); return }
        if CommandLine.arguments.contains("--visits") { try visitsMovie(CommandLine.arguments.last!); return }
        if CommandLine.arguments.contains("--practice") { try practiceMovie(); return }
        if CommandLine.arguments.contains("--life") { try lifeStrip(); return }
        if CommandLine.arguments.contains("--sheets") { try playSheet(); return }
        if CommandLine.arguments.contains("--activities") {
            try activities(movie:CommandLine.arguments.contains("--movie"))
            return
        }
        if CommandLine.arguments.contains("--play") { try followStudy(CommandLine.arguments.last!, play:true); return }
        if CommandLine.arguments.contains("--steps") { try stepStudy(CommandLine.arguments.last!); return }
        if CommandLine.arguments.contains("--follow") { try followStudy(CommandLine.arguments.last!); return }
        if CommandLine.arguments.contains("--cover") { try cover(); return }
        if CommandLine.arguments.contains("--film") { try film(); return }
        if CommandLine.arguments.contains("--bird") {
            try birdStudio(movie:CommandLine.arguments.contains("--movie"),clean:CommandLine.arguments.contains("--clean"))
            return
        }
        if CommandLine.arguments.contains("--sulk") {
            try patienceStudio(movie:CommandLine.arguments.contains("--movie"),clean:CommandLine.arguments.contains("--clean"))
            return
        }
        if CommandLine.arguments.contains("--together") {
            try togetherStudio(movie:CommandLine.arguments.contains("--movie"))
            return
        }
        if CommandLine.arguments.contains("--portraits") { try catPicker(); return }
        if CommandLine.arguments.contains("--cats") { try catPicker(); try ginkgoStudy(); return }
        if CommandLine.arguments.contains("--ginkgo") { try film(.ginkgo); return }
        if CommandLine.arguments.contains("--art") { try icon(); try portraits(); return }
        if CommandLine.arguments.contains("--benchmark") {
            for size in [156, 232, 312, 408, 534] {
                let studio = try Studio(size)
                var u = [Double]()
                var p = Pose()
                var wall = CACurrentMediaTime()
                for i in 0..<70 {
                    if i == 10 { wall = CACurrentMediaTime() }
                    p.time = Float(i) / 60
                    p.phase = p.time * 1.9
                    p.walk = 1
                    p.yaw = Float(i) * 0.13
                    let cmd = studio.renderer.encode(p, options: Options(), span: canvasSpan, scratch: studio.scratch, target: studio.output)!
                    cmd.commit()
                    cmd.waitUntilCompleted()
                    if let error = cmd.error { throw error }
                    if i >= 10 { u.append((cmd.gpuEndTime - cmd.gpuStartTime) * 1000) }
                }
                let elapsed = (CACurrentMediaTime() - wall) * 1000
                let sorted = u.sorted()
                print("px", size, String(format: "GPU median %.3fms p95 %.3fms, mean wall %.3fms", sorted[30], sorted[57], elapsed / 60))
            }
            return
        }
        let studio = try Studio(420)
        var o = Options()
        for i in 0..<12 {
            var p = Pose()
            p.time = 1.5
            switch i {
            case 0: p.yaw = 0
            case 1: p.yaw = 0.925
            case 2: p.yaw = -1.57
            case 3: p.yaw = 3.47
            case 4: p.left = 1; p.leftAge = 0.15
            case 5: p.left = 1; p.right = 1; p.hop = 1; p.yaw = 0.08; p.leftAge = 0.15; p.rightAge = 0.15; p.mouthOpen = 0.45
            case 6: p.grip = 1; p.yaw = 1.02
            case 7: p.tuck = 1; p.roll = 2.56
            case 8: p.sit = 1
            case 9: p.sleep = 1; p.time = 0.43
            case 10: p.dazed = 1; p.fall = 1; p.yaw = 0.6
            default: p.run = 1; p.walk = 1; p.phase = 0.24; p.yaw = -1.57
            }
            if i >= 8 { o.coatIndex = (i - 7) % 5 }
            else { o.coatIndex = 0 }
            try png(studio.render(p, o, 5.6), ".build/pose-\(i).png")
        }
        // Build a 4x3 contact sheet for fast visual inspection.
        let sheet = Canvas(4 * 320, 3 * 320)
        sheet.wash(0xEFEFEF, 0xE8E8E6)
        let labels = ["front", "3/4", "side", "back", "left paw", "both paws", "grip", "roll", "sit (milkTea)", "sleep (smoke)", "dizzy (black)", "run (rose)"]
        for i in 0..<12 {
            let col = i % 4, row = 2 - (i / 4)
            let url = URL(fileURLWithPath: ".build/pose-\(i).png")
            if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                sheet.cg.draw(img, in: CGRect(x: col * 320, y: row * 320 + 16, width: 320, height: 320))
            }
            sheet.text(labels[i], size: 15, x: CGFloat(col * 320 + 160), y: CGFloat(row * 320 + 12), color: 0x3A342E, weight: .semibold, centered: true)
        }
        try png(sheet.cg.makeImage()!, ".build/poses_sheet.png")
    }
}
