import Foundation

enum AppLanguage: Int, Codable, CaseIterable {
    case automatic, chinese, english
    var name: String { ["跟随系统","简体中文","English"][rawValue] }
    var usesEnglish: Bool {
        self == .english || (self == .automatic && !(Locale.preferredLanguages.first ?? "zh").hasPrefix("zh"))
    }
}

struct ShortcutBinding: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var label: String
    // kVK_ANSI_M、controlKey | optionKey，保留纯 Foundation 偏好读写。
    static let standard = ShortcutBinding(keyCode:46,modifiers:0x1800,label:"⌃⌥M")
}

enum MeetingPrivacy {
    static let presets = [
        "us.zoom.xos":"Zoom", "com.tencent.meeting":"腾讯会议", "com.tencent.wemeet":"腾讯会议",
        "com.electron.lark":"飞书", "com.microsoft.teams2":"Microsoft Teams",
        "com.microsoft.teams":"Teams Classic", "com.alibaba.DingTalkMac":"钉钉",
        "com.obsproject.obs-studio":"OBS Studio", "com.loom.desktop":"Loom"
    ]
}

struct DeskRules: Codable, Equatable {
    var language: AppLanguage = .automatic
    var shortcut = false
    var fullscreen = false
    var applications: [String:String] = [:]
    var shortcutKey: ShortcutBinding?
    var autoHideInMeeting: Bool?
    var meetingApps: [String:String]?
    var lowPowerCap30: Bool?

    var meetingList: [String:String] {
        get { meetingApps ?? MeetingPrivacy.presets }
        set { meetingApps = newValue }
    }

    func detectsMeeting(_ running: [String]) -> Bool {
        autoHideInMeeting == true && running.contains { meetingList[$0] != nil }
    }

    static func renderRate(_ target: Int, cap: Bool, conserving: Bool) -> Int {
        cap && conserving ? min(target,30) : target
    }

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
    var meetingManual = false
    var meetingAuto = false
    var suppressesBubbles: Bool { meetingManual || meetingAuto }
    var hidden: Bool { manual || automatic || suppressesBubbles }
}
