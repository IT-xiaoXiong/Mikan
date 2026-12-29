import Foundation

enum AppLanguage: Int, Codable, CaseIterable {
    case automatic, chinese, english
    var name: String { ["跟随系统","简体中文","English"][rawValue] }
    var usesEnglish: Bool {
        self == .english || (self == .automatic && !(Locale.preferredLanguages.first ?? "zh").hasPrefix("zh"))
    }
}

struct DeskRules: Codable, Equatable {
    var language: AppLanguage = .automatic
    var shortcut = false
    var fullscreen = false
    var applications: [String:String] = [:]

    // Both rectangles are global desktop coordinates, including negative
    // origins. A window zoomed only to the work area is not fullscreen.
    func shouldHide(appID: String?, window: V4?, displays: [V4]) -> Bool {
        if let appID, applications[appID] != nil { return true }
        guard fullscreen, let w=window, w.x < w.z, w.y < w.w else { return false }
        return displays.contains { d in
            d.z>d.x && d.w>d.y && w.x<=d.x+1 && w.y<=d.y+1 && w.z>=d.z-1 && w.w>=d.w-1
        }
    }
}

struct PauseState: Equatable {
    var manual = false
    var automatic = false
    var hidden: Bool { manual || automatic }
}
