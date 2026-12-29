import Foundation

// Serialize the same locally synthesized short effects that play on macOS.
@main struct ExportSounds {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        let cues: [Cue] = [.pat, .hop, .rumble, .dazed, .wake, .yowl,.purr,.click,.toy,.hiss]
        for (i, cue) in cues.enumerated() {
            try Foley.wave(cue).write(to: folder.appendingPathComponent("cue\(i+1).wav"))
        }
    }
}
