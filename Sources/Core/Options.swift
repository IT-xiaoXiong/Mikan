import Foundation

struct CompanionOptions: Codable, Equatable {
    var independent = true
    var typing = true
    var letters = false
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

    var hasZone: Bool { freeRoam || notchZone || trayZone }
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
    // 偏好只保存本机档案 ID。编辑同一 ID 时，运行态配方也参与相等性判断。
    private enum CodingKeys: String, CodingKey {
        case size, coatIndex, cursor, energy, sleepDelay, rolls, stumbles, outline, sounds, volume
        case companion, topPlay, dockIcon, customCatID
    }
    private(set) var customCatID: String?
    var activeCustomCat: CustomCatRecipe? {
        didSet { customCatID = activeCustomCat?.id }
    }
    var resolvedPalette: CoatPalette { activeCustomCat?.palette ?? coat.palette }
    var isLongHair: Bool { activeCustomCat?.longHair ?? coat.longHair }
    var resolvedPersonality: CatPersonality { activeCustomCat?.personality ?? CatPersonality() }

    mutating func select(_ official: Coat) {
        activeCustomCat = nil
        coatIndex = official.rawValue
    }

    var unit: Float { size / 3.55 }
}
