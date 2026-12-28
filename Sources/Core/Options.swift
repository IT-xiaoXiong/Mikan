import Foundation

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
    var unit: Float { size / 3.55 }
}
