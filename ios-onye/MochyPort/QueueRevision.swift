import Foundation

/// Token chỉ sống trong tiến trình, thay mới mỗi lần hàng đợi, bài hiện tại hoặc shuffle đổi.
struct QueueRevision: Equatable {
    private let token: UUID
    init() { token = UUID() }
    func next() -> QueueRevision { QueueRevision() }
    func matches(_ captured: QueueRevision) -> Bool { self == captured }
}
