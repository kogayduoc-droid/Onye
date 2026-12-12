import SwiftUI
import UniformTypeIdentifiers

struct ListeningRecapView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var recap: ListeningRecap?
    @State private var loading = false
    @State private var error = false
    @State private var exporting = false
    @State private var exportMessage: String?
    @State private var document = ListeningReportDocument(data: Data())

    var body: some View {
        NavigationStack {
            List {
                Section("Tổng quan trên máy") {
                    Text("Tổng hợp toàn bộ lượt đã ghi, không phải thống kê theo năm và không có thời gian nghe. Bài máy chủ và tệp hiện thiếu không được tính; lượt nghe là ước lượng của Onye.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if loading { ProgressView("Đang tổng hợp…") }
                    else if error { Text("Không thể tổng hợp dữ liệu hiện tại.").foregroundStyle(.secondary) }
                    else if let recap = recap {
                        LabeledContent("Bài có lượt ghi", value: "\(recap.countedSongs)")
                        LabeledContent("Tổng lượt ghi", value: "\(recap.plays)")
                        LabeledContent("Thống kê lượt của tệp thiếu", value: "\(recap.missingCountEntries)")
                        Text("Chụp lúc \(recap.generatedAt.formatted(date: .abbreviated, time: .shortened)); nhấn tính lại để cập nhật thay đổi.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Tính lại") { Task { await calculate() } }.disabled(loading)
                    if let snapshot = recap, !loading, !error {
                        Button("Xuất tổng kết CSV") {
                            guard let data = ListeningRecapExport.encode(snapshot) else { exportMessage = "Không thể tạo CSV."; return }
                            document = ListeningReportDocument(data: data)
                            exporting = true
                        }
                        Text("CSV chứa tối đa 20 nghệ sĩ và 20 album trong bản chụp, gồm tên và số lượt, không mã hóa. Chỉ chia sẻ với người tin cậy.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let recap = recap, !loading, !error {
                    Section("Nghệ sĩ nhiều lượt nhất · tối đa 20") {
                        if recap.artists.isEmpty { Text("Chưa có lượt nghe được ghi.").foregroundStyle(.secondary) }
                        ForEach(recap.artists) { item in
                            NavigationLink {
                                RecapGroupView(selection: .artist(item.id)).environmentObject(library)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.id.displayName)
                                    Text("\(item.plays) lượt · \(item.songs) bài có lượt ghi")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Section("Album nhiều lượt nhất · tối đa 20") {
                        if recap.albums.isEmpty { Text("Chưa có lượt nghe được ghi.").foregroundStyle(.secondary) }
                        ForEach(recap.albums) { item in
                            NavigationLink {
                                RecapGroupView(selection: .album(item.id)).environmentObject(library)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.id.displayName)
                                    Text("\(item.id.displayArtist) · \(item.plays) lượt · \(item.songs) bài có lượt ghi")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Section {
                        Text("Nhóm theo tag hiện tại hoặc thông tin tùy chỉnh; tên nghệ sĩ khác nhau không tự gộp hay tách. Album nhóm theo tên và nghệ sĩ album (hoặc nghệ sĩ bài); thông tin thiếu được gom vào nhóm không rõ. Sửa metadata có thể thay đổi kết quả tổng hợp cũ.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Tổng kết nghe nhạc")
            .toolbar { Button("Đóng") { dismiss() } }
            .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "onye-listening-recap") { result in
                if case .failure = result { exportMessage = "Không thể xuất CSV." }
                document = ListeningReportDocument(data: Data())
            }
            .alert("Tổng kết", isPresented: Binding(get: { exportMessage != nil }, set: { if !$0 { exportMessage = nil } })) {
                Button("Đóng", role: .cancel) { exportMessage = nil }
            } message: { Text(exportMessage ?? "") }
            .task { await calculate() }
        }
    }

    @MainActor private func calculate() async {
        guard !loading else { return }
        loading = true; error = false
        let counts = library.localPlayCounts
        let times = library.localLastListens
        let all = library.tracks
        let available = Set(all.map(\.id))
        let missing = counts.keys.filter { !available.contains($0) }.count
        let rows = all.compactMap { track -> RecapTrack? in
            guard let count = counts[track.id], count > 0 else { return nil }
            return RecapTrack(id: track.id, artist: library.effectiveArtist(track), album: library.effectiveAlbum(track),
                              albumArtist: library.effectiveAlbumArtist(track), count: count, lastListen: times[track.id])
        }
        let now = Date()
        let result = await Task.detached(priority: .utility) { ListeningRecapPolicy.make(rows: rows, missingCountEntries: missing, now: now) }.value
        guard !Task.isCancelled else { loading = false; return }
        recap = result; error = result == nil; loading = false
    }
}
