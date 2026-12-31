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
        func taskbarLabel(_ scene: TopScenario) -> String {
            scene == .notchPeek ? "边缘偷看" : scene == .tapIcon ? "拍托盘图标" : scene.name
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
            rows += "    {\(scene.rawValue),\(try literal(taskbarLabel(scene)))},\n"
        }
        rows += "};\n"
        let demoKinds = Demo.desktop.map { String($0.pastime?.rawValue ?? -1) }.joined(separator:",")
        rows += "static const int demoKinds[]={\(demoKinds)};\n"
        try rows.write(to:folder.appendingPathComponent("actions.h"),atomically:true,encoding:.utf8)
        let demos = try Demo.desktop.map { try literal($0.name) }.joined(separator:",")
        var preview = "static const wchar_t *demos[]={\(demos)};\n"
        // 直接按 barOff 低五位导出，设置页和模拟器使用同一套筛选规则。
        preview += "static const struct { int filter, count; const wchar_t *hint; } barChoices[] = {\n"
        for bits in 0..<32 {
            let top = TopPlayOptions(freeRoam:bits & 1 == 0,notchZone:bits & 2 == 0,trayZone:bits & 4 == 0,
                                     dailyLife:bits & 8 == 0,chaseAndToys:bits & 16 == 0)
            preview += "    {\(top.activityFilter.rawValue),\(top.activityCount),\(try literal(top.activityHint))},\n"
        }
        preview += "};\n"
        let quick = [TopScenario.notchPeek,.topEat,.litter,.butterfly].map {
            String(TopScenario.activities.firstIndex(of:$0)!)
        }.joined(separator:",")
        preview += "static const int barQuick[]={\(quick)};\n"
        let shelf = try TopScenario.activities.map { try literal(taskbarLabel($0)) }.joined(separator:",")
        preview += "static const wchar_t *shelfNames[]={\(shelf)};\n"
        preview += "static const struct { const wchar_t *name, *hint; } lessons[]={\n"
        for lesson in PlayLesson.allCases {
            preview += "    {\(try literal(lesson.title)),\(try literal(lesson.hint))},\n"
        }
        preview += "};\n"
        try preview.write(to:folder.appendingPathComponent("demos.h"),atomically:true,encoding:.utf8)
        func list(_ name: String, _ choices: [String]) throws -> String {
            let values = try choices.map(literal).joined(separator:",")
            return "static const wchar_t *\(name)[]={\(values)};\n"
        }
        let prompts = [false,true].map { AgentRequest.mcpPrompt(json:"%ls",english:$0) }
        try list("mcpPrompts",prompts).write(to:folder.appendingPathComponent("mcp_prompt.h"),atomically:true,encoding:.utf8)
        var studio = "static const wchar_t *aiPrompt=\(try literal(CustomCatRecipe.aiPromptTemplate));\n"
        studio += try list("patterns",CatPattern.allCases.map(\.name))
        studio += try list("hats",CatHat.allCases.map(\.name))
        studio += try list("necks",CatNeck.allCases.map(\.name))
        studio += try list("traits",PersonalityPreset.allCases.map(\.rawValue))
        studio += try list("templates",CustomCatRecipe.inspirations.map(\.name))
        try studio.write(to:folder.appendingPathComponent("recipes.h"),atomically:true,encoding:.utf8)
        try list("performances",ReminderAction.allCases.map(\.name))
            .write(to:folder.appendingPathComponent("performances.h"),atomically:true,encoding:.utf8)
        for cue in Cue.allCases {
            try Foley.wave(cue).write(to: folder.appendingPathComponent("cue\(cue.rawValue).wav"))
        }
    }
}
