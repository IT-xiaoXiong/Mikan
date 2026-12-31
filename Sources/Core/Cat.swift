import Foundation
import simd

struct CoatPalette: Equatable {
    let fur: V3
    let stripe: V3
    let rim: V3
    let eye: V3
    let pupil: V3
    let lid: V3
    let hollowEye: Float
    let mouth: V3
    let innerEar: V3
}

enum Coat: Int, CaseIterable {
    // IDs are also used by saved options, the Metal shader and the portrait strip.
    case apricot = 0, milkTea = 1, smoke = 2, midnight = 3, rose = 4, ginkgo = 5
    case cloud = 6, sesame = 7, roll = 8
    case cocoa = 9, opal = 10, toast = 11, lilac = 12, lihua = 13

    private var profile: (name: String, english: String, coat: String) {
        switch self {
        case .apricot:  return ("蜜柑", "Mikan", "橘白虎斑")
        case .milkTea:  return ("奶茶", "Milk Tea", "奶茶色")
        case .smoke:    return ("银灰", "Smoke", "银灰色")
        case .midnight: return ("小黑", "Midnight", "黑色")
        case .rose:     return ("桃酥", "Peach", "蜜桃色")
        case .ginkgo:   return ("银杏", "Ginkgo", "长毛银渐层")
        case .cloud:    return ("云朵", "Cloud", "蓝双色布偶")
        case .sesame:   return ("芝麻糊", "Sesame", "黑白燕尾服")
        case .roll:     return ("花卷", "Hanami", "三花短尾")
        case .cocoa:    return ("可可", "Cocoa", "暹罗重点色")
        case .opal:     return ("雪梨", "Opal", "异瞳白长毛")
        case .toast:    return ("年糕", "Toast", "短腿金虎斑")
        case .lilac:    return ("芋泥", "Lilac", "丁香灰折耳")
        case .lihua:    return ("栗子", "Chestnut", "中华狸花猫")
        }
    }

    var name: String { profile.name }
    var englishName: String { profile.english }
    var description: String { profile.coat }
    var longHair: Bool { traits.mane > 0 }

    var palette: CoatPalette {
        switch self {
        case .apricot:
            return CoatPalette(
                fur: V3(0.933, 0.557, 0.208),
                stripe: V3(0.773, 0.373, 0.078),
                rim: V3(0.706, 0.322, 0.059),
                eye: V3(1.000, 0.953, 0.839),
                pupil: V3(0.114, 0.051, 0.016),
                lid: V3(0.290, 0.122, 0.024),
                hollowEye: 0,
                mouth: V3(0.420, 0.078, 0.125),
                innerEar: V3(0.970, 0.695, 0.455)
            )
        case .milkTea:
            return CoatPalette(
                fur: V3(0.851, 0.659, 0.494),
                stripe: V3(0.612, 0.384, 0.251),
                rim: V3(0.518, 0.306, 0.188),
                eye: V3(1.000, 0.965, 0.898),
                pupil: V3(0.173, 0.094, 0.063),
                lid: V3(0.310, 0.169, 0.114),
                hollowEye: 0,
                mouth: V3(0.450, 0.145, 0.165),
                innerEar: V3(0.935, 0.775, 0.640)
            )
        case .smoke:
            return CoatPalette(
                fur: V3(0.561, 0.620, 0.690),
                stripe: V3(0.341, 0.400, 0.471),
                rim: V3(0.263, 0.314, 0.380),
                eye: V3(0.98, 0.732, 0.343),
                pupil: V3(0.114, 0.149, 0.200),
                lid: V3(0.220, 0.271, 0.337),
                hollowEye: 0,
                mouth: V3(0.560, 0.245, 0.300),
                innerEar: V3(0.750, 0.765, 0.815)
            )
        case .midnight:
            return CoatPalette(
                fur: V3(0.039, 0.039, 0.047),
                stripe: V3(0.090, 0.090, 0.110),
                rim: V3(0.255, 0.255, 0.263),
                eye: V3(0.918, 0.718, 0.235),
                pupil: V3(0.039, 0.039, 0.047),
                lid: V3(0.918, 0.718, 0.235),
                hollowEye: 1,
                mouth: V3(0.639, 0.165, 0.220),
                innerEar: V3(0.135, 0.125, 0.140)
            )
        case .ginkgo:
            return CoatPalette(
                fur: V3(0.829, 0.828, 0.839),
                stripe: V3(0.450, 0.439, 0.463),
                rim: V3(0.512, 0.481, 0.497),
                eye: V3(0.792, 0.813, 0.470),
                pupil: V3(0.113, 0.094, 0.103),
                lid: V3(0.198, 0.164, 0.172),
                hollowEye: 0,
                mouth: V3(0.434, 0.198, 0.232),
                innerEar: V3(0.930, 0.699, 0.697)
            )
        case .cloud:
            return CoatPalette(fur:V3(0.955,0.945,0.923),stripe:V3(0.403,0.438,0.500),
                rim:V3(0.390,0.389,0.464),eye:V3(0.399,0.819,0.978),pupil:V3(0.062,0.121,0.217),
                lid:V3(0.121,0.187,0.273),hollowEye:0,mouth:V3(0.573,0.291,0.343),innerEar:V3(0.941,0.676,0.710))
        case .sesame:
            return CoatPalette(fur:V3(0.111,0.124,0.172),stripe:V3(0.066,0.078,0.131),
                rim:V3(0.054,0.053,0.088),eye:V3(0.739,0.873,0.407),pupil:V3(0.049,0.059,0.078),
                lid:V3(0.093,0.083,0.123),hollowEye:0,mouth:V3(0.43,0.142,0.218),innerEar:V3(0.954,0.65,0.67))
        case .roll:
            return CoatPalette(fur:V3(0.996,0.957,0.879),stripe:V3(0.953,0.532,0.214),
                rim:V3(0.493,0.260,0.143),eye:V3(0.992,0.795,0.327),pupil:V3(0.142,0.101,0.104),
                lid:V3(0.204,0.127,0.119),hollowEye:0,mouth:V3(0.503,0.146,0.226),innerEar:V3(0.992,0.697,0.649))
        case .cocoa:
            return CoatPalette(fur:V3(0.970,0.862,0.715),stripe:V3(0.292,0.186,0.172),
                rim:V3(0.351,0.236,0.193),eye:V3(0.318,0.813,1.0),pupil:V3(0.052,0.1,0.181),
                lid:V3(0.082,0.048,0.041),hollowEye:0,mouth:V3(0.181,0.074,0.076),innerEar:V3(0.788,0.503,0.452))
        case .opal:
            return CoatPalette(fur:V3(0.996,0.988,0.975),stripe:V3(0.826,0.850,0.901),
                rim:V3(0.612,0.582,0.637),eye:V3(0.371,0.818,0.988),pupil:V3(0.109,0.115,0.171),
                lid:V3(0.246,0.192,0.217),hollowEye:0,mouth:V3(0.547,0.219,0.265),innerEar:V3(1,0.697,0.736))
        case .toast:
            return CoatPalette(fur:V3(0.977,0.721,0.394),stripe:V3(0.596,0.290,0.107),
                rim:V3(0.551,0.293,0.132),eye:V3(0.673,0.845,0.472),pupil:V3(0.145,0.098,0.047),
                lid:V3(0.331,0.155,0.068),hollowEye:0,mouth:V3(0.471,0.14,0.133),innerEar:V3(0.976,0.67,0.506))
        case .lilac:
            return CoatPalette(fur:V3(0.705,0.664,0.752),stripe:V3(0.468,0.422,0.545),
                rim:V3(0.363,0.299,0.419),eye:V3(0.997,0.716,0.278),pupil:V3(0.139,0.102,0.169),
                lid:V3(0.228,0.193,0.297),hollowEye:0,mouth:V3(0.433,0.183,0.259),innerEar:V3(0.902,0.648,0.744))
        case .lihua:
            return CoatPalette(fur:RGBColor(0x988A76).vector,stripe:RGBColor(0x251F1B).vector,
                rim:V3(0.205,0.144,0.122),eye:RGBColor(0xF4D66B).vector,pupil:V3(0.092,0.068,0.052),
                lid:V3(0.124,0.081,0.061),hollowEye:0,mouth:V3(0.353,0.122,0.134),innerEar:V3(0.934,0.652,0.572))
        case .rose:
            return CoatPalette(
                fur: V3(0.949, 0.604, 0.557),
                stripe: V3(0.780, 0.380, 0.337),
                rim: V3(0.682, 0.302, 0.263),
                eye: V3(1.000, 0.957, 0.918),
                pupil: V3(0.220, 0.094, 0.094),
                lid: V3(0.369, 0.157, 0.141),
                hollowEye: 0,
                mouth: V3(0.490, 0.115, 0.155),
                innerEar: V3(0.985, 0.745, 0.695)
            )
        }
    }
}
