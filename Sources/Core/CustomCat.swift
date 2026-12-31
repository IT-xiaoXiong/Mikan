import Foundation

enum CatPattern: Int, Codable, CaseIterable {
    case tabby = 0, solid, bicolor, calico, colorpoint, shaded, lihua
    var name: String { ["虎斑","纯色","奶牛双色","三花","重点色","渐层","狸花"][rawValue] }
}

enum CatEarStyle: String, Codable, CaseIterable { case straight, folded }
enum CatLegStyle: String, Codable, CaseIterable { case standard, short }
enum CatBuild: String, Codable, CaseIterable { case slim, standard, chubby }

enum CatHat: Int, Codable, CaseIterable {
    case none = 0, orange, bow, crown, headphones
    var name: String { ["无","小橘子","蝴蝶结","皇冠","耳机"][rawValue] }
}

enum CatNeck: Int, Codable, CaseIterable {
    case none = 0, bell, bowtie, scarf
    var name: String { ["无","铃铛项圈","红领结","小围巾"][rawValue] }
}

// 修改滑块和读取本地配方共用同一数值范围。
@propertyWrapper struct UnitValue: Codable, Equatable {
    private var value: Float
    var wrappedValue: Float {
        get { value }
        set { value = newValue.isFinite ? sat(newValue) : 0.5 }
    }
    init(wrappedValue: Float) {
        value = 0.5
        self.wrappedValue = wrappedValue
    }
    init(from decoder: Decoder) throws {
        self.init(wrappedValue:try decoder.singleValueContainer().decode(Float.self))
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

struct CatPersonality: Codable, Equatable {
    @UnitValue var appetite: Float = 0.5
    @UnitValue var playfulness: Float = 0.5
    @UnitValue var laziness: Float = 0.5
    @UnitValue var affection: Float = 0.5
    @UnitValue var shyness: Float = 0.5
}

enum PersonalityPreset: String, CaseIterable {
    case clingy = "粘人精", foodie = "干饭王", zoomies = "拆家疯跑怪", shy = "社恐暗中观察"
    case aloof = "高冷大佬", coworker = "打工人搭子", curious = "好奇宝宝", sleepy = "佛系躺平猫"

    var personality: CatPersonality {
        let v: (Float,Float,Float,Float,Float)
        switch self {
        case .clingy:   v = (0.55,0.65,0.40,0.95,0.20)
        case .foodie:   v = (0.95,0.35,0.80,0.55,0.30)
        case .zoomies:  v = (0.60,0.98,0.20,0.50,0.15)
        case .shy:      v = (0.45,0.40,0.55,0.30,0.95)
        case .aloof:    v = (0.40,0.30,0.70,0.15,0.45)
        case .coworker: v = (0.50,0.45,0.35,0.85,0.40)
        case .curious:  v = (0.55,0.90,0.25,0.70,0.25)
        case .sleepy:   v = (0.60,0.20,0.95,0.45,0.35)
        }
        return CatPersonality(appetite:v.0, playfulness:v.1, laziness:v.2, affection:v.3, shyness:v.4)
    }
}

struct RGBColor: Codable, Equatable {
    @UnitValue var r: Float = 0
    @UnitValue var g: Float = 0
    @UnitValue var b: Float = 0
    var vector: V3 { V3(r,g,b) }
}

extension RGBColor {
    init(_ color: V3) { self.init(r:color.x,g:color.y,b:color.z) }
    init(_ rgb: UInt32) {
        self.init(r:Float((rgb >> 16) & 255)/255, g:Float((rgb >> 8) & 255)/255, b:Float(rgb & 255)/255)
    }
    init?(hex: String) {
        var digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let rgb = UInt32(digits,radix:16) else { return nil }
        self.init(rgb)
    }
    var hex: String {
        "#" + [r,g,b].map {
            let byte = String(Int(($0 * 255).rounded()),radix:16,uppercase:true)
            return byte.count == 1 ? "0" + byte : byte
        }.joined()
    }
}

struct CustomCatRecipe: Codable, Equatable, Identifiable {
    #if os(macOS)
    var id = UUID().uuidString
    #else
    var id: String = ""
    #endif
    var name = "小团子"
    var pattern: CatPattern = .calico
    var fur = RGBColor(0xFFF4E3)
    var pat1 = RGBColor(0xEE923E)
    var pat2 = RGBColor(0x453D42)
    var eye = RGBColor(0xA5CE91)
    var longHair = false
    var socks = true {
        didSet { if chin == socks { chin = nil } }
    }
    private(set) var chin: Bool?
    var whiteChin: Bool {
        get { chin ?? socks }
        set { chin = newValue == socks ? nil : newValue }
    }
    // nil keeps old recipes readable and distinguishes unknown from confirmed standard.
    private(set) var tailLength: TailStyle?
    var tailStyle: TailStyle {
        get { tailLength ?? .original }
        set { tailLength = newValue == .original ? nil : newValue }
    }
    private(set) var ear: CatEarStyle?
    private(set) var leg: CatLegStyle?
    private(set) var build: CatBuild?
    var eye2: RGBColor?
    var earStyle: CatEarStyle {
        get { ear ?? .straight }
        set { ear = newValue == .straight ? nil : newValue }
    }
    var legStyle: CatLegStyle {
        get { leg ?? .standard }
        set { leg = newValue == .standard ? nil : newValue }
    }
    var bodyBuild: CatBuild {
        get { build ?? .standard }
        set { build = newValue == .standard ? nil : newValue }
    }

    // 两端共享的外观字节。低四位沿用原有白袜、长毛、尾长，高四位为折耳、短腿、体型。
    var styleFlags: UInt8 {
        get {
            var bits = UInt8(tailStyle.index << 2) | (longHair ? 2 : 0) | (socks ? 1 : 0)
            if earStyle == .folded { bits |= 16 }
            if legStyle == .short { bits |= 32 }
            return bits | (bodyBuild == .slim ? 64 : bodyBuild == .chubby ? 128 : 0)
        }
        set {
            socks = newValue & 1 != 0
            chin = nil
            longHair = newValue & 2 != 0
            tailStyle = TailStyle(index:Int(newValue >> 2 & 3))
            earStyle = newValue & 16 != 0 ? .folded : .straight
            legStyle = newValue & 32 != 0 ? .short : .standard
            bodyBuild = newValue & 64 != 0 ? .slim : newValue & 128 != 0 ? .chubby : .standard
        }
    }
    var hat: CatHat = .none
    var neck: CatNeck = .none
    var personality = CatPersonality()

    var palette: CoatPalette {
        let base = fur.vector
        let dark = base.x*0.299 + base.y*0.587 + base.z*0.114 < 0.28
        let ink = V3(0.14,0.08,0.07)
        return CoatPalette(fur:base, stripe:pat1.vector,
                           rim:blend(base,dark ? V3(repeating:0.63) : ink,0.36),
                           eye:eye.vector, pupil:blend(ink,eye.vector,0.05)*0.65,
                           lid:dark ? eye.vector : blend(base,ink,0.89), hollowEye:0,
                           mouth:blend(base,V3(0.51,0.10,0.16),0.88),
                           innerEar:blend(base,V3(1,0.61,0.58),0.64))
    }
}

extension CustomCatRecipe {
    static let lihua = CustomCatRecipe(name:"中华狸花猫",pattern:.lihua,
        fur:RGBColor(Coat.lihua.palette.fur),pat1:RGBColor(Coat.lihua.palette.stripe),
        eye:RGBColor(Coat.lihua.palette.eye),socks:false)

    static let inspirations = [
        CustomCatRecipe(name:"三花"),
        CustomCatRecipe(name:"奶牛猫",pattern:.bicolor,fur:RGBColor(0xFFF8EB),pat1:RGBColor(0x34333C),eye:RGBColor(0xDFBD56)),
        CustomCatRecipe(name:"暹罗",pattern:.colorpoint,fur:RGBColor(0xF2DABB),pat1:RGBColor(0x62443D),eye:RGBColor(0x82C7E4),socks:false),
        CustomCatRecipe(name:"蓝眼布偶",pattern:.colorpoint,fur:RGBColor(0xFFF6EE),pat1:RGBColor(0x958786),eye:RGBColor(0x66B6E5),longHair:true),
        CustomCatRecipe(name:"金渐层",pattern:.shaded,fur:RGBColor(0xFFF0CF),pat1:RGBColor(0xD0873C),eye:RGBColor(0x7DB89A),longHair:true),
        CustomCatRecipe(name:"折耳芋泥风",pattern:.solid,fur:RGBColor(0xB6ACBE),eye:RGBColor(0xEDBC64),socks:false,ear:.folded,build:.chubby),
        CustomCatRecipe(name:"矮脚橘猫",pattern:.tabby,fur:RGBColor(0xFFBD76),pat1:RGBColor(0xD77737),leg:.short),
        CustomCatRecipe(name:"异瞳白长毛",pattern:.solid,fur:RGBColor(0xFFFDF6),eye:RGBColor(0x6CB9E1),longHair:true,eye2:RGBColor(0xFFBA48)),
        lihua
    ]

    #if os(macOS)
    static let aiPromptTemplate = """
    请根据附图中猫咪的毛色、眼睛和配饰，生成蜜柑 3D 猫配方。只输出一个 JSON 对象，不加解释或代码围栏。
    先观察猫的额头、双耳、背部、四爪和尾巴。忽略背景、项圈反光和投影，按照片中实际可见的颜色填写，勿照搬末尾的配方。
    请尽量给出 pattern、fur，每种有花纹的猫还要给 pat1。其他不确定的字段可省略。
    name 为 1–8 字昵称。pattern 取 tabby 虎斑、solid 纯色、bicolor 奶牛双色、calico 三花、colorpoint 重点色、shaded 渐层、lihua 狸花之一。
    fur 主毛色、pat1 第一斑纹或毛尖、pat2 第二斑纹、eye 瞳色均为 #RRGGBB。longHair 长毛、socks 白袜、whiteChin 白下巴均为布尔值。
    earStyle 取 straight 立耳或 folded 折耳，legStyle 取 standard 标准或 short 短腿，bodyBuild 取 slim 苗条、standard 标准或 chubby 圆润。
    仅当左右眼颜色明确不同时，eye 填画面左眼，eye2 填右眼 #RRGGBB。光线反射或只看到一只眼时省略 eye2。
    tailLength 为可选项。优先采用主人明确说明的尾长。否则，只有能从尾根看清到尾尖且比例可靠时才填写：短尾或绒球尾 short、普通长度 standard、明显长尾 long。
    尾巴被身体挡住、裁出画面、蜷起、正对镜头或只露出一截时，请省略 tailLength。不要凭三花、毛长、品种或毛量推断尾长。
    额头有 M 纹、脸颊有双道深纹且身侧有窄条纹时选 lihua，pat1 填深纹色，带白袜可开启 socks。其他反复出现条带选 tabby，大块双色选 bicolor，仅白、橘、深色三块都明显时选 calico。双色和三花的 fur 填浅色底毛，三花的 pat1、pat2 分别填橘色块和深色块。
    脸、耳、爪、尾末端明显更深选 colorpoint，背部毛尖逐渐变深选 shaded，底毛均匀选 solid。不要把阴影当成第二种斑纹。分别观察爪子和下巴，只有白袜时填 socks 为 true、whiteChin 为 false。
    personality 中 appetite 干饭欲、playfulness 爱玩度、laziness 懒度、affection 粘人度、shyness 社恐度均为 0 到 1 的数值，也可只填 preset 模板名。
    JSON Schema
    {"type":"object","additionalProperties":false,
     "$defs":{"rgb":{"type":"string","pattern":"^#[0-9a-fA-F]{6}$"},"trait":{"type":"number","minimum":0,"maximum":1}},
     "properties":{
      "name":{"type":"string","minLength":1,"maxLength":8},
      "pattern":{"enum":["tabby","solid","bicolor","calico","colorpoint","shaded","lihua"]},
      "fur":{"$ref":"#/$defs/rgb"},"pat1":{"$ref":"#/$defs/rgb"},"pat2":{"$ref":"#/$defs/rgb"},"eye":{"$ref":"#/$defs/rgb"},
      "earStyle":{"enum":["straight","folded"]},"legStyle":{"enum":["standard","short"]},
      "bodyBuild":{"enum":["slim","standard","chubby"]},"eye2":{"$ref":"#/$defs/rgb"},
      "longHair":{"type":"boolean"},"socks":{"type":"boolean"},"whiteChin":{"type":"boolean"},"tailLength":{"enum":["short","standard","long"]},
      "hat":{"enum":["none","orange","bow","crown","headphones"]},"neck":{"enum":["none","bell","bowtie","scarf"]},
      "personality":{"type":"object","additionalProperties":false,"properties":{
       "preset":{"enum":["\(PersonalityPreset.allCases.map(\.rawValue).joined(separator:"\",\""))"]},
       "appetite":{"$ref":"#/$defs/trait"},"playfulness":{"$ref":"#/$defs/trait"},"laziness":{"$ref":"#/$defs/trait"},
       "affection":{"$ref":"#/$defs/trait"},"shyness":{"$ref":"#/$defs/trait"}}}}}
    示例
    {"name":"布丁","pattern":"calico","fur":"#FFF4E3","pat1":"#EE923E","pat2":"#453D42","eye":"#A5CE91","eye2":"#FFBA48","earStyle":"folded","legStyle":"short","bodyBuild":"chubby","longHair":false,"socks":true,"whiteChin":false,"hat":"orange","neck":"bell","personality":{"appetite":0.55,"playfulness":0.65,"laziness":0.4,"affection":0.95,"shyness":0.2}}
    """

    #endif

    static func validName(_ raw: String) -> String? {
        #if os(WASI)
        let name = String(raw.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        guard (1...8).contains(name.count), !name.unicodeScalars.contains(where:{
            $0.properties.generalCategory == .control || $0.properties.generalCategory == .format ||
                $0.value == 0x2028 || $0.value == 0x2029
        }) else { return nil }
        #else
        let name = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard (1...8).contains(name.count), name.rangeOfCharacter(from:.controlCharacters.union(.newlines)) == nil else { return nil }
        #endif
        return name
    }
}
