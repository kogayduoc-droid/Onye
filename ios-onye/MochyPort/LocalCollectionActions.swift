import SwiftUI

/// Thao tác từng bài cục bộ; đối chiếu ID và URL trước khi thay yêu thích/hàng đợi.
struct LocalCollectionActions: ViewModifier {
    @EnvironmentObject private var library: LocalLibrary
    let track: Track
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { favorite() } label: {
                    Label(library.isFavorite(track) ? "Bỏ yêu thích" : "Yêu thích",
                          systemImage: library.isFavorite(track) ? "heart.slash" : "heart")
                }.tint(.pink)
            }
            .contextMenu {
                Button { favorite() } label: {
                    Label(library.isFavorite(track) ? "Bỏ yêu thích" : "Yêu thích",
                          systemImage: library.isFavorite(track) ? "heart.slash" : "heart")
                }
                Button { enqueue(next: true) } label: { Label("Phát tiếp theo", systemImage: "text.line.first.and.arrowtriangle.forward") }
                    .disabled(library.current == nil)
                Button { enqueue(next: false) } label: { Label("Thêm vào cuối hàng đợi", systemImage: "text.badge.plus") }
                    .disabled(library.current == nil)
            }
            .alert("Bài hát", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
    }

    private func favorite() {
        guard library.localIndex.matches(track) else {
            message = "Bài đã thay đổi hoặc có ID trùng. Hãy làm mới thư viện."; return
        }
        let result = library.setLocalFavorites([track.id], favorite: !library.isFavorite(track))
        if result.unavailable > 0 || result.overLimit > 0 {
            message = "Không thể cập nhật yêu thích: bài không khả dụng hoặc đã đạt giới hạn."
        }
    }

    private func enqueue(next: Bool) {
        guard library.localIndex.matches(track) else {
            message = "Bài đã thay đổi hoặc có ID trùng. Hãy làm mới thư viện."; return
        }
        guard let plan = library.enqueueCollection([track], playNext: next) else {
            message = "Không thể thay đổi hàng đợi. Hãy kiểm tra bài đang phát và hàng đợi."; return
        }
        if plan.accepted.isEmpty {
            message = "Không thêm bài: bài đang phát, không khả dụng hoặc hàng đợi đã đạt giới hạn."
        } else {
            message = next ? "Đã thêm hoặc chuyển bài để phát tiếp theo." : "Đã thêm hoặc chuyển bài xuống cuối hàng đợi."
        }
    }
}
