import Foundation
import simd

struct CoatPalette {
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

    private var profile: (name: String, english: String, coat: String) {
        switch self {
        case .apricot:  return ("蜜柑", "Mikan", "橘白虎斑")
        case .milkTea:  return ("奶茶", "Milk Tea", "奶茶色")
        case .smoke:    return ("银灰", "Smoke", "银灰色")
        case .midnight: return ("小黑", "Midnight", "黑色")
        case .rose:     return ("桃酥", "Peach", "蜜桃色")
        case .ginkgo:   return ("银杏", "Ginkgo", "长毛银渐层")
        }
    }

    var name: String { profile.name }
    var englishName: String { profile.english }
    var description: String { profile.coat }
    var longHair: Bool { self == .ginkgo }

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
                eye: V3(0.961, 0.980, 1.000),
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
