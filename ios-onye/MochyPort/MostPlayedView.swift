import SwiftUI

struct MostPlayedView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false
    @State private var confirmSelected = false
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var message: String?
    @State private var showMissing = false
    @State private var showRecap = false
    @State private var preparingReport = false
    @State private var exportingReport = false
    @State private var report = ListeningReportDocument(data: Data())
    var body: some View {
        let allSongs = library.mostPlayedTracks
        let needle = LibrarySearch.normalized(query)
        let songs = allSongs.filter {
            PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                                         album: library.displayAlbum($0), filename: $0.id)
        }
        NavigationStack {
            List {
                Section {
                    Text("Tính lượt nghe trên máy khi bài dài ít nhất 30 giây và nghe thực tế khoảng nửa bài hoặc 4 phút. Không tính tua hay bài máy chủ; số liệu có thể thiếu khi iOS ngừng cập nhật nền.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if library.ambiguousLibraryIDCount > 0 {
                        Text("Có \(library.ambiguousLibraryIDCount) ID bị trùng; bỏ các bài này khỏi danh sách để tránh chọn nhầm. Trong CSV chúng được báo không khả dụng, không khẳng định tệp đã mất.")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    Button("Tổng kết theo nghệ sĩ và album") { showRecap = true }
                    Button("Số liệu của tệp còn thiếu (\(library.missingStatisticsIDs.count))") { showMissing = true }
                    Button(preparingReport ? "Đang tạo báo cáo…" : "Xuất báo cáo CSV") {
                        let rows = library.listeningReportRows()
                        preparingReport = true
                        Task {
                            defer { preparingReport = false }
                            guard let data = await Task.detached(priority: .userInitiated, operation: { ListeningReport.encode(rows) }).value else {
                                message = "Không thể tạo báo cáo: dữ liệu không hợp lệ hoặc tệp vượt 10 MB."; return
                            }
                            report = ListeningReportDocument(data: data)
                            exportingReport = true
                        }
                    }.disabled(preparingReport || (library.localPlayCounts.isEmpty && library.localLastListens.isEmpty))
                    Text("CSV gồm tên tệp, thông tin bài và thống kê, kể cả mục thiếu tệp; không mã hóa. Chỉ chia sẻ với người tin cậy.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !needle.isEmpty { Text("Phát và thêm hàng đợi chỉ dùng kết quả đang hiện.").font(.footnote).foregroundStyle(.secondary) }
                    if !songs.isEmpty && !selecting { CollectionPlaybackControls(tracks: songs) }
                    if selecting {
                        Text("Chọn tối đa 1.000 bài để xóa số lượt và thời điểm ghi lượt nghe. Lựa chọn được giữ khi tìm kiếm.").font(.footnote).foregroundStyle(.secondary)
                        Button("Chọn kết quả đang hiện") {
                            var result = selected
                            for track in songs where result.count < LocalStatisticsPolicy.maximumBatch { result.insert(track.id) }
                            selected = result
                            if songs.contains(where: { !result.contains($0.id) }) { message = "Chỉ chọn tối đa 1.000 bài mỗi lần." }
                        }.disabled(songs.isEmpty)
                        Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    }
                }
                if allSongs.isEmpty { Text("Chưa có lượt nghe đủ điều kiện trên máy.").foregroundStyle(.secondary) }
                else if songs.isEmpty { Text("Không tìm thấy bài phù hợp.").foregroundStyle(.secondary) }
                ForEach(songs) { track in
                    Button {
                        if selecting {
                            if selected.contains(track.id) { selected.remove(track.id) }
                            else if selected.count < LocalStatisticsPolicy.maximumBatch { selected.insert(track.id) }
                            else { message = "Chỉ chọn tối đa 1.000 bài mỗi lần." }
                        } else { library.play(track, in: songs); dismiss() }
                    } label: {
                        HStack {
                            if selecting { Image(systemName: selected.contains(track.id) ? "checkmark.circle.fill" : "circle") }
                            VStack(alignment: .leading) {
                                Text(library.displayTitle(track)).foregroundStyle(.primary)
                                Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(library.localPlayCounts[track.id] ?? 0) lượt").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .interactiveDismissDisabled(preparingReport)
            .searchable(text: $query, prompt: "Tìm trong thống kê")
            .navigationTitle("Nghe nhiều trên máy")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() }.disabled(preparingReport) }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button(selecting ? "Xong" : "Chọn") { selecting.toggle(); selected.removeAll() }.disabled(allSongs.isEmpty && !selecting)
                    Button("Xóa tất cả", role: .destructive) { confirmClear = true }.disabled(library.localPlayCounts.isEmpty && library.localLastListens.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    HStack {
                        Text("Đã chọn \(selected.count)")
                        Spacer()
                        Button("Xóa thống kê đã chọn", role: .destructive) { confirmSelected = true }.disabled(selected.isEmpty)
                    }.padding().background(.ultraThinMaterial)
                }
            }
            .sheet(isPresented: $showRecap) { ListeningRecapView().environmentObject(library) }
            .sheet(isPresented: $showMissing) { MissingStatisticsView().environmentObject(library) }
            .fileExporter(isPresented: $exportingReport, document: report, contentType: .commaSeparatedText, defaultFilename: "onye-listening-report.csv") { result in
                if case .failure = result { message = "Không thể xuất báo cáo." }
                report = ListeningReportDocument(data: Data())
            }
            .confirmationDialog("Xóa thống kê lượt nghe?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Xóa tất cả", role: .destructive) { library.clearLocalPlayCounts(); selected.removeAll(); selecting = false }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Xóa toàn bộ lượt nghe và thời điểm ghi lượt nghe cục bộ, kể cả bài hiện chưa có trên máy. Không xóa tệp nhạc, playlist hoặc lịch sử gần đây; không thể hoàn tác.") }
            .confirmationDialog("Xóa thống kê các bài đã chọn?", isPresented: $confirmSelected, titleVisibility: .visible) {
                Button("Xóa \(selected.count) bài", role: .destructive) {
                    guard let result = library.clearLocalStatistics(ids: selected.sorted()) else { message = "Không thể lưu thống kê; chưa thay đổi dữ liệu."; return }
                    selected.removeAll()
                    message = "Đã xóa thống kê của \(result.removed) bài; không còn thống kê \(result.skipped), vượt giới hạn \(result.overLimit)."
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Xóa số lượt và thời điểm ghi gần nhất; không xóa nhạc, playlist hoặc lịch sử phát gần đây. Không có hoàn tác. Một lượt đang phát vẫn có thể được ghi sau đó nếu đạt điều kiện.") }
            .alert("Thống kê", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
