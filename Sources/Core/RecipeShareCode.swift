import Foundation

#if os(macOS)
// 离线载荷只处理字节，前缀、版本与字段校验由各类配方负责。
enum OfflinePayload {
    private static func checksum(_ bytes: Data) -> Data {
        var crc = UInt32.max
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 0 ? 0 : 0xEDB88320) }
        }
        var result = (~crc).bigEndian
        return withUnsafeBytes(of:&result) { Data($0) }
    }

    static func encode(_ json: Data) throws -> String {
        var data = try (json as NSData).compressed(using:.zlib) as Data
        data.append(checksum(data))
        return data.base64EncodedString().replacingOccurrences(of:"+",with:"-")
            .replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
    }

    static func decode(_ payload: String, limit: Int) -> Data? {
        guard payload.utf8.count <= limit, payload.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }) else { return nil }
        let base64 = payload.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
        let padding = String(repeating:"=",count:(4-base64.count%4)%4)
        guard let data = Data(base64Encoded:base64+padding), data.count > 4,
              data.base64EncodedString() == base64+padding else { return nil }
        let body = data.dropLast(4)
        guard checksum(body) == data.suffix(4),
              let json = try? (body as NSData).decompressed(using:.zlib) as Data, json.count <= limit*2 else { return nil }
        return json
    }
}
#endif

enum RecipeShareCode {
    #if os(macOS)
    enum Failure: LocalizedError {
        case damaged, missing, name, unsupported
        var errorDescription: String? {
            switch self {
            case .unsupported: return "暂不支持此分享码版本，请更新蜜柑。"
            case .damaged: return "分享码不完整或校验失败，请重新复制完整的猫咪分享码。"
            case .missing: return "未找到猫咪配方，请粘贴包含花纹、颜色或性格的 JSON 或分享码。"
            case .name: return "请输入 1–8 字的猫咪名字，不能包含换行。"
            }
        }
    }

    // v1 数组顺序为名字、外观字节串（四个 RGB、花纹、头饰、颈饰、外观标志和可选的右眼 RGB）、五维性格。本机 ID 不随码分享。
    static func encode(_ cat: CustomCatRecipe) throws -> String {
        guard let name = CustomCatRecipe.validName(cat.name) else { throw Failure.name }
        var style = Data()
        for color in [cat.fur,cat.pat1,cat.pat2,cat.eye] {
            for channel in [color.r,color.g,color.b] { style.append(UInt8((channel*255).rounded())) }
        }
        style.append(contentsOf:[UInt8(cat.pattern.rawValue),UInt8(cat.hat.rawValue),UInt8(cat.neck.rawValue),
                                 cat.styleFlags])
        if let eye = cat.eye2 {
            for channel in [eye.r,eye.g,eye.b] { style.append(UInt8((channel*255).rounded())) }
        }
        let p = cat.personality
        let traits = [p.appetite,p.playfulness,p.laziness,p.affection,p.shyness].map { NSDecimalNumber(string:String($0)) }
        var fields: [Any] = [name,style.base64EncodedString(),traits]
        if cat.whiteChin != cat.socks { fields.append(["v":2,"whiteChin":cat.whiteChin] as [String:Any]) }
        let json = try JSONSerialization.data(withJSONObject:fields,options:.withoutEscapingSlashes)
        return try (fields.count == 3 ? "MIKAN1-" : "MIKAN2-") + OfflinePayload.encode(json)
    }

    private struct Extensions: Decodable {
        let v: Int
        let whiteChin: Bool?
    }

    private static func decode(_ payload: String, version: Int) throws -> CustomCatRecipe {
        guard let json = OfflinePayload.decode(payload,limit:2048),
              let fields = try? JSONSerialization.jsonObject(with:json) as? [Any], fields.count == (version == 1 ? 3 : 4),
              let raw = fields[0] as? String, let name = CustomCatRecipe.validName(raw),
              let text = fields[1] as? String, let style = Data(base64Encoded:text), style.count == 16 || style.count == 19,
              let pattern = CatPattern(rawValue:Int(style[12])), let hat = CatHat(rawValue:Int(style[13])),
              let neck = CatNeck(rawValue:Int(style[14])), style[15] < 192,
              let p = fields[2] as? [NSNumber], p.count == 5 else { throw Failure.damaged }
        let rgb = stride(from:0,to:12,by:3).map { i in
            RGBColor(r:Float(style[i])/255,g:Float(style[i+1])/255,b:Float(style[i+2])/255)
        }
        let traits = CatPersonality(appetite:p[0].floatValue,playfulness:p[1].floatValue,laziness:p[2].floatValue,
                                    affection:p[3].floatValue,shyness:p[4].floatValue)
        var cat = CustomCatRecipe(name:name,pattern:pattern,fur:rgb[0],pat1:rgb[1],pat2:rgb[2],eye:rgb[3],
                                  hat:hat,neck:neck,personality:traits)
        cat.styleFlags = style[15]
        if version == 2 {
            guard let block = fields[3] as? [String:Any],
                  let data = try? JSONSerialization.data(withJSONObject:block),
                  let extra = try? JSONDecoder().decode(Extensions.self,from:data) else { throw Failure.damaged }
            guard extra.v == version else { throw Failure.unsupported }
            if let whiteChin = extra.whiteChin { cat.whiteChin = whiteChin }
        }
        if style.count == 19 {
            cat.eye2 = RGBColor(r:Float(style[16])/255,g:Float(style[17])/255,b:Float(style[18])/255)
        }
        return cat
    }

    static func importDraft(from text: String) throws -> CustomCatRecipe {
        if let range = text.range(of:#"MIKAN[0-9]+-[A-Za-z0-9_-]*"#,options:.regularExpression) {
            let code = text[range]
            guard code.hasPrefix("MIKAN1-") || code.hasPrefix("MIKAN2-") else { throw Failure.unsupported }
            return try decode(String(code.dropFirst(7)),version:code.hasPrefix("MIKAN1-") ? 1 : 2)
        }
        // 逐个尝试最外层对象，跳过说明文字里的括号，忽略字符串内的转义引号和花括号。
        var depth = 0, quoted = false, escaped = false
        var start = text.startIndex
        for i in text.indices {
            let ch = text[i]
            if quoted {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { quoted = false }
            } else if ch == "{" {
                if depth == 0 { start = i }
                depth += 1
            } else if depth > 0 {
                if ch == "\"" { quoted = true }
                if ch == "}" {
                    depth -= 1
                    if depth == 0, let object = try? JSONSerialization.jsonObject(with:Data(text[start...i].utf8)) as? [String:Any],
                       let cat = parse(object) { return cat }
                }
            }
        }
        throw Failure.missing
    }

    #endif

    static func parse(_ object: [String:Any]) -> CustomCatRecipe? {
        let traits = object["personality"] as? [String:Any] ?? object
        func string(_ value: Any?) -> String {
            let raw = value as? String ?? ""
            #if os(WASI)
            return String(raw.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
            #else
            return raw.trimmingCharacters(in:.whitespacesAndNewlines)
            #endif
        }
        func color(_ value: Any?) -> RGBColor? { RGBColor(hex:string(value)) }
        func flag(_ value: Any?, _ fallback: Bool) -> Bool {
            if let b = value as? Bool { return b }
            switch string(value).lowercased() {
            case "true","1","是": return true
            case "false","0","否": return false
            default: return fallback
            }
        }
        func number(_ key: String, _ fallback: Float) -> Float {
            #if os(WASI)
            let n = Float(string(traits[key]))
            #else
            let n = (traits[key] as? NSNumber)?.floatValue ?? Float(string(traits[key]))
            #endif
            guard let n, n.isFinite else { return fallback }
            return n
        }
        let keys = ["name","pattern","fur","baseColor","pat1","stripe","pat2","stripe2","eye","eyeColor",
                    "earStyle","legStyle","bodyBuild","eye2","oddEye","ear","leg","build",
                    "longHair","socks","whiteChin","tailLength","hat","neck","preset","personality","appetite","playfulness","laziness","affection","shyness"]
        guard keys.contains(where:{ object[$0] != nil }) else { return nil }
        var cat = CustomCatRecipe()
        if let name = CustomCatRecipe.validName(string(object["name"])) { cat.name = name }
        let pattern = string(object["pattern"]).lowercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "_" }
        let aliases: [String:CatPattern] = [
            "奶牛":.bicolor,"奶牛猫":.bicolor,"双色":.bicolor,"黑白":.bicolor,"黑白猫":.bicolor,"tuxedo":.bicolor,
            "暹罗":.colorpoint,"暹罗重点色":.colorpoint,"布偶":.colorpoint,"siamese":.colorpoint,
            "金渐层":.shaded,"银渐层":.shaded,"三花猫":.calico,"三色":.calico,"tricolor":.calico,
            "狸花猫":.lihua,"中华狸花猫":.lihua,"dragonli":.lihua,"chineselihua":.lihua,
            "橘色虎斑":.tabby,"虎斑猫":.tabby,"单色":.solid,"纯色猫":.solid
        ]
        let fur = color(object["fur"] ?? object["baseColor"])
        let first = color(object["pat1"] ?? object["stripe"])
        let second = color(object["pat2"] ?? object["stripe2"])
        let explicit = aliases[pattern] ?? CatPattern.allCases.first {
            $0.name == pattern || String(describing:$0) == pattern
        }
        // 缺少花纹时只使用回复中确实给出的颜色，避免补上一整套橘黑三花。
        var stripe = first ?? second
        if explicit == .lihua {
            let preset = CustomCatRecipe.lihua
            cat.fur = preset.fur
            cat.pat1 = preset.pat1
            cat.eye = preset.eye
        }
        if let explicit { cat.pattern = explicit }
        else if let fur {
            let markings = [first,second].compactMap { $0 }.filter { $0 != fur }
            stripe = markings.first
            if markings.isEmpty { cat.pattern = .solid }
            else { cat.pattern = markings.first == markings.last ? .bicolor : .calico }
        }
        if let fur { cat.fur = fur }
        if let stripe { cat.pat1 = stripe }
        else if let fur {
            let shade = fur.vector*0.60
            cat.pat1 = RGBColor(r:shade.x,g:shade.y,b:shade.z)
        }
        if let second { cat.pat2 = second }
        cat.eye = color(object["eye"] ?? object["eyeColor"]) ?? cat.eye
        cat.eye2 = color(object["eye2"] ?? object["oddEye"])
        let ear = string(object["earStyle"] ?? object["ear"]).lowercased()
        let leg = string(object["legStyle"] ?? object["leg"]).lowercased()
        let build = string(object["bodyBuild"] ?? object["build"]).lowercased()
        if ["folded","fold","折耳"].contains(ear) { cat.earStyle = .folded }
        if ["short","munchkin","短腿","矮脚"].contains(leg) { cat.legStyle = .short }
        if ["chubby","圆润"].contains(build) { cat.bodyBuild = .chubby }
        if ["slim","苗条"].contains(build) { cat.bodyBuild = .slim }
        // Omitted, uncertain and unsupported values all stay unconfirmed in the studio.
        let tail = string(object["tailLength"]).lowercased()
        let aliasesForTail: [String:TailStyle] = ["短尾":.short,"bobtail":.short,"标准":.standard,
                                                 "普通":.standard,"normal":.standard,"长尾":.long]
        cat.tailStyle = TailStyle(rawValue:tail) ?? aliasesForTail[tail] ?? .original
        cat.longHair = flag(object["longHair"],cat.longHair)
        cat.socks = flag(object["socks"],cat.pattern == .calico || cat.pattern == .bicolor)
        cat.whiteChin = flag(object["whiteChin"],cat.socks)
        let hat = string(object["hat"]).lowercased(), neck = string(object["neck"]).lowercased()
        cat.hat = CatHat.allCases.first { $0.name == hat || String(describing:$0) == hat } ?? .none
        cat.neck = CatNeck.allCases.first { $0.name == neck || String(describing:$0) == neck } ?? .none
        let preset = string(traits["preset"] ?? object["preset"] ?? object["personality"])
        let p = PersonalityPreset(rawValue:preset)?.personality ?? CatPersonality()
        cat.personality = CatPersonality(appetite:number("appetite",p.appetite),playfulness:number("playfulness",p.playfulness),
            laziness:number("laziness",p.laziness),affection:number("affection",p.affection),shyness:number("shyness",p.shyness))
        return cat
    }
}
