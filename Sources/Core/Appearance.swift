import Foundation

enum CatMaterial: Equatable {
    case legacy(Marking)
    case recipe(CatPattern, socks: Bool, whiteChin: Bool, hat: CatHat, neck: CatNeck, stripe2: V3, eye2: V3?)

    var custom: Bool {
        if case .recipe = self { return true }
        return false
    }
}

// 每帧骨架与投影共用一个快照，保留内置猫原有的材质编号和运算顺序。
struct ResolvedAppearance: Equatable {
    let anatomy: CatTraits
    let palette: CoatPalette
    let material: CatMaterial
    let tailStyle: TailStyle
    let rigCoat: Coat
    let forearmBoost: Float
    let identityKey: String
}

extension Options {
    var appearanceIdentity: String {
        if let cat = activeCustomCat { return "custom-\(cat.id)" }
        return "official-\(coat.rawValue)"
    }

    var resolvedAppearance: ResolvedAppearance {
        guard let cat = activeCustomCat else {
            let traits = coat.traits
            return ResolvedAppearance(anatomy:traits,palette:coat.palette,material:.legacy(traits.pattern),
                                      tailStyle:coatTail,rigCoat:coat,forearmBoost:traits.pattern == .lihua ? 0.038 : 0,
                                      identityKey:appearanceIdentity)
        }
        // 工坊猫不继承上只官方猫的耳高、尾长或专属花纹。
        let rigCoat: Coat = cat.longHair ? .ginkgo : cat.pattern == .lihua ? .lihua : .apricot
        var traits = rigCoat.traits
        if cat.pattern == .lihua { traits.pattern = .lihua }
        traits.bobtail = cat.tailStyle == .short
        if cat.earStyle == .folded { traits.fold = 1 }
        if cat.legStyle == .short { traits.legs = 0.70 }
        switch cat.bodyBuild {
        case .slim: traits.width = 0.91; traits.skull.x *= 0.94
        case .chubby: traits.width = 1.065; traits.skull.x *= 1.065
        case .standard: break
        }
        let material = CatMaterial.recipe(cat.pattern,socks:cat.socks,whiteChin:cat.whiteChin,
                                          hat:cat.hat,neck:cat.neck,stripe2:cat.pat2.vector,eye2:cat.eye2?.vector)
        return ResolvedAppearance(anatomy:traits,palette:cat.palette,material:material,tailStyle:cat.tailStyle,
                                  rigCoat:rigCoat,forearmBoost:cat.pattern == .lihua ? 0.038 : 0,
                                  identityKey:appearanceIdentity)
    }
}
