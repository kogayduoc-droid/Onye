import SwiftUI

private struct AddedSection: Identifiable {
    let id: RecentlyAddedBucket
    let tracks: [Track]
}

/// Màn duyệt cục bộ, dựa trên ngày tạo tệp thay vì dữ liệu sự kiện nhập.
struct RecentlyAddedView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var onlyFavorites = false
    @State private var onlyDownloaded = false

    var body: some View {
        let songs = library.filteredTracks(query: query, favoritesOnly: onlyFavorites, downloadedOnly: onlyDownloaded, sort: .createdDate)
        let now = Date()
        let calendar = RecentlyAddedRules.calendar()
        let grouped = Dictionary(grouping: songs) { RecentlyAddedRules.bucket($0.fileCreatedAt, now: now, calendar: calendar) }
        let sections = grouped.keys.sorted(by: RecentlyAddedRules.less).map { AddedSection(id: $0, tracks: grouped[$0] ?? []) }
        let ordered = sections.flatMap(\.tracks)
        NavigationStack {
            List {
                Section {
                    Text("Nhóm theo ngày tạo bản sao tệp mà hệ thống cung cấp, không phải thời điểm thêm chính xác. Nhập lại, khôi phục hoặc đổi đồng hồ có thể làm ngày khác đi; bài không rõ ngày vẫn hiển thị.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Toggle("Chỉ hiện yêu thích", isOn: $onlyFavorites)
                    Toggle("Chỉ hiện bản tải được nhận diện", isOn: $onlyDownloaded)
                    if !ordered.isEmpty { CollectionPlaybackControls(tracks: ordered) }
                    Text("Phát và thêm hàng đợi dùng \(ordered.count) kết quả đang hiện.").font(.caption).foregroundStyle(.secondary)
                }
                if ordered.isEmpty { Text(library.tracks.isEmpty ? "Chưa có bài trên máy." : "Không tìm thấy bài phù hợp.").foregroundStyle(.secondary) }
                ForEach(sections) { section in
                    Section(RecentlyAddedRules.title(section.id)) {
                        ForEach(section.tracks) { track in
                            Button { library.play(track, in: ordered); dismiss() } label: {
                                HStack(spacing: 12) {
                                    CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                        .onAppear { library.ensureLocalArtwork(for: track) }
                                    VStack(alignment: .leading) {
                                        Text(library.displayTitle(track)).foregroundStyle(.primary).lineLimit(1)
                                        Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if let date = track.fileCreatedAt, section.id != .unknown {
                                        Text(date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ hoặc album")
            .navigationTitle("Nhạc mới thêm")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
