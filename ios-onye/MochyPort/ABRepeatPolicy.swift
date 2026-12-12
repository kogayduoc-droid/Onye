import Foundation

struct ABRepeatRange: Equatable {
    let start: Double
    let end: Double
    static let minimumLength: Double = 1

    static func make(start: Double, end: Double, duration: Double) -> ABRepeatRange? {
        guard start.isFinite, end.isFinite, duration.isFinite, duration > 0,
              start >= 0, end <= duration, end - start >= minimumLength else { return nil }
        return ABRepeatRange(start: start, end: end)
    }
    /// Không loại bỏ khi AVPlayer chưa biết thời lượng; chỉ đánh giá khi biết giá trị hữu hạn dương.
    func isCompatible(with duration: Double) -> Bool {
        guard duration.isFinite, duration > 0 else { return true }
        return Self.make(start: start, end: end, duration: duration) != nil
    }
    func shouldLoop(position: Double, playing: Bool) -> Bool {
        playing && position.isFinite && position >= end
    }
}
