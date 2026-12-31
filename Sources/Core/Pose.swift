import Foundation
import simd

// Windows 桥接和 WAV 资源共用编号，新增音效只在末尾追加。
enum Cue: Int32, CaseIterable {
    case pat = 1, hop, rumble, dazed, wake, yowl, munch, scratch, chirp, purr, click, toy, hiss
    case lap, sneeze, rustle, chatter, yawn, huff, chime

    // Retune vocalizations only. The environment (keyboard, toy, etc.)
    // sounds the same for every coat. Windows patches the same WAV fields.
    func playbackRate(_ coat: Coat?) -> Int {
        guard let coat, [.wake,.yowl,.purr,.sneeze,.chatter,.yawn,.huff].contains(self) else { return 24000 }
        return 22800 + (coat.rawValue * 877 + 1200) % 2400
    }
}

// The fingertip accelerates into a short plant, then curls back under the shoulder.
// All ages are measured from button down (or from the end of waking).
enum PawBeat {
    static let contact: Float = 0.185
    static func amount(_ age: Float) -> Float { window(age, 0, 0.095, 0.265, 0.42) }
    static func drop(_ age: Float) -> Float {
        let x = sat((age - 0.108) / (contact - 0.108))
        return x * x * (1.36 - 0.36 * x)
    }
    static func press(_ age: Float) -> Float { window(age, 0.134, contact, 0.222, 0.345) }
    static func rebound(_ age: Float) -> Float { window(age, 0.248, 0.308, 0.318, 0.416) }
}

struct Pose {
    var expression = Expression()
    var activity = ActivityPose()
    var notchClip = V4.zero  // 局部 UV，全零时不裁切
    var renderSize: Float = 0
    var framingX: Float = 0  // Settings camera only, after the feet are solved.
    var peekSide: Float = 0, peekTilt: Float = 0, eating: Float = 0
    var typingCheer: Float = 0, teaserResponse: Float = 0
    var boxDepth: Float = 0
    var opacity: Float = 1
    var clearance = V4.zero
    var clearanceScale: Float = 1
    // w < 0 draws a tutorial marker. For w > 0, z < 0 selects the ink
    // silhouette with w as its blend. Otherwise z/w are the two radii.
    var visibleClearance: V4 {
        V4(clearance.x,clearance.y,clearance.z*clearanceScale,clearance.w*clearanceScale)
    }
    var peekOffset = V2.zero
    var time: Float = 0, energy: Float = 0.85
    var yaw: Float = -0.58, look: Float = 0, turn: Float = 0
    var phase: Float = 0, walk: Float = 0, run: Float = 0
    var left: Float = 0, right: Float = 0, hop: Float = 0, grip: Float = 0
    var sit: Float = 0, sleep: Float = 0, stretch: Float = 0
    var drowsy: Float = 0, gather: Float = 0, sprawl: Float = 0
    var tailRise: Float = 1, tailCurl: Float = 0
    var wheelPaw = WheelPaw()
    var roll: Float = 0, tuck: Float = 0, dazed: Float = 0, fall: Float = 0
    var stepScale: Float = 1
    var stride: Float = 1.95, bend: Float = 0, brake: Float = 0
    var feet: [PawTarget] = []
    var gallop = SprintContacts()
    var plantWeight: Float = 0, footBob: Float = 0, weightShift: Float = 0
    var backing: Float = 0, attention: Float = 0
    var flinch: Float = 0, interest: Float = 0, tilt: Float = 0
    // Progress, not elapsed typing time. The eyes close before the paws rise.
    var coverEyes: Float = 0
    var bedtime: Float = 0, slowBlink: Float = 0, dream: Float = 0
    var backwardStride = V2.zero
    // Horizontal projection of the neutral head measured in cat units.
    // Sitting folds the forequarters back under the chin.
    var foreheadX: Float { sin(yaw)*lerp(0.85,0.40,sit) }
    var pawPress: Float { max(PawBeat.press(leftAge) * left, PawBeat.press(rightAge) * right) }
    var pawLift: Float { max(left * (1 - PawBeat.drop(leftAge)), right * (1 - PawBeat.drop(rightAge))) }
    var squash: Float = 1.0, happy: Float = 0, mouthOpen: Float = 0
    var leftAge: Float = 10, rightAge: Float = 10
    var tailLag = [Float](repeating: 0, count: 12)
    var tailDrop = [Float](repeating: 0, count: 12)
    var simulatedTail = false
    var touchedEar = V2.zero
    var tailSide: Float = 1
    var tailRest = V3.zero  // delayed seat, ledge support and hip turn
}
