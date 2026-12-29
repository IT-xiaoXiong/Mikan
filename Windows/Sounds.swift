import Foundation

// Serialize the same locally synthesized short effects that play on macOS.
@main struct ExportSounds {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for cue in Cue.allCases {
            try Foley.wave(cue).write(to: folder.appendingPathComponent("cue\(cue.rawValue).wav"))
        }
    }
}
