import Foundation
import Combine

// 提醒保存当时的剧本副本，编辑或删除本机短剧不会改变已排好的提醒。
final class CustomActionStore: ObservableObject {
    static let key = "mikan.customActions.v1"
    static let limit = 24
    enum Failure: Error { case full }

    @Published private(set) var presets: [CustomActionPreset] = []
    private let defaults: UserDefaults?

    private struct LossyPreset: Decodable {
        let value: CustomActionPreset?
        init(from decoder: Decoder) throws {
            value = try? CustomActionPreset(from:decoder)
        }
    }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        if let data = defaults?.data(forKey:Self.key),
           let saved = try? JSONDecoder().decode([LossyPreset].self,from:data) {
            presets = Array(saved.compactMap(\.value).prefix(Self.limit))
        }
    }

    func save(_ preset: CustomActionPreset) throws {
        var next = presets
        if let index = next.firstIndex(where:{ $0.id == preset.id }) {
            next[index] = preset
        } else {
            guard next.count < Self.limit else { throw Failure.full }
            next.append(preset)
        }
        try update(next)
    }

    func delete(_ id: String) throws {
        try update(presets.filter { $0.id != id })
    }

    private func update(_ next: [CustomActionPreset]) throws {
        defaults?.set(try JSONEncoder().encode(next),forKey:Self.key)
        presets = next
    }
}
