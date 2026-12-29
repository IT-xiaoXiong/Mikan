import Foundation
import Combine

final class Preferences: ObservableObject {
    static let key = "mikan.preferences.v1"
    let customCats: CustomCatStore
    let reminders: ReminderCenter
    @Published var options: Options {
        didSet {
            if let id = options.customCatID, options.activeCustomCat == nil {
                options.activeCustomCat = customCats[id]
            }
            if let defaults, let data=try? JSONEncoder().encode(options) {
                defaults.set(data,forKey:Self.key)
            }
            if oldValue != options { changed?(options) }
        }
    }
    private static let deskKey = "mikan.desk.v1"
    @Published var desk: DeskRules {
        didSet {
            guard oldValue != desk else { return }
            if let defaults, let data=try? JSONEncoder().encode(desk) {
                defaults.set(data,forKey:Self.deskKey)
            }
            deskChanged?(desk)
        }
    }
    @Published var shortcutUnavailable = false
    var deskChanged: ((DeskRules) -> Void)?
    @Published var names: CatNames
    @Published var demo: Demo = .play
    @Published var topPreview: TopScenario = .notchPeek
    @Published var onTop = false
    @Published var paused = false
    var playsOnTop: Bool { options.top.scope == .topOnly || (options.top.scope == .both && onTop) }
    func canPlay(_ action: Pastime) -> Bool {
        !paused && (!playsOnTop || action.topScene.map(options.top.allows) == true)
    }
    @Published var tab = 0 {
        didSet {
            guard tab != oldValue else { return }
            // 两页来回切换时保留同一个动作，只替换预览场地。
            if tab == 3 {
                topPreview = oldValue == 2 ? demo.pastime?.topScene ?? .notchPeek : .notchPeek
                demo = .play
            } else if tab == 2 {
                demo = oldValue == 3 ? topPreview.desktopDemo ?? .keyboard : .keyboard
            } else if demo.pastime != nil || demo.topScene != nil {
                demo = .play
            }
        }
    }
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
    var visitTop: ((TopScenario) -> Void)?
    private let defaults: UserDefaults?
    init(renderer: Renderer, defaults: UserDefaults?, preview: Coat? = nil) {
        self.defaults = defaults
        reminders = ReminderCenter(defaults:defaults)
        customCats = CustomCatStore(renderer:renderer,defaults:defaults)
        names = CatNames(defaults:defaults ?? .standard,persist:defaults != nil)
        desk = defaults?.data(forKey:Self.deskKey)
            .flatMap { try? JSONDecoder().decode(DeskRules.self,from:$0) } ?? DeskRules(language:defaults == nil ? .chinese : .automatic)
        var initial = Options()
        if let data=defaults?.data(forKey:Self.key),
           let saved=try? JSONDecoder().decode(Options.self,from:data) {
            initial = saved
        }
        // An optional launch preview leaves the saved appearance alone until
        // the user explicitly chooses a cat or edits their options.
        if let preview { initial.select(preview) }
        else if let id = initial.customCatID { initial.activeCustomCat = customCats[id] }
        options = initial
        customCats.changed = { [weak self] id,cat in
            guard let self, cat != nil || self.options.customCatID == id else { return }
            self.options.activeCustomCat = cat
        }
    }
}
