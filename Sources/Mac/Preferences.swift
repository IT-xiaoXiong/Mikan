import Foundation
import Combine

final class Preferences: ObservableObject {
    static let key = "mikan.preferences.v1"
    @Published var options: Options {
        didSet {
            if persist, let data=try? JSONEncoder().encode(options) {
                UserDefaults.standard.set(data,forKey:Self.key)
            }
            if oldValue != options { changed?(options) }
        }
    }
    private static let deskKey = "mikan.desk.v1"
    @Published var desk: DeskRules {
        didSet {
            guard oldValue != desk else { return }
            if persist, let data=try? JSONEncoder().encode(desk) {
                UserDefaults.standard.set(data,forKey:Self.deskKey)
            }
            deskChanged?(desk)
        }
    }
    @Published var shortcutUnavailable = false
    var deskChanged: ((DeskRules) -> Void)?
    @Published var names: CatNames
    @Published var demo: Demo = .play
    @Published var tab = 0
    @Published private(set) var replay = 0
    private var previousPreview = Demo.play
    func teach(_ lesson: PlayLesson = .stroke) {
        if demo.lesson == nil { previousPreview = demo }
        demo = Demo.guides[lesson.rawValue]
        replay += 1
    }
    func finishLesson() { demo = previousPreview }
    @Published var letterState = LetterState.waiting
    var changed: ((Options) -> Void)?
    var perform: ((Pastime) -> Void)?
    private let persist: Bool
    init(persist: Bool, preview: Coat? = nil) {
        self.persist=persist
        desk = persist ? UserDefaults.standard.data(forKey:Self.deskKey)
            .flatMap { try? JSONDecoder().decode(DeskRules.self,from:$0) } ?? DeskRules() : DeskRules(language:.chinese)
        names = CatNames(persist: persist)
        var initial = Options()
        if persist, let data=UserDefaults.standard.data(forKey:Self.key),
           let saved=try? JSONDecoder().decode(Options.self,from:data) {
            initial = saved
        }
        // An optional launch preview leaves the saved appearance alone until
        // the user explicitly chooses a cat or edits their options.
        if let preview { initial.coatIndex = preview.rawValue }
        options = initial
    }
}
