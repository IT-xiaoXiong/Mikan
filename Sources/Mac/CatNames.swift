import Foundation

/// Keep names outside the app bundle and the versioned animation options.
/// A coat's numeric ID survives changes to the catalog name and language.
struct CatNames {
    private let store: UserDefaults?
    private var nicknames: [Coat: String] = [:]

    private static func key(_ coat: Coat) -> String { "mikan.catName.v1.\(coat.rawValue)" }

    init(defaults: UserDefaults = .standard, persist: Bool = true) {
        store = persist ? defaults : nil
        for coat in Coat.allCases {
            if let value = defaults.string(forKey: Self.key(coat)) {
                nicknames[coat] = Self.validated(value)
            }
        }
    }

    static func validated(_ value: String) -> String? {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...8).contains(name.count),
              name.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else { return nil }
        return name
    }

    subscript(_ coat: Coat) -> String { nicknames[coat] ?? coat.name }

    func display(_ coat: Coat, english: Bool) -> String {
        nicknames[coat] ?? (english ? coat.englishName : coat.name)
    }

    func subtitle(for coat: Coat) -> String {
        guard let name = nicknames[coat] else { return coat.englishName }
        let latin = name.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false)?
            .replacingOccurrences(of: " ", with: "")
        guard let latin, !latin.isEmpty, latin != name else { return coat.description }
        return latin
    }

    mutating func rename(_ coat: Coat, to value: String) {
        guard let name = Self.validated(value) else { return }
        nicknames[coat] = name
        store?.set(name, forKey: Self.key(coat))
    }

    mutating func restore(_ coat: Coat) {
        nicknames[coat] = nil
        store?.removeObject(forKey: Self.key(coat))
    }
}
