import Foundation

/// Dữ liệu máy chủ báo, chỉ áp dụng theo tùy chọn riêng; base/fallback chưa được áp dụng.
struct SubsonicReplayGain: Decodable {
    let trackGain: Double?
    let albumGain: Double?
    let trackPeak: Double?
    let albumPeak: Double?
    let baseGain: Double?
    let fallbackGain: Double?
    enum CodingKeys: String, CodingKey { case trackGain, albumGain, trackPeak, albumPeak, baseGain, fallbackGain }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys, peak: Bool = false) -> Double? {
            let value: Double?
            if let n = try? c.decode(Double.self, forKey: key) { value = n }
            else if let s = try? c.decode(String.self, forKey: key), s.utf8.count <= 32 { value = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
            else { value = nil }
            guard let n = value, n.isFinite else { return nil }
            return peak ? (n > 0 && n <= 100 ? n : nil) : ((-60...60).contains(n) ? n : nil)
        }
        trackGain = number(.trackGain)
        albumGain = number(.albumGain)
        trackPeak = number(.trackPeak, peak: true)
        albumPeak = number(.albumPeak, peak: true)
        baseGain = number(.baseGain)
        fallbackGain = number(.fallbackGain)
    }
    var tags: ReplayGainTags { ReplayGainTags(trackGain: trackGain, trackPeak: trackPeak, albumGain: albumGain, albumPeak: albumPeak) }
    var hasAny: Bool { trackGain != nil || albumGain != nil || trackPeak != nil || albumPeak != nil || baseGain != nil || fallbackGain != nil }
}
