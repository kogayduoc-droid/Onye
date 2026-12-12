import Foundation

struct NamedPlaybackSession: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let savedAt: Double
    let snapshot: PlaybackSnapshot
}

struct NamedSessionCapture {
    let snapshot: PlaybackSnapshot
    let skippedRemote: Int
    let skippedUnavailable: Int
    let skippedDuplicates: Int
}

enum NamedPlaybackSessions {
    static let maximum = 20
    static let maximumTracks = 5_000
    static let maximumDataBytes = 4_000_000
    static func valid(_ sessions: [NamedPlaybackSession]) -> Bool {
        sessions.count <= maximum && Set(sessions.map(\.id)).count == sessions.count && sessions.allSatisfy { session in
            let s = session.snapshot
            return !session.name.isEmpty && session.name == session.name.trimmingCharacters(in: .whitespacesAndNewlines) &&
                session.name.count <= 120 && !session.name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) &&
                session.savedAt.isFinite && (0...LocalLastListens.maximumTimestamp).contains(session.savedAt) &&
                !s.currentID.isEmpty && s.currentID.utf8.count <= 2_000 && (1...maximumTracks).contains(s.queueIDs.count) &&
                s.queueIDs.contains(s.currentID) && Set(s.queueIDs).count == s.queueIDs.count &&
                s.queueIDs.allSatisfy { !$0.isEmpty && $0.utf8.count <= 2_000 } &&
                s.position.isFinite && (0...PlaybackSnapshotRules.maximumPosition).contains(s.position) && (0...2).contains(s.repeatMode)
        }
    }
    static func capture(current: String, queue: [QueuePlaylistItem], available: Set<String>, position: Double,
                        shuffle: Bool, repeatMode: Int) -> NamedSessionCapture? {
        guard available.contains(current), !current.isEmpty, current.utf8.count <= 2_000,
              position.isFinite, (0...PlaybackSnapshotRules.maximumPosition).contains(position), (0...2).contains(repeatMode) else { return nil }
        var ids: [String] = [], seen = Set<String>()
        var remote = 0, unavailable = 0, duplicate = 0
        for item in queue {
            guard item.isLocal else { remote += 1; continue }
            guard !item.id.isEmpty, item.id.utf8.count <= 2_000, available.contains(item.id) else { unavailable += 1; continue }
            guard seen.insert(item.id).inserted else { duplicate += 1; continue }
            ids.append(item.id)
            if ids.count > maximumTracks { return nil }
        }
        if !seen.contains(current) { ids.insert(current, at: 0) }
        guard ids.count <= maximumTracks else { return nil }
        let snapshot = PlaybackSnapshot(currentID: current, queueIDs: ids, position: position, shuffle: shuffle, repeatMode: repeatMode)
        return NamedSessionCapture(snapshot: snapshot, skippedRemote: remote, skippedUnavailable: unavailable, skippedDuplicates: duplicate)
    }
    static func sameStructure(_ first: PlaybackSnapshot, _ second: PlaybackSnapshot) -> Bool {
        first.currentID == second.currentID && first.queueIDs == second.queueIDs && first.shuffle == second.shuffle && first.repeatMode == second.repeatMode
    }
}
