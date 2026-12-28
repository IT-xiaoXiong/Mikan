import Foundation

struct CompanionOptions: Codable, Equatable {
    var independent = true
    var typing = true
    var letters = false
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
    var unit: Float { size / 3.55 }
}
