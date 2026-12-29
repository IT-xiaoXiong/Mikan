import AppKit
import Combine
import ImageIO
import Metal
import simd

final class CustomCatStore: ObservableObject {
    static let key = "mikan.customCats.v1"
    static let limit = 24
    enum Failure: LocalizedError {
        case full, image
        var errorDescription: String? {
            switch self {
            case .full: return "已保存 24 只猫，请先删除一只再领养。"
            case .image: return "无法从这张图片取色，请拖入一张本地猫咪照片。"
            }
        }
    }

    @Published private(set) var cats: [CustomCatRecipe] = []
    private let defaults: UserDefaults?
    let renderer: Renderer
    private var portraits: [String:NSImage] = [:]
    var changed: ((String,CustomCatRecipe?) -> Void)?
    @MainActor var studio: CatStudioController?

    init(renderer: Renderer, defaults: UserDefaults?) {
        self.renderer = renderer
        self.defaults = defaults
        if let data = defaults?.data(forKey:Self.key),
           let saved = try? JSONDecoder().decode([CustomCatRecipe].self,from:data) {
            var ids = Set<String>()
            cats = Array(saved.filter { !$0.id.isEmpty && CustomCatRecipe.validName($0.name) != nil &&
                                        ids.insert($0.id).inserted }.prefix(Self.limit))
        }
    }

    subscript(id: String) -> CustomCatRecipe? { cats.first { $0.id == id } }

    func save(_ draft: CustomCatRecipe) throws {
        guard let name = CustomCatRecipe.validName(draft.name) else { throw RecipeShareCode.Failure.name }
        var cat = draft
        cat.name = name
        var list = cats
        if let i = list.firstIndex(where:{ $0.id == cat.id }) {
            list[i] = cat
        } else {
            guard list.count < Self.limit else { throw Failure.full }
            list.append(cat)
        }
        try update(list,id:cat.id,recipe:cat)
    }

    func delete(_ id: String) throws {
        try update(cats.filter { $0.id != id },id:id,recipe:nil)
    }

    private func update(_ list: [CustomCatRecipe], id: String, recipe: CustomCatRecipe?) throws {
        if let defaults { defaults.set(try JSONEncoder().encode(list),forKey:Self.key) }
        portraits[id] = nil
        cats = list
        changed?(id,recipe)
    }

    func importDraft(from text: String) throws -> CustomCatRecipe {
        try RecipeShareCode.importDraft(from:text)
    }

    // 仅在头像首次展示和配方更新时绘制一次，列表与菜单共用同一张 72 px 圆形头像。
    func portrait(_ cat: CustomCatRecipe) -> NSImage? {
        if let image = portraits[cat.id] { return image }
        var options = Options()
        options.activeCustomCat = cat
        options.outline = false
        var pose = Pose()
        pose.sit = 1
        pose.yaw = 0
        pose.look = cat.longHair ? -0.174 : 0
        let n = 192
        guard let texture = renderer.texture(n,shared:true), let scratch = renderer.scratch(),
              let command = renderer.encode(pose,options:options,scratch:scratch,target:texture) else { return nil }
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else { return nil }
        var pixels = Data(count:n*n*4)
        pixels.withUnsafeMutableBytes { raw in
            texture.getBytes(raw.baseAddress!,bytesPerRow:n*4,from:MTLRegionMake2D(0,0,n,n),mipmapLevel:0)
        }
        let space = CGColorSpace(name:CGColorSpace.sRGB)!
        guard let provider = CGDataProvider(data:pixels as CFData),
              let image = CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:n*4,
                                  space:space,bitmapInfo:[.byteOrder32Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue)],
                                  provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent),
              let context = CGContext(data:nil,width:72,height:72,bitsPerComponent:8,bytesPerRow:288,
                                      space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let frame = CGRect(x:0,y:0,width:72,height:72)
        context.addEllipse(in:frame)
        context.clip()
        context.setFillColor(red:1,green:0.94,blue:0.84,alpha:1)
        context.fill(frame)
        let rig = Rig(pose,longHair:cat.longHair)
        let head = project3D(rig.worldPt(rig.head))
        let unit: CGFloat = 29, side = CGFloat(canvasSpan)*unit
        context.draw(image,in:CGRect(x:36-CGFloat(head.x)*unit-side/2,y:32-CGFloat(head.y)*unit-side/2,width:side,height:side))
        guard let face = context.makeImage() else { return nil }
        let result = NSImage(cgImage:face,size:NSSize(width:36,height:36))
        portraits[cat.id] = result
        return result
    }

    enum Photo {
        case file(URL), bytes(Data)
    }

    static func extractPalette(from imageURL: URL) throws -> (fur: RGBColor, stripe: RGBColor) {
        try extractPalette(from:.file(imageURL))
    }

    // 降采样后按 RGB 色块统计，给画面中心更高权重，避免背景占满两个色位。
    static func extractPalette(from photo: Photo) throws -> (fur: RGBColor, stripe: RGBColor) {
        let source: CGImageSource?
        switch photo {
        case .file(let url):
            guard url.isFileURL else { throw Failure.image }
            source = CGImageSourceCreateWithURL(url as CFURL,nil)
        case .bytes(let data):
            source = CGImageSourceCreateWithData(data as CFData,nil)
        }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:96,kCGImageSourceCreateThumbnailWithTransform:true]
        guard let source,
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary),
              let context = CGContext(data:nil,width:48,height:48,bitsPerComponent:8,bytesPerRow:192,
                                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let data = context.data else { throw Failure.image }
        context.draw(image,in:CGRect(x:0,y:0,width:48,height:48))
        let bytes = data.assumingMemoryBound(to:UInt8.self)
        var bins = [Int:V4]()
        for i in 0..<(48*48) where bytes[4*i+3] >= 192 {
            let r = Int(bytes[4*i]), g = Int(bytes[4*i+1]), b = Int(bytes[4*i+2])
            let key = (r >> 5)*64 + (g >> 5)*8 + (b >> 5)
            let weight: Float = abs(i%48-24) < 13 && abs(i/48-24) < 13 ? 4 : 1
            let rgb = V3(Float(r),Float(g),Float(b))/Float(bytes[4*i+3])
            bins[key,default:.zero] += V4(rgb,1)*weight
        }
        let colors = bins.keys.sorted { a,b in
            let x = bins[a]!.w, y = bins[b]!.w
            return x == y ? a < b : x > y
        }.map { key -> V3 in
            let value = bins[key]!
            return V3(value.x,value.y,value.z)/value.w
        }
        guard let fur = colors.first else { throw Failure.image }
        let stripe = colors.first { simd_distance(fur,$0) > 0.24 } ?? fur*0.65
        return (RGBColor(r:fur.x,g:fur.y,b:fur.z),RGBColor(r:stripe.x,g:stripe.y,b:stripe.z))
    }
}
