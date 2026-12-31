import Foundation
import Metal

// 在同一台 Mac 上分别链接基准版本和当前版本，逐帧比较原始 BGRA，不依赖 PNG 编码。
@main struct CatalogPixels {
    static func main() throws {
        let reference = CommandLine.arguments[1] == "record"
        let folder = URL(fileURLWithPath:CommandLine.arguments[2])
        let renderer = try Renderer(shader:URL(fileURLWithPath:"Resources/Mikan.metal"))
        guard let scratch = renderer.scratch() else { throw RenderError.buffer }
        // A baseline may predate the appended Li Hua. A missing file for
        // any baseline cat must still fail the run, never count as a new cat.
        let manifest = folder.appendingPathComponent("catalog.json")
        let catalog = Coat.allCases.map { "\($0.rawValue)-\($0)" }
        if reference { try JSONEncoder().encode(catalog).write(to:manifest) }
        let baseline = try JSONDecoder().decode([String].self,from:Data(contentsOf:manifest))
        guard catalog.starts(with:baseline), [13,14].contains(baseline.count),
              reference || (catalog.count == 14 && catalog.last == "13-lihua") else { exit(1) }
        // Append-only lessons have no reference image on an older checkout.
        // Still require every baseline ID and every single reference frame.
        let demos = folder.appendingPathComponent("demos.json")
        let ids = Demo.allCases.map(\.rawValue)
        if reference { try JSONEncoder().encode(ids).write(to:demos) }
        let existing = try JSONDecoder().decode([Int].self,from:Data(contentsOf:demos))
        guard [55,58].contains(existing.count), ids == Array(0..<ids.count), ids.starts(with:existing),
              reference || ids.count == 58 else { exit(1) }
        var frames = 0, differences = 0, added = 0
        for coat in Coat.allCases {
            for size: Float in [56,86,184] {
                let options = Options(size:size,coatIndex:coat.rawValue)
                let side = Int((options.unit*canvasSpan).rounded())*2
                guard let target = renderer.texture(side,shared:true) else { throw RenderError.buffer }
                for demo in Demo.allCases {
                    var cycle = PreviewCycle(options:options,demo:demo)
                    for i in 0...120 {
                        var pose = cycle.sample(Float(i)/30)
                        guard i == 24 || i == 75 || i == 120 else { continue }
                        if demo == .keyboard && i == 120 { pose.coverEyes = 1 }
                        let name = "\(coat.rawValue)-\(Int(size))-\(demo.rawValue)-\(i)"
                        let file = folder.appendingPathComponent(name)
                        try autoreleasepool {
                            guard let command = renderer.encode(pose,options:options,span:cycle.span,
                                                                scratch:scratch,target:target) else { throw RenderError.buffer }
                            command.commit()
                            command.waitUntilCompleted()
                            if let error = command.error { throw error }
                            var data = Data(count:side*side*4)
                            data.withUnsafeMutableBytes { raw in
                                target.getBytes(raw.baseAddress!,bytesPerRow:side*4,
                                                from:MTLRegionMake2D(0,0,side,side),mipmapLevel:0)
                            }
                            if reference {
                                try (data as NSData).compressed(using:.lzfse).write(to:file)
                            } else if coat.rawValue >= baseline.count || demo.rawValue >= existing.count {
                                guard data.contains(where:{ $0 != 0 }) else {
                                    print("新增帧为空",coat.name,demo.name,name)
                                    exit(1)
                                }
                                added += 1
                            } else if try (NSData(contentsOf:file,options:[]).decompressed(using:.lzfse) as Data) != data {
                                print("像素差异",coat.name,demo.name,name)
                                differences += 1
                            }
                        }
                        frames += 1
                    }
                }
            }
        }
        print(reference ? "记录基准" : "比较完成",baseline.count,"只官方猫",frames-added,"帧",differences,"帧不同，新增",added,"帧")
        let expected = Coat.allCases.count * 3 * Demo.allCases.count * 3
        guard differences == 0, frames == expected,
              frames-added == baseline.count * existing.count * 3 * 3 else { exit(1) }
    }
}
