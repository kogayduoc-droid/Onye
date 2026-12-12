import SwiftUI

struct PlaylistMissingRemovalView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var selected = Set<String>()
    @State private var query = ""
    @State private var pending: Set<String>?
    @State private var message: String?

    var body: some View {
        let missing = library.missingPlaylistIDs(playlistID)
        let needle = LibrarySearch.normalized(query)
        let visible = missing.filter { LibrarySearch.matches(needle: needle, fields: [$0]) }
        NavigationStack {
            List {
                Section {
                    Text("Chọn tối đa 1.000 tham chiếu thiếu trong playlist này. Chọn được giữ khi tìm kiếm; kể cả mục đang ẩn cũng được tính. Chỉ gỡ tham chiếu, không xóa tệp hay dữ liệu khác.").font(.footnote).foregroundStyle(.secondary)
                    Button("Chọn mục thiếu đang hiện") {
                        var next = selected
                        for id in visible where next.count < PlaylistPolicy.maximumRemovalBatch { next.insert(id) }
                        selected = next
                        if visible.contains(where: { !next.contains($0) }) { message = "Chỉ chọn tối đa 1.000 mục." }
                    }.disabled(visible.isEmpty)
                    Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    if library.playlistRemovalUndo?.playlistID == playlistID {
                        Button("Hoàn tác lần gỡ gần nhất") {
                            switch library.undoPlaylistRemoval(playlistID) {
                            case .restored: message = "Đã khôi phục danh sách và thứ tự trước lần gỡ."
                            case .conflict: message = "Playlist đã thay đổi; không hoàn tác để tránh ghi đè."
                            case .unavailable: message = "Không còn lần gỡ có thể hoàn tác."
                            case .encodingFailed: message = "Không thể lưu playlist."
                            }
                        }
                    }
                }
                if visible.isEmpty { Text(missing.isEmpty ? "Không có mục thiếu theo thư viện hiện tại." : "Không có mục phù hợp.").foregroundStyle(.secondary) }
                ForEach(visible, id: \.self) { id in
                    Button {
                        if selected.contains(id) { selected.remove(id) }
                        else if selected.count < PlaylistPolicy.maximumRemovalBatch { selected.insert(id) }
                        else { message = "Chỉ chọn tối đa 1.000 mục." }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                            Text(id).foregroundStyle(.primary)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm tên tệp thiếu")
            .navigationTitle("Gỡ mục thiếu")
            .toolbar { Button("Đóng") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text("Đã chọn \(selected.count)")
                    Spacer()
                    Button("Gỡ đã chọn", role: .destructive) { pending = selected }.disabled(selected.isEmpty)
                }.padding().background(.ultraThinMaterial)
            }
            .confirmationDialog("Gỡ tham chiếu thiếu?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let frozen = pending {
                    Button("Gỡ \(frozen.count) mục đã chọn", role: .destructive) {
                        if let result = library.removeMissingFromPlaylist(playlistID, ids: frozen) {
                            selected.subtract(frozen)
                            message = "Đã gỡ \(result.removed); bỏ qua \(result.skipped) mục không còn thiếu hoặc không còn trong playlist."
                        } else { message = "Không thể gỡ: playlist không còn, thư mục không đọc được, dữ liệu không hợp lệ hoặc đang nhập/tải." }
                        pending = nil
                    }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: {
                Text("Kiểm tra thêm tên trong thư mục lúc xác nhận; nếu có mục cùng tên (kể cả thư mục hoặc liên kết) sẽ giữ lại. Đang nhập/tải hoặc không đọc được thư mục thì không gỡ. Tệp, lời, thống kê, playlist khác và hàng đợi không bị xóa. Hoàn tác tạm trong phiên nếu playlist chưa thay đổi.")
            }
            .alert("Playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
