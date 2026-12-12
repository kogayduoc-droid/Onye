import SwiftUI

struct LibraryBatchView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: Set<String> = []
    @State private var showPlaylistPicker = false
    @State private var showMetadataEditor = false
    @State private var confirmUndoMetadata = false
    @State private var confirmRefreshMetadata = false
    @State private var message: String?
    @State private var playlistResult: String?

    private var filtered: [Track] {
        library.filteredTracks(query: query, favoritesOnly: false, downloadedOnly: false, sort: .title).filter { library.localIndex.matches($0) }
    }
    private var selectedTracks: [Track] { library.tracks.filter { selected.contains($0.id) && library.localIndex.matches($0) } }

    var body: some View {
        let results = filtered
        let chosen = selectedTracks
        NavigationStack {
            List {
                Section {
                    Text("Chọn tối đa 1.000 bài. Bài đã chọn vẫn được giữ khi thay đổi tìm kiếm; thứ tự xử lý theo thư viện, không theo thứ tự chạm.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Chọn kết quả đang hiện") {
                        var updated = selected
                        for track in results where updated.count < FavoriteBatchPolicy.maximumBatch { updated.insert(track.id) }
                        selected = updated
                        if results.contains(where: { !updated.contains($0.id) }) { message = "Đã chọn tối đa 1.000 bài; các bài còn lại chưa được chọn." }
                    }
                    Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    if library.batchOverrideUndo != nil {
                        Button("Hoàn tác sửa thông tin hàng loạt gần nhất") { confirmUndoMetadata = true }
                        Text("Chỉ giữ bản hoàn tác trong bộ nhớ đến khi app kết thúc; không ghi đè bài đã sửa lại sau đó.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if chosen.count != selected.count {
                        Text("Một số bài đã chọn không còn trên máy hoặc bị trùng tên và sẽ được bỏ qua.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Bài hát") {
                    if results.isEmpty { Text("Không tìm thấy bài hát.").foregroundStyle(.secondary) }
                    ForEach(results) { track in
                        Button {
                            if selected.contains(track.id) { selected.remove(track.id) }
                            else if selected.count < FavoriteBatchPolicy.maximumBatch { selected.insert(track.id) }
                            else { message = "Chỉ chọn tối đa 1.000 bài mỗi lần." }
                        } label: {
                            HStack {
                                Image(systemName: selected.contains(track.id) ? "checkmark.circle.fill" : "circle")
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary)
                                    Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if library.favorites.contains(track.id) { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                            }
                        }.accessibilityLabel("\(selected.contains(track.id) ? "Đã chọn" : "Chưa chọn") \(library.displayTitle(track))")
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ, album hoặc thể loại")
            .navigationTitle("Chọn nhiều bài")
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text("Đã chọn \(selected.count)").font(.caption)
                    Spacer()
                    Menu("Thao tác") {
                        Button("Yêu thích") { updateFavorites(true) }
                        Button("Bỏ yêu thích") { updateFavorites(false) }
                        Button("Thêm vào playlist") { showPlaylistPicker = true }
                        Button("Sửa thông tin tùy chỉnh") { showMetadataEditor = true }
                        Button("Đọc lại thông tin từ tệp") { confirmRefreshMetadata = true }
                        Button("Thêm để phát tiếp") { enqueue(chosen, next: true) }.disabled(library.current == nil)
                        Button("Thêm vào cuối hàng đợi") { enqueue(chosen, next: false) }.disabled(library.current == nil)
                    }.disabled(chosen.isEmpty)
                }.padding().background(.ultraThinMaterial)
            }
            .toolbar { Button("Đóng") { dismiss() } }
            .sheet(isPresented: $showPlaylistPicker, onDismiss: {
                if let result = playlistResult { playlistResult = nil; message = result }
            }) {
                BatchPlaylistPicker(ids: chosen.map(\.id), missingCount: selected.count - chosen.count) { result in playlistResult = result }
                    .environmentObject(library)
            }
            .sheet(isPresented: $showMetadataEditor, onDismiss: {
                if let result = playlistResult { playlistResult = nil; message = result }
            }) {
                BatchOverrideEditor(ids: library.tracks.map(\.id).filter { selected.contains($0) } + selected.subtracting(library.tracks.map(\.id)).sorted()) { result in playlistResult = result }
                    .environmentObject(library)
            }
            .confirmationDialog("Đọc lại thông tin từ tệp?", isPresented: $confirmRefreshMetadata, titleVisibility: .visible) {
                Button("Đọc lại \(selected.count) bài") {
                    let ordered = library.tracks.map(\.id).filter { selected.contains($0) } + selected.subtracting(library.tracks.map(\.id)).sorted()
                    let result = library.refreshLocalMetadata(ids: ordered)
                    message = "Đã yêu cầu đọc lại \(result.ids.count) bài; bỏ qua \(result.skipped), vượt giới hạn \(result.overLimit). Kết quả xuất hiện dần; không bảo đảm tệp có tag đọc được."
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Xóa cache thông tin và ảnh nhúng của bài đã chọn, sau đó đọc lại nền. Không sửa tệp, ảnh bìa tùy chọn hay thông tin đã chỉnh trong Onye; ReplayGain theo tag có thể tạm ngưng khi đang đọc.") }
            .confirmationDialog("Hoàn tác sửa thông tin?", isPresented: $confirmUndoMetadata, titleVisibility: .visible) {
                Button("Hoàn tác") {
                    guard let result = library.undoBatchOverrides() else { message = "Không thể hoàn tác; dữ liệu chưa thay đổi."; return }
                    message = "Đã khôi phục \(result.restored), bỏ qua do sửa sau đó \(result.conflict), không còn hoặc trùng tên \(result.unavailable), vượt giới hạn \(result.overLimit). Bản hoàn tác đã được xóa."
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Chỉ hoàn tác lần sửa thông tin hàng loạt gần nhất. Các bài đã thay đổi sau đó sẽ bị bỏ qua; không thay đổi tệp nhạc.") }
            .alert("Thao tác nhiều bài", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func updateFavorites(_ favorite: Bool) {
        let ordered = library.tracks.map(\.id).filter { selected.contains($0) }
        let missing = selected.subtracting(ordered).sorted()
        let plan = library.setLocalFavorites(ordered + missing, favorite: favorite)
        message = "Đã đổi \(plan.changed), không đổi \(plan.unchanged), không còn hoặc trùng tên \(plan.unavailable), vượt giới hạn \(plan.overLimit)."
    }

    private func enqueue(_ tracks: [Track], next: Bool) {
        guard let plan = library.enqueueCollection(tracks, playNext: next) else { message = "Không có hàng đợi hợp lệ."; return }
        message = "Đã thêm hoặc chuyển \(plan.accepted.count), bỏ qua \(plan.skipped), không còn hoặc trùng tên \(selected.count - tracks.count), vượt giới hạn \(plan.overLimit)."
    }
}

private struct BatchPlaylistPicker: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let ids: [String]
    let missingCount: Int
    let onResult: (String) -> Void
    var body: some View {
        NavigationStack {
            List {
                if library.playlists.isEmpty { Text("Chưa có playlist cục bộ.").foregroundStyle(.secondary) }
                ForEach(library.playlists) { playlist in
                    Button(playlist.name) {
                        guard let plan = library.addMany(ids, to: playlist.id) else {
                            onResult("Không thể thêm: playlist không còn hoặc không thể mã hóa dữ liệu."); dismiss(); return
                        }
                        onResult("Đã thêm \(plan.appended.count), trùng \(plan.duplicateCount), không còn trên máy \(plan.unavailableCount + missingCount), vượt giới hạn \(plan.overLimitCount).")
                        dismiss()
                    }
                }
            }
            .navigationTitle("Chọn playlist")
            .toolbar { Button("Hủy") { dismiss() } }
        }
    }
}
