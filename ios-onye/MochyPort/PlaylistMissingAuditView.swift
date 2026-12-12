import SwiftUI
import UniformTypeIdentifiers

struct PlaylistMissingAuditView: View {
    @EnvironmentObject private var library: LocalLibrary
    @State private var snapshot: PlaylistMissingAuditSnapshot?
    @State private var query = ""
    @State private var failed = false
    @State private var exportError = false
    @State private var exporting = false
    @State private var document = ListeningReportDocument(data: Data())

    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let groups = snapshot?.groups.filter { group in
            LibrarySearch.matches(needle: needle, fields: [group.name]) ||
            group.missing.contains { LibrarySearch.matches(needle: needle, fields: [$0]) }
        } ?? []
        List {
            Section("Rà soát playlist cục bộ") {
                Text("Đối chiếu tên tệp tham chiếu với thư viện đang tải, không kiểm tra lại từng tệp trên ổ đĩa. Hãy làm mới thư viện trước khi rà soát. Đây là bản chụp, không tự cập nhật khi dữ liệu đổi.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Rà soát lại") { scan() }
                if failed { Text("Không thể rà soát toàn bộ: giới hạn là 1.000 playlist, 200.000 tham chiếu và 20.000 mục thiếu. Không có báo cáo một phần.").foregroundStyle(.secondary) }
                if let audit = snapshot {
                    Text("\(audit.scannedPlaylists) playlist · \(audit.scannedReferences) tham chiếu")
                    Text("\(audit.missingReferences) tham chiếu thiếu · \(audit.uniqueMissing) tên tệp khác nhau · \(audit.groups.count) playlist bị ảnh hưởng")
                    Text("Chụp lúc \(audit.generatedAt.formatted(date: .abbreviated, time: .shortened)). Tìm kiếm chỉ lọc danh sách, không lọc CSV.").font(.caption).foregroundStyle(.secondary)
                    Button("Xuất toàn bộ CSV") {
                        guard let data = PlaylistMissingAudit.csv(audit) else { exportError = true; return }
                        document = ListeningReportDocument(data: data)
                        exporting = true
                    }
                    Text("CSV không mã hóa và chứa tên playlist, tên tệp, ID playlist; chỉ chia sẻ với người tin cậy.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let audit = snapshot {
                if groups.isEmpty {
                    Text(audit.groups.isEmpty ? "Không có mục thiếu trong bản chụp." : "Không có playlist phù hợp tìm kiếm.").foregroundStyle(.secondary)
                }
                ForEach(groups) { group in
                    NavigationLink {
                        PlaylistDetailView(playlistID: group.id)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(group.name)
                            Text("\(group.missing.count) tham chiếu thiếu khi chụp").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Playlist thiếu tệp")
        .searchable(text: $query, prompt: "Tìm playlist hoặc tên tệp thiếu")
        .onAppear { if snapshot == nil && !failed { scan() } }
        .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "onye-playlist-thieu-tep.csv") { result in
            if case .failure = result { exportError = true }
        }
        .alert("Không thể xuất CSV", isPresented: $exportError) { Button("Đóng", role: .cancel) { } } message: { Text("Không thể tạo hoặc ghi báo cáo trong giới hạn 10 MB.") }
    }

    private func scan() {
        snapshot = PlaylistMissingAudit.make(playlists: library.playlists, available: Set(library.tracks.map(\.id)))
        failed = snapshot == nil
    }
}
