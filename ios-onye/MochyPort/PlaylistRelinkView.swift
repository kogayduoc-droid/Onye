import SwiftUI

struct PlaylistMissingSelection: Identifiable { let id: String }

struct PlaylistRelinkView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    let missingID: String
    @State private var query = ""
    @State private var pending: PlaylistRelinkPlan?
    @State private var message: String?
    @State private var completed = false

    var body: some View {
        let current = library.playlists.first(where: { $0.id == playlistID })
        let existing = Set(current?.trackIDs ?? [])
        let needle = LibrarySearch.normalized(query)
        let songs = library.tracks.filter { track in
            library.localIndex.matches(track) && LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle(track),
                artist: library.displayArtist(track), album: library.displayAlbum(track), genre: library.effectiveGenre(track), filename: track.id)
        }
        NavigationStack {
            List {
                Section("Thay tham chiếu thiếu") {
                    Text(missingID).textSelection(.enabled)
                    Text("Chọn tệp có sẵn để thay đúng vị trí trong playlist này. Không tự xác nhận đó là cùng bản thu; hãy kiểm tra tên tệp. Không chuyển lời, yêu thích, thống kê, dấu, ảnh hoặc playlist khác; không sửa tệp hay hàng đợi.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if completed { Text("Đã thay. Có thể hoàn tác từ menu playlist nếu danh sách chưa đổi.").foregroundStyle(.secondary) }
                }
                if songs.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
                ForEach(songs) { track in
                    Button {
                        if let plan = library.playlistRelinkPlan(playlistID, missing: missingID, replacement: track.id) { pending = plan }
                        else { message = "Không thể chuẩn bị: mục có thể đã xuất hiện, tệp không kiểm tra được, playlist đã đổi hoặc đang nhập/tải. Hãy làm mới thư viện và thử lại." }
                    } label: {
                        VStack(alignment: .leading) {
                            HStack {
                                Text(library.displayTitle(track)).foregroundStyle(.primary)
                                Spacer()
                                if existing.contains(track.id) { Text("Đã có trong playlist").font(.caption).foregroundStyle(.secondary) }
                            }
                            Text("\(library.displayArtist(track)) · \(track.id)").font(.caption).foregroundStyle(.secondary)
                        }
                    }.disabled(completed || existing.contains(track.id))
                }
            }
            .searchable(text: $query, prompt: "Tìm bài thay thế")
            .navigationTitle("Thay mục thiếu")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Thay tham chiếu?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let plan = pending {
                    Button("Thay trong playlist") {
                        if library.applyPlaylistRelink(plan) { completed = true; message = "Đã thay đúng vị trí trong playlist." }
                        else { message = "Playlist hoặc tệp đã thay đổi, đang nhập/tải hoặc không đọc được thư mục; chưa thay. Hãy kiểm tra và thử lại." }
                        pending = nil
                    }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: {
                if let plan = pending { Text("Thay ‘\(plan.missingID)’ bằng ‘\(plan.replacementID)’ trong playlist này. Không chứng minh hai tệp là cùng bản thu, không di chuyển dữ liệu khác. Nếu tệp thay thế hoặc tên mục thiếu thay đổi trước khi xác nhận, thao tác sẽ bị từ chối khi phát hiện được.") }
            }
            .alert("Playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
