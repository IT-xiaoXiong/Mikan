import Foundation

// Shared with the Win32 build. UI strings can be translated without
// rewriting the settings document or any nickname chosen by the user.
enum Interface {
    static var english = AppLanguage.automatic.usesEnglish
    static let table: [String:String] = {
        guard let url=Bundle.main.url(forResource:"Interface",withExtension:"json"),
              let data=try? Data(contentsOf:url),
              let entries=try? JSONDecoder().decode([String:String].self,from:data) else { return [:] }
        return entries
    }()
}

func tr(_ text: String) -> String {
    if Interface.english, let translation=Interface.table[text] { return translation }
    return text
}
