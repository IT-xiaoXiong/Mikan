import AppKit
import Combine
import ImageIO
import CoreImage
import Vision
import Metal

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
        defaults?.removeObject(forKey:LifeNote.storageKey("custom-"+id))
    }

    private func update(_ list: [CustomCatRecipe], id: String, recipe: CustomCatRecipe?) throws {
        if let defaults { defaults.set(try JSONEncoder().encode(list),forKey:Self.key) }
        portraits[id] = nil
        cats = list
        changed?(id,recipe)
    }

    func importDraft(from text: String) throws -> CustomCatRecipe {
        // 完整档案走原生 Codable，保留浮点颜色和枚举。导入始终分配新 ID，不能覆盖同名本机档案。
        if var cat = try? JSONDecoder().decode(CustomCatRecipe.self,from:Data(text.utf8)) {
            guard let name = CustomCatRecipe.validName(cat.name) else { throw RecipeShareCode.Failure.name }
            cat.id = UUID().uuidString
            cat.name = name
            return cat
        }
        return try RecipeShareCode.importDraft(from:text)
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
        let rig = Rig(pose,options:options)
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

    static func extractPalette(from imageURL: URL) throws -> CatPhotoCoat {
        try extractPalette(from:.file(imageURL))
    }

    // 只在内存中读取带方向信息的缩略图，文件和拖入的图片使用同一套分析。
    static func extractPalette(from photo: Photo) throws -> CatPhotoCoat {
        let source: CGImageSource?
        switch photo {
        case .file(let url):
            guard url.isFileURL else { throw Failure.image }
            source = CGImageSourceCreateWithURL(url as CFURL,nil)
        case .bytes(let data):
            source = CGImageSourceCreateWithData(data as CFData,nil)
        }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:512,kCGImageSourceCreateThumbnailWithTransform:true]
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary)
        else { throw Failure.image }
        return try CatPhotoCoat.analyze(image)
    }
}

private extension CatPhotoCoat {
    static func analyze(_ photo: CGImage) throws -> Self {
        let subject = foreground(photo)
        let image = subject ?? photo
        let side = 72
        guard let context = CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,
                                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let data = context.data else { throw CustomCatStore.Failure.image }
        context.interpolationQuality = .high
        context.draw(image,in:CGRect(x:0,y:0,width:side,height:side))
        let bytes = data.assumingMemoryBound(to:UInt8.self)
        var pixels = [V3?](repeating:nil,count:side*side)
        for i in pixels.indices where bytes[4*i+3] >= 224 {
            let offset = 4*i
            pixels[i] = V3(Float(bytes[offset]),Float(bytes[offset+1]),Float(bytes[offset+2]))/Float(bytes[offset+3])
        }
        guard let result = classify(pixels,side:side,centered:subject == nil) else { throw CustomCatStore.Failure.image }
        return result
    }

    // Vision 在本机完成主体分离。旧系统或分离失败时先尝试猫咪框，最后使用中心区域。
    private static func foreground(_ photo: CGImage) -> CGImage? {
        let handler = VNImageRequestHandler(cgImage:photo)
        if #available(macOS 14, *) {
            let mask = VNGenerateForegroundInstanceMaskRequest()
            if (try? handler.perform([mask])) != nil, let observation = mask.results?.first,
               !observation.allInstances.isEmpty,
               let buffer = try? observation.generateMaskedImage(ofInstances:observation.allInstances,from:handler,
                                                                  croppedToInstancesExtent:true) {
                let image = CIImage(cvPixelBuffer:buffer)
                return CIContext().createCGImage(image,from:image.extent)
            }
        }
        let request = VNRecognizeAnimalsRequest()
        guard (try? handler.perform([request])) != nil,
              let cat = request.results?.first(where:{ $0.labels.first?.identifier == VNAnimalIdentifier.cat.rawValue })
        else { return nil }
        let box = cat.boundingBox
        let rect = CGRect(x:box.minX,y:1-box.maxY,width:box.width,height:box.height)
        return photo.cropping(to:VNImageRectForNormalizedRect(rect,photo.width,photo.height))
    }
}
