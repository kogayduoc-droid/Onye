import Foundation

/// Tổng thời lượng chỉ từ các tệp đã đọc thành công, không suy đoán mục thiếu.
struct PlaylistDurationSummary: Equatable {
    static let maximumTracks = 1_000
    static let maximumTrackSeconds: Double = 7 * 24 * 60 * 60
    private(set) var known = 0
    private(set) var unknown = 0
    private(set) var seconds: Double = 0

    mutating func add(_ duration: Double?) {
        guard let value = duration, value.isFinite, value > 0, value <= Self.maximumTrackSeconds else {
            unknown += 1
            return
        }
        known += 1
        seconds += value
    }

    /// Số tệp đã thử đọc, gồm cả tệp không đọc được.
    var processed: Int { known + unknown }

    var label: String {
        guard known > 0 else { return "Không có dữ liệu" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
    }
}
