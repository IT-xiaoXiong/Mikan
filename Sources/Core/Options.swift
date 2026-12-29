import Foundation

enum Company: Int, Codable, CaseIterable {
    case follow, roam, quiet
    var name: String { ["黏人","自由","安静"][rawValue] }
    var help: String {
        switch self {
        case .follow: return "追着指针跑，停下后在附近挑个舒服的位置。"
        case .roam: return "自己散步、玩耍和睡觉。靠近才互动，远处滚动不打扰。"
        case .quiet: return "到角落休息，保留打字避让。随时可以叫它过来。"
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
    var mode: Company {
        get { company ?? .follow }
        set { company = newValue }
    }
    var bubbles: Bubbles {
        get { hideBubbles == true ? .off : letters ? .letters : .hearts }
        set { letters = newValue == .letters; hideBubbles = newValue == .off }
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
    private(set) var personalities: [Int:Temperament]?
    var nature: Temperament {
        get { personalities?[coat.rawValue] ?? coat.traits.nature }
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
    var unit: Float { size / 3.55 }
    // Points per second. Crossing a larger desktop never increases this cap.
    var topSpeed: Float {
        let effort = sat(energy)
        return min(lerp(415,680,effort),unit * lerp(14.5,26.8,effort))
    }
}
