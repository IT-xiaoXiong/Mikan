import Foundation
import simd

// Catalog defaults describe the drawn characters. A per-cat preference can
// change their habits without changing their coat or locking out any trick.
enum Temperament: Int, Codable, CaseIterable {
    case close, playful, shy, sleepy, curious, reserved
    var name: String { ["黏人","调皮","胆小","慵懒","好奇","高冷"][rawValue] }
    var favorites: [Pastime] {
        switch self {
        case .close: return [.nuzzle,.caress,.knead,.beg,.pray]
        case .playful: return [.chase,.tail,.yarn,.hunt]
        case .shy: return [.puff,.box,.edge,.wash]
        case .sleepy: return [.loaf,.belly,.knead,.blep]
        case .curious: return [.edge,.wander,.yarn,.beg]
        case .reserved: return [.wash,.loaf,.scratch,.shake]
        }
    }
}

enum Marking: Int {
    case tabby, cream, blue, ink, peach, silver, ragdoll, tuxedo, calico
    case point, oddEye, golden, lilac, lihua
}

// Wire values are shared with the Windows settings and bits 2–3 of MIKAN1.
// The absence of a choice never infers anatomy from coat colour.
enum TailStyle: String, Codable, CaseIterable {
    case original, short, standard, long

    var index: Int {
        switch self {
        case .original: return 0
        case .short: return 1
        case .standard: return 2
        case .long: return 3
        }
    }
    init(index: Int) {
        switch index {
        case 1: self = .short
        case 2: self = .standard
        case 3: self = .long
        default: self = .original
        }
    }
    var name: String {
        switch self {
        case .original: return "原样"
        case .short: return "短尾"
        case .standard: return "标准"
        case .long: return "长尾"
        }
    }
}

struct CatTraits: Equatable {
    var pattern: Marking
    let nature: Temperament
    var mane: Float = 0
    var skull = V3(0.864,0.688,0.732)
    var ears: Float = 1
    var bobtail = false
    var width: Float = 1
    var legs: Float = 1
    var fold: Float = 0
}

extension Coat {
    var traits: CatTraits {
        switch self {
        case .apricot: return CatTraits(pattern:.tabby,nature:.curious)
        case .milkTea: return CatTraits(pattern:.cream,nature:.sleepy,ears:0.93,width:1.045)
        case .smoke: return CatTraits(pattern:.blue,nature:.reserved,skull:V3(0.91,0.714,0.741),ears:0.86,width:1.06)
        case .midnight: return CatTraits(pattern:.ink,nature:.shy,ears:1.07,width:0.95)
        case .rose: return CatTraits(pattern:.peach,nature:.close,ears:0.975)
        case .ginkgo: return CatTraits(pattern:.silver,nature:.sleepy,mane:1,skull:V3(0.853,0.713,0.763))
        case .cloud: return CatTraits(pattern:.ragdoll,nature:.close,mane:0.87,skull:V3(0.84,0.697,0.746),ears:1.085,width:0.96)
        case .sesame: return CatTraits(pattern:.tuxedo,nature:.playful,skull:V3(0.825,0.693,0.713),ears:1.08,width:0.935)
        case .roll: return CatTraits(pattern:.calico,nature:.curious,ears:1.04,bobtail:true)
        case .cocoa: return CatTraits(pattern:.point,nature:.close,skull:V3(0.793,0.672,0.718),ears:1.14,width:0.91)
        case .opal: return CatTraits(pattern:.oddEye,nature:.reserved,mane:0.82,skull:V3(0.845,0.691,0.744),ears:1.055,width:0.975)
        case .toast: return CatTraits(pattern:.golden,nature:.playful,skull:V3(0.873,0.705,0.739),ears:0.956,width:1.02,legs:0.70)
        case .lilac: return CatTraits(pattern:.lilac,nature:.sleepy,skull:V3(0.922,0.718,0.743),ears:0.99,width:1.065,fold:1)
        case .lihua: return CatTraits(pattern:.lihua,nature:.playful,skull:V3(0.904,0.697,0.752),ears:0.965,width:1.065)
        }
    }
}
