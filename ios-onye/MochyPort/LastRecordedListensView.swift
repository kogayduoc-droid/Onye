import SwiftUI

/// Giao diện kỹ thuật tạm, dữ liệu không phải lịch sử sự kiện Android đầy đủ.
struct LastRecordedListensView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let localTracks = library.tracks.filter { $0.stableID == nil }
        let byID = Dictionary(grouping: localTracks, by: \.id)
        let groups = LastRecordedListens.days(availableIDs: localTracks.map(\.id), timestamps: library.localLastListens, calendar: .current)
        let needle = LibrarySearch.normalized(query)
        let sections = (groups ?? []).map { day in
            LastRecordedDay(day: day.day, entries: day.entries.filter { entry in
                guard let track = byID[entry.id]?.first else { return false }
                return PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle(track), artist: library.displayArtist(track),
                                                    album: library.displayAlbum(track), filename: track.id)
            })
        }.filter { !$0.entries.isEmpty }
        let ordered = sections.flatMap(\.entries).compactMap { byID[$0.id]?.first }
        NavigationStack {
            List {
                Section {
                    Text("Mỗi bài trên máy chỉ hiển thị lần gần nhất đạt điều kiện ghi lượt nghe, không phải mọi lần phát hoặc lịch sử Android. Bài máy chủ, tệp thiếu và lượt chưa đạt ngưỡng không hiện; mốc thời gian có thể sai nếu đồng hồ thay đổi.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !ordered.isEmpty { CollectionPlaybackControls(tracks: ordered) }
                    Text("Phát và thêm hàng đợi dùng \(ordered.count) bài đang hiện. Thông tin lưu trong thống kê cục bộ và bản sao lưu JSON không mã hóa.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if groups == nil {
                    Text("Danh sách vượt giới hạn 50.000 mục; không thể hiển thị an toàn.").foregroundStyle(.secondary)
                } else if sections.isEmpty {
                    Text(needle.isEmpty ? "Chưa có lượt nghe cục bộ đủ điều kiện." : "Không tìm thấy bài phù hợp.").foregroundStyle(.secondary)
                }
                ForEach(sections) { section in
                    Section(section.day.formatted(date: .long, time: .omitted)) {
                        ForEach(section.entries, id: \.id) { entry in
                            if let track = byID[entry.id]?.first {
                                Button { library.play(track, in: ordered); dismiss() } label: {
                                    HStack(spacing: 12) {
                                        CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                            .onAppear { library.ensureLocalArtwork(for: track) }
                                        VStack(alignment: .leading) {
                                            Text(library.displayTitle(track)).foregroundStyle(.primary).lineLimit(1)
                                            Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        Text(Date(timeIntervalSince1970: entry.timestamp).formatted(date: .omitted, time: .shortened))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ hoặc album")
            .navigationTitle("Lượt ghi gần nhất")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
