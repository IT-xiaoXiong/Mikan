import Foundation

enum Company: Int, Codable, CaseIterable {
    case follow, roam, quiet
    var name: String { ["黏人","自由","安静"][rawValue] }
    var help: String {
        switch self {
        case .follow: return "平时跟着你，偶尔跑去逛逛、吃饭或玩玩具。"
        case .roam: return "满屏散步、奔跑、玩耍和休息，偶尔过来跟你一会儿。"
        case .quiet: return "常在屏幕底边两侧休息，偶尔换个位置、找吃的或来看看你。"
        }
    }
}

enum Bubbles: Int, CaseIterable {
    case hearts, letters, off
    var name: String { ["可爱气泡","实际字母","只敲键盘"][rawValue] }
}

struct CompanionOptions: Codable, Equatable {
    var independent = true
    var typing = true
    var letters = false
    // Optional storage decodes the original three-flag document unchanged.
    private(set) var hideBubbles: Bool?
    private(set) var company: Company?
    private(set) var strictInputChoice: Bool?
    var strictInput: Bool {
        // Existing opt-ins covered multiline editors only.
        get { strictInputChoice ?? letters }
        set { strictInputChoice = newValue }
    }
    var mode: Company {
        get { company ?? .follow }
        set { company = newValue }
    }
    var bubbles: Bubbles {
        get { hideBubbles == true ? .off : letters ? .letters : .hearts }
        set {
            if strictInputChoice == nil { strictInputChoice = letters }
            letters = newValue == .letters
            hideBubbles = newValue == .off
        }
    }
    var canPlay: Bool { mode == .roam || (mode == .follow && independent) }
    var canType: Bool { typing && (mode != .follow || independent) }
}

enum ActivityScope: Int, Codable, CaseIterable {
    case desktopOnly = 0, both = 1, topOnly = 2
}

enum TopSizeMode: Int, Codable, CaseIterable {
    case fitNotch = 0, keepSize = 1, cozy = 2
}

enum TopAvoidanceMode: Int, Codable, CaseIterable {
    case dodgeOpposite = 0, fade = 1, none = 2
}

enum TopActivityFilter: Int, CaseIterable {
    case all, dailyOnly, playfulOnly, roamOnly

    func name(freeRoam: Bool) -> String {
        switch self {
        case .all: return "全部"
        case .dailyOnly: return "起居与陪伴"
        case .playfulOnly: return "玩具与惊喜"
        case .roamOnly: return freeRoam ? "只巡逻" : "原地坐着"
        }
    }
}

struct TopPlayOptions: Codable, Equatable {
    var scope: ActivityScope = .both
    var sizeMode: TopSizeMode = .fitNotch
    var avoidance: TopAvoidanceMode = .dodgeOpposite
    var hideInNotchOnChase = true
    var freeRoam = true
    var notchZone = true
    var trayZone = true
    var dailyLife = true
    var chaseAndToys = true
    var hideInFullscreen = true

    var activityFilter: TopActivityFilter {
        get {
            if dailyLife { return chaseAndToys ? .all : .dailyOnly }
            return chaseAndToys ? .playfulOnly : .roamOnly
        }
        set {
            dailyLife = newValue == .all || newValue == .dailyOnly
            chaseAndToys = newValue == .all || newValue == .playfulOnly
        }
    }

    // 统计可点播场景，包含巡逻，不计入跨刘海等过程动作。
    var activityCount: Int { TopScenario.activities.filter(allows).count }
    var activityHint: String {
        if !hasZone { return "请保留一个区域（0 个场景）" }
        if activityFilter == .roamOnly { return freeRoam ? "只巡逻（1 个场景）" : "原地坐着（0 个场景）" }
        if !freeRoam && !trayZone && activityFilter == .playfulOnly { return "当前仅能炸毛（1 个场景）" }
        return "当前区域可播放 %d 个场景"
    }

    var hasZone: Bool { freeRoam || notchZone || trayZone }
}

enum ChaseSpeed: Int, Codable, CaseIterable {
    case classic, brisk, swift
    var name: String { ["原速","轻快","飞奔"][rawValue] }
    var factor: Float { [1,1.12,1.30][rawValue] }
}

enum StepSize: Int, Codable, CaseIterable {
    case compact, open, long
    var name: String { ["小步","舒展","大步"][rawValue] }
    var factor: Float { [1,1.24,1.40][rawValue] }
}

enum HoverStyle: Int, Codable, CaseIterable {
    case solid, eraser, outline
    var name: String { ["实体让位","局部擦除","细线稿"][rawValue] }
}

enum HoverDelay: Int, Codable, CaseIterable {
    case quick, normal, patient
    var seconds: Float { [0.25,0.45,0.80][rawValue] }
    var name: String { ["0.25 s","0.45 s","0.80 s"][rawValue] }
}

enum Accessory: Int, Codable, CaseIterable {
    case none, mandarin, bow
    var name: String { ["无","小蜜柑","蝴蝶结"][rawValue] }
}

enum WorkmateMode: Int, Codable, CaseIterable {
    case clean, partner, lively
    var name: String {
        switch self {
        case .clean: return "纯净"
        case .partner: return "搭档"
        case .lively: return "热闹"
        }
    }
    var help: String {
        switch self {
        case .clean: return "只有小猫、科技眼镜和光屏。"
        case .partner: return "搭档会短暂出现，认不出来源时随机选一位。"
        case .lively: return "工作时四位搭档一起传递光点。"
        }
    }
}

struct Options: Codable, Equatable {
    var size: Float = 86
    var coatIndex = 0
    var coat: Coat { Coat(rawValue: coatIndex) ?? .apricot }
    var cursor = 0
    var energy: Float = 0.85
    var sleepDelay: Float = 10
    var rolls = true
    var stumbles = true
    var outline = true
    var sounds = false
    var volume: Float = 0.32
    // Keep earlier settings documents decodable without resetting the selected cat.
    private(set) var companion: CompanionOptions?
    private(set) var personalities: [Int:Temperament]?
    private(set) var tailChoices: [Int:TailStyle]?
    var coatTail: TailStyle {
        get { tailChoices?[coat.rawValue] ?? .original }
        set {
            if newValue == coatTail { return }
            var choices = tailChoices ?? [:]
            choices[coat.rawValue] = newValue == .original ? nil : newValue
            tailChoices = choices.isEmpty ? nil : choices
        }
    }
    var resolvedTail: TailStyle { activeCustomCat?.tailStyle ?? coatTail }
    var nature: Temperament {
        get {
            if let p = activeCustomCat?.personality {
                if p.shyness > 0.8 { return .shy }
                if p.laziness > 0.8 { return .sleepy }
                if p.affection > 0.8 { return .close }
                if p.playfulness > 0.8 { return .playful }
                return p.affection < 0.25 ? .reserved : .curious
            }
            return personalities?[coat.rawValue] ?? coat.traits.nature
        }
        set {
            var values = personalities ?? [:]
            values[coat.rawValue] = newValue == coat.traits.nature ? nil : newValue
            personalities = values.isEmpty ? nil : values
        }
    }
    var habits: CompanionOptions {
        get { companion ?? CompanionOptions() }
        set { companion = newValue }
    }
    private(set) var topPlay: TopPlayOptions?
    var top: TopPlayOptions {
        get { topPlay ?? TopPlayOptions() }
        set { topPlay = newValue }
    }
    private(set) var dockIcon: Bool?
    var showDockIcon: Bool {
        get { dockIcon ?? true }
        set { dockIcon = newValue }
    }
    private(set) var savedWorkmates: WorkmateMode?
    var workmateMode: WorkmateMode {
        get { savedWorkmates ?? .clean }
        set { savedWorkmates = newValue == .clean ? nil : newValue }
    }
    private(set) var savedSpeed: ChaseSpeed?
    private(set) var savedStride: StepSize?
    var chaseSpeed: ChaseSpeed {
        get { savedSpeed ?? .brisk }
        set { savedSpeed = newValue }
    }
    var stepSize: StepSize {
        get { savedStride ?? .open }
        set { savedStride = newValue }
    }

    // 偏好只保存本机档案 ID。编辑同一 ID 时，运行态配方也参与相等性判断。
    private enum CodingKeys: String, CodingKey {
        case size, coatIndex, cursor, energy, sleepDelay, rolls, stumbles, outline, sounds, volume
        case companion, personalities, topPlay, dockIcon, savedSpeed, savedStride, customCatID
        case savedHoverStyle, savedHoverDelay, accessory, tailChoices, savedWorkmates
    }
    private(set) var customCatID: String?
    var activeCustomCat: CustomCatRecipe? {
        didSet { customCatID = activeCustomCat?.id }
    }
    var resolvedPalette: CoatPalette { activeCustomCat?.palette ?? coat.palette }
    // 自定义猫沿用基础短毛或长毛骨架，避免继承上次官方猫的短尾、耳高及专属花纹。
    var rigCoat: Coat {
        guard let cat = activeCustomCat else { return coat }
        if cat.longHair { return .ginkgo }
        return cat.pattern == .lihua ? .lihua : .apricot
    }
    var resolvedTraits: CatTraits {
        guard let cat = activeCustomCat else { return coat.traits }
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
        return traits
    }
    var isLongHair: Bool { rigCoat.longHair }
    var resolvedPersonality: CatPersonality { activeCustomCat?.personality ?? CatPersonality() }

    mutating func select(_ official: Coat) {
        activeCustomCat = nil
        coatIndex = official.rawValue
    }

    private(set) var savedHoverStyle: HoverStyle?
    private(set) var savedHoverDelay: HoverDelay?
    var hoverStyle: HoverStyle {
        get { savedHoverStyle ?? .solid }
        set { savedHoverStyle = newValue == .solid ? nil : newValue }
    }
    var hoverDelay: HoverDelay {
        get { savedHoverDelay ?? .normal }
        set { savedHoverDelay = newValue == .normal ? nil : newValue }
    }
    private(set) var accessory: Accessory?
    var decoration: Accessory {
        get { accessory ?? .none }
        set { accessory = newValue == .none ? nil : newValue }
    }
    var strideFactor: Float { stepSize.factor * (0.74 + 0.26*resolvedTraits.legs) }
    var unit: Float { size / 3.55 }
    // Points per second. Crossing a larger desktop never increases this cap.
    var topSpeed: Float {
        let effort = sat(energy)
        let scale = chaseSpeed.factor
        // Bigger cats already have long bounds. Protect the time it takes
        // to read their takeoff, even on a small display.
        return min(lerp(415,680,effort)*scale,unit*lerp(14.5,26.8,effort)*scale)
    }
}
