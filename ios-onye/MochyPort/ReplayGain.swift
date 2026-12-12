import Foundation

enum ReplayGainMode: String, CaseIterable, Identifiable {
    case off, track, album
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: return "Tắt"
        case .track: return "Theo bài"
        case .album: return "Theo album"
        }
    }
    static func stored(_ raw: String?) -> ReplayGainMode { raw.flatMap(Self.init(rawValue:)) ?? .off }
}

struct ReplayGainTags {
    var trackGain: Double?
    var trackPeak: Double?
    var albumGain: Double?
    var albumPeak: Double?

    static func gain(_ text: String) -> Double? {
        var input = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if input.hasSuffix("db") { input = String(input.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard input.utf8.count <= 32, let value = Double(input), value.isFinite, (-60...60).contains(value) else { return nil }
        return value
    }
    static func peak(_ text: String) -> Double? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard input.utf8.count <= 32, let value = Double(input), value.isFinite, value > 0, value <= 100 else { return nil }
        return value
    }
    mutating func accept(identifier: String, value: String) {
        let key = identifier.lowercased()
        if key.hasSuffix("/replaygain_track_gain") { trackGain = Self.gain(value) ?? trackGain }
        else if key.hasSuffix("/replaygain_track_peak") { trackPeak = Self.peak(value) ?? trackPeak }
        else if key.hasSuffix("/replaygain_album_gain") { albumGain = Self.gain(value) ?? albumGain }
        else if key.hasSuffix("/replaygain_album_peak") { albumPeak = Self.peak(value) ?? albumPeak }
    }
    func multiplier(mode: ReplayGainMode) -> Float {
        guard mode != .off else { return 1 }
        let selected: (Double?, Double?)
        if mode == .album {
            selected = albumGain != nil ? (albumGain, albumPeak) : (trackGain, trackPeak)
        } else {
            selected = trackGain != nil ? (trackGain, trackPeak) : (albumGain, albumPeak)
        }
        guard let gain = selected.0 else { return 1 }
        let base = min(1, pow(10, gain / 20))
        let limited = selected.1.map { min(base, 1 / $0) } ?? base
        return Float(max(0, min(1, limited)))
    }
}

struct ReplayGainOverride: Codable, Equatable {
    var trackGain: Double? = nil
    var trackPeak: Double? = nil
    var albumGain: Double? = nil
    var albumPeak: Double? = nil
    var hasValues: Bool { trackGain != nil || trackPeak != nil || albumGain != nil || albumPeak != nil }
    var isValid: Bool {
        [trackGain, albumGain].compactMap { $0 }.allSatisfy { $0.isFinite && (-60...60).contains($0) } &&
        [trackPeak, albumPeak].compactMap { $0 }.allSatisfy { $0.isFinite && $0 > 0 && $0 <= 100 }
    }
    func applied(to tags: ReplayGainTags) -> ReplayGainTags {
        ReplayGainTags(trackGain: trackGain ?? tags.trackGain, trackPeak: trackPeak ?? tags.trackPeak,
                       albumGain: albumGain ?? tags.albumGain, albumPeak: albumPeak ?? tags.albumPeak)
    }
}

/// Bản chụp gain cục bộ giữ ổn định trong lúc phát; chỉ thay khi mở bài hoặc tiếp tục sau tạm dừng.
struct PlaybackGainSnapshot {
    private(set) var tags = ReplayGainTags()
    mutating func capture(source: ReplayGainTags, custom: ReplayGainOverride?) {
        tags = custom?.applied(to: source) ?? source
    }
}
