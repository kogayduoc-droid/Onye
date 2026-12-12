import Foundation

enum BatchOverrideField: String, CaseIterable, Identifiable {
    case artist = "Nghệ sĩ", album = "Album", genre = "Thể loại", albumArtist = "Nghệ sĩ album", discNumber = "Số đĩa"
    case trackGain = "ReplayGain bài (dB)", trackPeak = "ReplayGain peak bài"
    case albumGain = "ReplayGain album (dB)", albumPeak = "ReplayGain peak album"
    var id: String { rawValue }
    var isGain: Bool { self == .trackGain || self == .albumGain }
    var isPeak: Bool { self == .trackPeak || self == .albumPeak }
    func accepts(_ text: String) -> Bool {
        if self == .discNumber { return TrackOverride.number(text) != nil }
        if isGain { return ReplayGainTags.gain(text) != nil }
        if isPeak { return ReplayGainTags.peak(text) != nil }
        guard let clean = TrackOverride.cleaned(text) else { return false }
        return TrackOverride(genre: clean).isValid
    }
}

enum BatchOverrideOperation { case set(String), clear }

struct BatchOverridePlan {
    let values: [String: TrackOverride]
    let changed: Int
    let unchanged: Int
    let unavailable: Int
    let overLimit: Int
}

enum BatchTrackOverrides {
    static let maximumBatch = 1_000
    static let maximumEntries = 50_000

    static func plan(existing: [String: TrackOverride], candidates: [String], available: Set<String>,
                     field: BatchOverrideField, operation: BatchOverrideOperation, limit: Int = maximumEntries) -> BatchOverridePlan? {
        let newValue: String?
        switch operation {
        case .clear: newValue = nil
        case .set(let raw):
            guard field.accepts(raw), let clean = TrackOverride.cleaned(raw) else { return nil }
            newValue = clean
        }
        var result = existing, seen = Set<String>()
        var changed = 0, unchanged = 0, unavailable = 0, overLimit = 0
        for (index, id) in candidates.enumerated() {
            guard index < maximumBatch else { overLimit += 1; continue }
            guard !id.isEmpty, id.utf8.count <= 2_000, available.contains(id) else { unavailable += 1; continue }
            guard seen.insert(id).inserted else { unchanged += 1; continue }
            var value = result[id] ?? TrackOverride()
            let before = value
            switch field {
            case .artist: value.artist = newValue
            case .album: value.album = newValue
            case .genre: value.genre = newValue
            case .albumArtist: value.albumArtist = newValue
            case .discNumber: value.discNumber = newValue.flatMap(TrackOverride.number)
            case .trackGain, .trackPeak, .albumGain, .albumPeak:
                var gain = value.replayGain ?? ReplayGainOverride()
                switch field {
                case .trackGain: gain.trackGain = newValue.flatMap(ReplayGainTags.gain)
                case .trackPeak: gain.trackPeak = newValue.flatMap(ReplayGainTags.peak)
                case .albumGain: gain.albumGain = newValue.flatMap(ReplayGainTags.gain)
                case .albumPeak: gain.albumPeak = newValue.flatMap(ReplayGainTags.peak)
                default: break
                }
                value.replayGain = gain.hasValues ? gain : nil
            }
            guard value != before else { unchanged += 1; continue }
            if value.hasValues {
                guard result[id] != nil || result.count < max(0, limit) else { overLimit += 1; continue }
                result[id] = value
            } else { result.removeValue(forKey: id) }
            changed += 1
        }
        return BatchOverridePlan(values: result, changed: changed, unchanged: unchanged,
                                 unavailable: unavailable, overLimit: overLimit)
    }
}

/// Bản hoàn tác chỉ sống trong bộ nhớ. So sánh toàn bộ bản ghi trước khi khôi phục
/// để không ghi đè thay đổi mới hơn; không bao gồm dữ liệu hay URL máy chủ.
struct BatchOverrideUndoEntry {
    let id: String
    let before: TrackOverride?
    let expected: TrackOverride?
}

struct BatchOverrideUndo {
    let entries: [BatchOverrideUndoEntry]

    static func capture(ids: [String], before: [String: TrackOverride], after: [String: TrackOverride]) -> BatchOverrideUndo? {
        var seen = Set<String>()
        let entries = ids.prefix(BatchTrackOverrides.maximumBatch).compactMap { id -> BatchOverrideUndoEntry? in
            guard seen.insert(id).inserted, before[id] != after[id] else { return nil }
            return BatchOverrideUndoEntry(id: id, before: before[id], expected: after[id])
        }
        return entries.isEmpty ? nil : BatchOverrideUndo(entries: entries)
    }

    func plan(current: [String: TrackOverride], available: Set<String>, limit: Int = BatchTrackOverrides.maximumEntries) -> BatchOverrideUndoPlan {
        var result = current
        var restored = 0, conflict = 0, unavailable = 0, overLimit = 0
        for entry in entries {
            guard available.contains(entry.id) else { unavailable += 1; continue }
            guard result[entry.id] == entry.expected else { conflict += 1; continue }
            if let original = entry.before {
                guard result[entry.id] != nil || result.count < max(0, limit) else { overLimit += 1; continue }
                result[entry.id] = original
            } else { result.removeValue(forKey: entry.id) }
            restored += 1
        }
        return BatchOverrideUndoPlan(values: result, restored: restored, conflict: conflict,
                                     unavailable: unavailable, overLimit: overLimit)
    }
}

struct BatchOverrideUndoPlan {
    let values: [String: TrackOverride]
    let restored: Int
    let conflict: Int
    let unavailable: Int
    let overLimit: Int
}
