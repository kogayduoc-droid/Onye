import SwiftUI

/// Danh sách động dùng lịch sử tùy chọn, không thay đổi dữ liệu đã lưu.
struct LocalTopListenEventsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var period: LocalTopListenPeriod = .week
    @State private var metric: LocalTopListenMetric = .plays
    @State private var query = ""

    var body: some View {
        let index = library.localIndex
        let events: [LocalListenEvent]? = {
            if case .enabled(let stored) = library.localListenEventsState { return stored }
            return nil
        }()
        let ranking = events.flatMap { LocalTopListenEvents.rank($0, period: period,
            now: Date().timeIntervalSince1970, available: index.available, metric: metric) }
        let needle = LibrarySearch.normalized(query)
        let rows = (ranking?.rows ?? []).filter { row in
            guard let track = index.unique[row.id] else { return false }
            return PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle(track),
                artist: library.displayArtist(track), album: library.displayAlbum(track), filename: row.id)
        }
        let tracks = rows.compactMap { index.unique[$0.id] }
        NavigationStack {
            List {
                Section {
                    Picker("Khoảng thời gian", selection: $period) {
                        ForEach(LocalTopListenPeriod.allCases) { option in Text(option.rawValue).tag(option) }
                    }
                    Picker("Xếp theo", selection: $metric) {
                        ForEach(LocalTopListenMetric.allCases) { option in Text(option.rawValue).tag(option) }
                    }
                    Text("Chỉ dùng tối đa 1.000 lượt cục bộ mới nhất sau khi bật lịch sử; xóa hoặc tắt lịch sử làm thay đổi kết quả. Không gồm máy chủ và không khôi phục lượt cũ.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Các khoảng tính trượt; tháng 30 ngày, năm 365 ngày. Thời gian nghe là ước tính từ lúc ứng dụng chạy, có thể thiếu khi ở nền hoặc đóng đột ngột; khác cách Android ghi. Lượt cũ có thể không có thời lượng.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let ranking = ranking {
                        Text("Bỏ qua \(ranking.skippedEvents) lượt của bài thiếu hoặc trùng ID, \(ranking.futureEvents) lượt tương lai; ẩn \(ranking.hiddenSongs) bài sau 100 bài đầu; \(ranking.unknownDurationEvents) lượt không có thời lượng. Khi xếp theo thời gian, bài không có lượt biết thời lượng bị bỏ qua. Phát và thêm hàng đợi dùng kết quả đang hiện.")
                            .font(.caption).foregroundStyle(.secondary)
                        if !tracks.isEmpty { CollectionPlaybackControls(tracks: tracks) }
                    }
                }
                if events == nil { Text("Lịch sử đang tắt hoặc không hợp lệ.").foregroundStyle(.secondary) }
                else if ranking == nil { Text("Không thể tính bảng xếp hạng.").foregroundStyle(.secondary) }
                else if rows.isEmpty { Text("Không có bài phù hợp trong các lượt đang lưu.").foregroundStyle(.secondary) }
                ForEach(rows) { row in
                    if let track = index.unique[row.id] {
                        Button { library.play(track, in: tracks); dismiss() } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary)
                                    Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text("\(row.count) lượt")
                                    if row.measuredEvents > 0 { Text("~\(Int(row.measuredSeconds / 60)) phút") }
                                }.font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm trong bảng xếp hạng")
            .navigationTitle("Nghe nhiều theo thời gian")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
