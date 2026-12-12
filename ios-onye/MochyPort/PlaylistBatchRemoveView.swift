import SwiftUI

struct PlaylistBatchRemoveView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var query = ""
    @State private var selected: Set<String> = []
    @State private var review: PlaylistReviewedRemoval?
    @State private var confirm = false
    @State private var message: String?

    var body: some View {
        let ids = library.playlists.first(where: { $0.id == playlistID })?.trackIDs ?? []
        let songs = library.localIndex.unique
        let needle = LibrarySearch.normalized(query)
        let visible = ids.filter { id in
            if let track = songs[id] {
                return LibrarySearch.matches(needle: needle, fields: [library.displayTitle(track), library.displayArtist(track), id])
            }
            return LibrarySearch.matches(needle: needle, fields: [id])
        }
        NavigationStack {
            List {
                Section {
                    Text("Chọn tối đa 1.000 mục. Có thể chọn cả mục thiếu tệp; lựa chọn được giữ khi tìm kiếm. Chỉ gỡ khỏi playlist, không xóa tệp nhạc.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Chọn kết quả đang hiện") {
                        var updated = selected
                        for id in visible where updated.count < PlaylistPolicy.maximumRemovalBatch { updated.insert(id) }
                        selected = updated
                        if visible.contains(where: { !updated.contains($0) }) { message = "Chỉ chọn tối đa 1.000 mục; một số mục chưa được chọn." }
                    }
                    Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    if library.playlistRemovalUndo?.playlistID == playlistID {
                        Button("Hoàn tác lần gỡ nhiều bài gần nhất") {
                            switch library.undoPlaylistRemoval(playlistID) {
                            case .restored: message = "Đã khôi phục danh sách và thứ tự trước lần gỡ."
                            case .conflict: message = "Playlist đã thay đổi sau lần gỡ; không hoàn tác để tránh ghi đè."
                            case .unavailable: message = "Không còn lần gỡ có thể hoàn tác."
                            case .encodingFailed: message = "Không thể lưu playlist; dữ liệu chưa thay đổi."
                            }
                        }
                    }
                }
                if let review = review {
                    Section("Xem trước gỡ \(review.selected.count) mục") {
                        Text("Thứ tự và nội dung playlist sẽ được đối chiếu lại trước khi gỡ. Mục đã chọn nhưng bị ẩn bởi tìm kiếm cũng có trong danh sách này.")
                            .font(.footnote).foregroundStyle(.secondary)
                        DisclosureGroup("Tên các mục sẽ gỡ") {
                            ForEach(review.before.filter { review.selected.contains($0) }, id: \.self) { id in
                                Text(id).font(.caption).textSelection(.enabled)
                            }
                        }
                        Button("Xác nhận gỡ", role: .destructive) { confirm = true }
                    }
                }
                ForEach(Array(visible.enumerated()), id: \.offset) { entry in
                            let id = entry.element
                    Button {
                        if selected.contains(id) { selected.remove(id) }
                        else if selected.count < PlaylistPolicy.maximumRemovalBatch { selected.insert(id) }
                        else { message = "Chỉ chọn tối đa 1.000 mục mỗi lần." }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                            VStack(alignment: .leading) {
                                Text(songs[id].map { library.displayTitle($0) } ?? id).foregroundStyle(.primary)
                                Text(songs[id].map { library.displayArtist($0) } ?? "Tệp thiếu hoặc trùng định danh")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm trong playlist")
            .navigationTitle("Gỡ nhiều bài")
            .toolbar { Button("Đóng") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text("Đã chọn \(selected.count)")
                    Spacer()
                    Button("Xem trước gỡ") {
                        guard let preview = PlaylistReviewedRemoval.make(playlistID: playlistID, before: ids, selected: selected) else {
                            review = nil; message = "Không thể xem trước: playlist hoặc lựa chọn không hợp lệ, có thể đã thay đổi."; return
                        }
                        review = preview
                    }.disabled(selected.isEmpty)
                }.padding().background(.ultraThinMaterial)
            }
            .onChange(of: selected) { _ in review = nil }
            .onChange(of: ids) { _ in review = nil }
            .confirmationDialog("Gỡ mục đã chọn?", isPresented: $confirm, titleVisibility: .visible) {
                if let review = review {
                    Button("Gỡ \(review.selected.count) mục", role: .destructive) {
                        if library.applyReviewedPlaylistRemoval(review) {
                            selected.removeAll(); message = "Đã gỡ \(review.selected.count) mục khỏi playlist."
                        } else {
                            message = "Playlist đã thay đổi, không còn tồn tại hoặc không lưu được; chưa gỡ. Hãy xem trước lại."
                        }
                        self.review = nil
                    }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Không xóa tệp nhạc, lời hoặc hàng đợi. Có thể hoàn tác lần gỡ gần nhất trong phiên nếu playlist chưa thay đổi.") }
            .alert("Playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
