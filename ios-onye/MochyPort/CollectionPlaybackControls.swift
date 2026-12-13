import SwiftUI

/// Điều khiển chung cho các danh sách cục bộ; không thay đổi playlist gốc.
struct CollectionPlaybackControls: View {
    @EnvironmentObject private var library: LocalLibrary
    let tracks: [Track]
    @State private var message: String?
    @State private var snapshotItems: [QueuePlaylistItem] = []
    @State private var showSnapshot = false

    var body: some View {
        HStack {
            Button { library.playCollection(tracks, shuffled: false) } label: {
                Label("Phát tất cả", systemImage: "play.fill")
            }
            .disabled(tracks.isEmpty)
            Spacer()
            Button { library.playCollection(tracks, shuffled: true) } label: {
                Label("Phát ngẫu nhiên", systemImage: "shuffle")
            }
            .disabled(tracks.isEmpty)
            Menu {
                Button("Thêm để phát tiếp theo") { add(playNext: true) }.disabled(library.current == nil)
                Button("Thêm vào cuối hàng đợi") { add(playNext: false) }.disabled(library.current == nil)
                Divider()
                Button("Tạo playlist cố định từ nhóm này") {
                    snapshotItems = tracks.map { QueuePlaylistItem(id: $0.id, isLocal: $0.stableID == nil, snapshotURL: $0.url) }
                    showSnapshot = true
                }
            } label: { Image(systemName: "text.badge.plus") }
                .accessibilityLabel("Tùy chọn nhóm bài")
                .disabled(tracks.isEmpty)
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $showSnapshot) { CollectionSnapshotView(items: snapshotItems).environmentObject(library) }
        .alert("Hàng đợi", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Đóng", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private func add(playNext: Bool) {
        guard let plan = library.enqueueCollection(tracks, playNext: playNext) else {
            message = "Không có bài đang phát hoặc hàng đợi không hợp lệ."; return
        }
        message = "Đã thêm hoặc chuyển \(plan.accepted.count) bài; bỏ qua \(plan.skipped), vượt giới hạn \(plan.overLimit). Mỗi lần xử lý tối đa 1.000 bài; bài không còn trên máy hoặc xung đột định danh được bỏ qua."
    }
}
