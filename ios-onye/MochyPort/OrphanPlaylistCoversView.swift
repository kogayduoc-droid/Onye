import SwiftUI
import UniformTypeIdentifiers

struct OrphanPlaylistCoversView: View {
    @EnvironmentObject private var library: LocalLibrary
    @State private var files: [OrphanPlaylistCover] = []
    @State private var truncated = false
    @State private var loading = false
    @State private var pending: OrphanPlaylistCover?
    @State private var message: String?
    @State private var exporting = false
    @State private var preparingExport = false
    @State private var document = CoverExportDocument(data: Data())

    var body: some View {
        List {
            Section("Ảnh bìa không còn playlist") {
                Text("Chỉ liệt kê ảnh do Onye nhận diện, không có playlist tương ứng hiện tại và sửa lần cuối ít nhất 7 ngày trước; tối đa 100 ảnh mỗi lần. Không tự xóa.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Nếu sau này khôi phục backup có playlist đó, ảnh đã xóa sẽ không tự trở lại. Hãy sao chép ảnh quan trọng trước; xóa không hoàn tác.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button(loading ? "Đang rà soát…" : "Rà soát lại") { Task { await scan() } }.disabled(loading)
                if truncated { Text("Còn ảnh khác chưa hiển thị. Rà soát lại sau khi xử lý.").font(.caption).foregroundStyle(.secondary) }
            }
            if files.isEmpty && !loading { Text("Không thấy ảnh đủ điều kiện trong bản rà soát.").foregroundStyle(.secondary) }
            ForEach(files) { file in
                HStack {
                    VStack(alignment: .leading) {
                        Text(file.playlistID.uuidString).font(.caption).textSelection(.enabled)
                        Text("\(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file)) · \(file.modified.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Xuất") {
                        preparingExport = true
                        Task {
                            defer { preparingExport = false }
                            guard let data = await library.orphanPlaylistCoverForExport(file) else {
                                message = "Ảnh đã đổi, có playlist mới, bị hỏng hoặc vượt 2 MB."; return
                            }
                            document = CoverExportDocument(data: data)
                            exporting = true
                        }
                    }.buttonStyle(.borderless).disabled(preparingExport)
                    Button("Xóa", role: .destructive) { pending = file }.buttonStyle(.borderless).disabled(preparingExport)
                }
            }
        }
        .navigationTitle("Ảnh bìa cũ")
        .fileExporter(isPresented: $exporting, document: document, contentType: .jpeg, defaultFilename: "onye-anh-playlist-cu.jpg") { result in
            if case .failure = result { message = "Không thể xuất ảnh." }
        }
        .task { await scan() }
        .confirmationDialog("Xóa ảnh bìa cũ?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            if let file = pending {
                Button("Xóa ảnh này", role: .destructive) {
                    if library.removeOrphanPlaylistCover(file) { message = "Đã xóa ảnh. Không thể hoàn tác." }
                    else { message = "Ảnh đã đổi, không còn đủ điều kiện, playlist đã xuất hiện hoặc không thể xóa." }
                    pending = nil
                    Task { await scan() }
                }
            }
            Button("Hủy", role: .cancel) { pending = nil }
        } message: { Text("Không thể hoàn tác. Ảnh này sẽ không có trong playlist được khôi phục từ backup trong tương lai.") }
        .alert("Ảnh bìa", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Đóng", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    @MainActor private func scan() async {
        guard !loading else { return }
        loading = true
        let folder = library.playlistCoverDirectory
        let ids = Set(library.playlists.map(\.id))
        let result = await Task.detached(priority: .utility) { try? OrphanPlaylistCovers.scan(directory: folder, referenced: ids) }.value
        loading = false
        guard let result = result else { files = []; truncated = false; message = "Không thể rà soát thư mục ảnh."; return }
        // Có thể lỗi thời sau scan; khi xóa sẽ kiểm tra playlist và file lại.
        files = result.files
        truncated = result.truncated
    }
}
