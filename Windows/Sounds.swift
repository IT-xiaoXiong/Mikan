import Foundation

// Export the shared menu and locally synthesized short effects for Win32.
@main struct ExportSounds {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        func literal(_ name: String) throws -> String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            return "L" + String(decoding:try encoder.encode(name),as:UTF8.self)
        }
        var rows = "static const struct { int kind; const wchar_t *name, *group; int shared; } toys[] = {\n"
        for group in Pastime.menu {
            for (i,action) in group.entries.enumerated() {
                let title = i == 0 && !group.title.isEmpty ? try literal(group.title) : "NULL"
                rows += "    {\(action.rawValue),\(try literal(action.name)),\(title),\(action.topScene == nil ? 0 : 1)},\n"
            }
        }
        rows += "};\n"
        rows += "enum { DAILY_SCENES = \(TopScenario.daily.count) };\n"
        rows += "static const struct { int kind; const wchar_t *name; } shelfGames[] = {\n"
        for scene in TopScenario.activities {
            rows += "    {\(scene.rawValue),\(try literal(scene.name))},\n"
        }
        rows += "};\n"
        try rows.write(to:folder.appendingPathComponent("actions.h"),atomically:true,encoding:.utf8)
        let demos = try Demo.desktop.map { try literal($0.name) }.joined(separator:",")
        var preview = "static const wchar_t *demos[]={\(demos)};\n"
        preview += "static const struct { const wchar_t *name, *hint; } lessons[]={\n"
        for lesson in PlayLesson.allCases {
            preview += "    {\(try literal(lesson.title)),\(try literal(lesson.hint))},\n"
        }
        preview += "};\n"
        try preview.write(to:folder.appendingPathComponent("demos.h"),atomically:true,encoding:.utf8)
        for cue in Cue.allCases {
            try Foley.wave(cue).write(to: folder.appendingPathComponent("cue\(cue.rawValue).wav"))
        }
    }
}
