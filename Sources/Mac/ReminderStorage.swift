import Foundation

// 兼容解码仅适用于本机旧存档。逐条校验，避免一条损坏的记录重置整个日程。
enum ReminderStorage {
    private struct Record<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) { value = try? Value(from:decoder) }
    }

    private struct SavedQueue: Decodable {
        let deferred: [Record<QueueSnapshot.Deferred>]
        let sticky: [Record<CompanionMessage>]
    }

    private static func read<Value: Decodable>(_ type: Value.Type, from data: Data?) -> Value? {
        guard let data else { return nil }
        let decoder = JSONDecoder()
        decoder.userInfo[ActionScript.restoringReminder] = true
        return try? decoder.decode(type,from:data)
    }

    static func rules(from data: Data?) -> [ReminderRule] {
        guard let records = read([Record<ReminderRule>].self,from:data) else { return ReminderRule.presets }
        let rules = records.compactMap(\.value)
        return rules.isEmpty && !records.isEmpty ? ReminderRule.presets : rules
    }

    static func history(from data: Data?) -> [MessageHistoryEntry] {
        read([Record<MessageHistoryEntry>].self,from:data)?.compactMap(\.value) ?? []
    }

    static func snapshot(from data: Data?) -> QueueSnapshot {
        guard let saved = read(SavedQueue.self,from:data) else { return QueueSnapshot() }
        return QueueSnapshot(deferred:saved.deferred.compactMap(\.value),sticky:saved.sticky.compactMap(\.value))
    }
}
