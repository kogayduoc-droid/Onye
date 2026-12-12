import SwiftUI
import UniformTypeIdentifiers

private struct BookmarkOpenDraft {
    let id: String
    let position: Double
    let file: AudioDeletionSnapshot
}

struct LocalBookmarksView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var confirmClear = false
    @State private var pendingOpen: BookmarkOpenDraft?
    @State private var expectedClear: [String: Double]?
    @State private var editDraft: LocalBookmarkEditDraft?
    @State private var exporting = false
    @State private var document = ListeningReportDocument(data: Data())
    @State private var message: String?
    private func time(_ value: Double) -> String {
        let seconds = Int(value)
        return seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
    var body: some View {
        let songs = library.localIndex.unique
        let needle = LibrarySearch.normalized(query)
        let ids = library.bookmarks.keys.sorted().filter { id in
            guard let track = songs[id] else { return LibrarySearch.matches(needle: needle, fields: [id]) }
            return PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle(track), artist: library.displayArtist(track), album: library.displayAlbum(track), filename: id)
        }
        NavigationStack {
            List {
                Section {
                    Text("Mỗi bài cục bộ có một dấu vị trí. Chọn bài để mở ở trạng thái tạm dừng; thao tác thay thế hàng đợi hiện tại. Nhấn giữ để sửa, kể cả dấu của tệp thiếu.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if library.bookmarkEditUndo != nil {
                        Button("Hoàn tác lần sửa dấu gần nhất") {
                            switch library.undoLocalBookmarkEdit() {
                            case .saved: message = "Đã khôi phục vị trí trước lần sửa."
                            case .stale: message = "Dấu đã đổi hoặc không còn; không hoàn tác để tránh ghi đè."
                            case .encodingFailed: message = "Không thể lưu dữ liệu."
                            case .unchanged, .invalid: message = "Không thể hoàn tác dấu."
                            }
                        }
                    }
                    Button("Xuất tất cả dấu CSV") {
                        guard let data = LocalBookmarkReport.csv(bookmarks: library.bookmarks, available: Set(library.tracks.filter { $0.stableID == nil }.map(\.id))) else {
                            message = "Không thể tạo CSV trong giới hạn 10 MB."; return
                        }
                        document = ListeningReportDocument(data: data)
                        exporting = true
                    }.disabled(library.bookmarks.isEmpty)
                    Text("CSV chứa toàn bộ dấu, kể cả mục thiếu và mục bị ẩn bởi tìm kiếm; không mã hóa, chỉ chia sẻ với người tin cậy.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if ids.isEmpty { Text(library.bookmarks.isEmpty ? "Chưa có dấu vị trí." : "Không tìm thấy dấu vị trí.").foregroundStyle(.secondary) }
                ForEach(ids, id: \.self) { id in
                    let track = songs[id]
                    HStack {
                        if let track = track {
                            Button {
                                if let position = library.bookmarks[id], let file = library.localFileSnapshot(id: id) {
                                    pendingOpen = BookmarkOpenDraft(id: id, position: position, file: file)
                                } else { message = "Không thể kiểm tra tệp hoặc đang nhập/tải; chưa mở dấu." }
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary)
                                    Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } else {
                            VStack(alignment: .leading) {
                                Text(id)
                                Text("Tệp thiếu hoặc trùng định danh").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if let position = library.bookmarks[id] { Text(time(position)).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                    }
                    .contextMenu {
                        if let position = library.bookmarks[id] {
                            Button("Sửa vị trí") { editDraft = LocalBookmarkEditDraft(id: id, original: position) }
                        }
                    }
                }
                .onDelete { offsets in library.removeBookmarks(Set(offsets.map { ids[$0] })) }
            }
            .sheet(item: $editDraft) { draft in LocalBookmarkEditView(draft: draft).environmentObject(library) }
            .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "onye-dau-vi-tri.csv") { result in
                if case .failure = result { message = "Không thể ghi CSV." }
            }
            .searchable(text: $query, prompt: "Tìm dấu vị trí")
            .navigationTitle("Dấu vị trí")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xóa tất cả", role: .destructive) { expectedClear = library.bookmarks; confirmClear = true }.disabled(library.bookmarks.isEmpty)
                }
            }
            .confirmationDialog("Mở dấu vị trí?", isPresented: Binding(get: { pendingOpen != nil }, set: { if !$0 { pendingOpen = nil } }), titleVisibility: .visible) {
                if let draft = pendingOpen {
                    Button("Mở bài ở trạng thái tạm dừng") {
                        pendingOpen = nil
                        if library.openBookmark(draft.id, expectedPosition: draft.position, expectedFile: draft.file) { message = "Đang mở vị trí đã lưu ở trạng thái tạm dừng. Nhấn phát trong player để tiếp tục." }
                        else { message = "Không thể mở dấu vị trí; tệp hoặc dấu đã đổi, hoặc đang nhập/tải." }
                    }
                }
                Button("Hủy", role: .cancel) { pendingOpen = nil }
            } message: { Text("Thao tác sẽ thay hàng đợi hiện tại bằng bài đã chọn và dừng bài đang phát. Kiểm tra tệp và vị trí đã chọn khi xác nhận, nhưng không chứng minh đây là cùng bản thu lúc tạo dấu. Không sửa playlist hoặc tệp nhạc.") }
            .confirmationDialog("Xóa tất cả dấu vị trí?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Xóa tất cả", role: .destructive) {
                    if let expected = expectedClear, library.removeAllBookmarks(expected: expected) { message = "Đã xóa các dấu đã xác nhận." }
                    else { message = "Danh sách dấu đã thay đổi; chưa xóa. Hãy kiểm tra lại." }
                    expectedClear = nil
                }
                Button("Hủy", role: .cancel) { expectedClear = nil }
            } message: { Text("Xóa cả dấu của tệp đang thiếu. Không xóa nhạc, playlist hay thống kê; không thể hoàn tác.") }
            .alert("Dấu vị trí", isPresented: Binding(get: { message != nil || library.errorMessage != nil }, set: { if !$0 { message = nil; library.errorMessage = nil } })) {
                Button("Đóng", role: .cancel) { message = nil; library.errorMessage = nil }
            } message: { Text(library.errorMessage ?? message ?? "") }
        }
    }
}
