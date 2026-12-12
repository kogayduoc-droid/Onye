import Foundation

/// Một lượt đủ điều kiện theo bộ đếm iOS, không chứa URL hay thời lượng nghe thực tế.
struct LocalListenEvent: Codable, Equatable, Identifiable {
    let id: UUID
    let filename: String
    let timestamp: Double
}

enum LocalListenEvents {
    static let key = "onye.listenEvents.v1"
    static let maximumEvents = 1_000
    static let maximumBytes = 3_000_000
    enum State: Equatable {
        case disabled
        case enabled([LocalListenEvent])
        case invalid
    }

    static func valid(_ events: [LocalListenEvent]) -> Bool {
        guard events.count <= maximumEvents else { return false }
        var ids = Set<UUID>()
        return events.allSatisfy { event in
            ids.insert(event.id).inserted && !event.filename.isEmpty && event.filename != "." && event.filename != ".." &&
            event.filename.utf8.count <= 2_000 && !event.filename.contains("/") && !event.filename.contains("\\") &&
            !event.filename.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) &&
            event.timestamp.isFinite && (0...LocalLastListens.maximumTimestamp).contains(event.timestamp)
        }
    }

    static func read(_ defaults: UserDefaults) -> State {
        guard let raw = defaults.object(forKey: key) else { return .disabled }
        guard let data = raw as? Data, data.count <= maximumBytes,
              let events = try? JSONDecoder().decode([LocalListenEvent].self, from: data), valid(events) else { return .invalid }
        return .enabled(events)
    }

    /// Bảo vệ dữ liệu lỗi và thay đổi ngoài dự kiến. UserDefaults không hỗ trợ compare-and-swap nguyên tử.
    static func write(_ events: [LocalListenEvent], expected: State, defaults: UserDefaults) -> Bool {
        guard expected != .invalid, valid(events), read(defaults) == expected,
              let encoded = try? JSONEncoder().encode(events), encoded.count <= maximumBytes else { return false }
        defaults.set(encoded, forKey: key)
        return true
    }

    static func disable(expected: [LocalListenEvent], defaults: UserDefaults) -> Bool {
        guard read(defaults) == .enabled(expected) else { return false }
        defaults.removeObject(forKey: key)
        return true
    }

    static func adding(_ event: LocalListenEvent, to events: [LocalListenEvent]) -> [LocalListenEvent]? {
        guard valid(events), valid([event]), !events.contains(where: { $0.id == event.id }) else { return nil }
        return Array(([event] + events).prefix(maximumEvents))
    }
}

struct LocalListenEventRemovalPlan {
    let before: [LocalListenEvent]
    let selected: [LocalListenEvent]
    let after: [LocalListenEvent]
}

enum LocalListenEventRemoval {
    static func plan(events: [LocalListenEvent], ids: Set<UUID>) -> LocalListenEventRemovalPlan? {
        guard LocalListenEvents.valid(events), !ids.isEmpty, ids.count <= LocalListenEvents.maximumEvents else { return nil }
        let selected = events.filter { ids.contains($0.id) }
        guard selected.count == ids.count else { return nil }
        return LocalListenEventRemovalPlan(before: events, selected: selected, after: events.filter { !ids.contains($0.id) })
    }
}
