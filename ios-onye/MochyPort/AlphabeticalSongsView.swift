import SwiftUI

private struct AlphabeticalSongSection: Identifiable {
    let id: String
    let tracks: [Track]
}

/// Bản duyệt kỹ thuật tạm cho thư viện cục bộ, không thay đổi thứ tự lưu.
struct AlphabeticalSongsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var downloadedOnly = false

    var body: some View {
        let tracks = library.filteredTracks(query: query, favoritesOnly: favoritesOnly,
                                            downloadedOnly: downloadedOnly, sort: .title)
            .filter { library.localIndex.matches($0) }
        let grouped = Dictionary(grouping: tracks) { LibraryAlphabetRules.section(title: library.displayTitle($0)) }
        let sections = grouped.keys.sorted(by: LibraryAlphabetRules.less)
            .map { AlphabeticalSongSection(id: $0, tracks: grouped[$0] ?? []) }
        let ordered = sections.flatMap(\.tracks)
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section {
                        Text("Duyệt bài cục bộ theo chữ đầu của tên hiển thị; chữ có dấu được gom về chữ cơ bản, kana và Hangul được nhóm theo hàng đầu, Hán tự theo phiên âm ước lượng, số và ký hiệu vào #. Cách nhóm này chưa giống hoàn toàn chỉ mục đa ngôn ngữ Android.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Toggle("Chỉ hiện yêu thích", isOn: $favoritesOnly)
                        Toggle("Chỉ hiện bản tải được nhận diện", isOn: $downloadedOnly)
                        Text("\(ordered.count) bài đang hiện; ID mơ hồ được bỏ qua.").font(.caption).foregroundStyle(.secondary)
                        if !ordered.isEmpty { CollectionPlaybackControls(tracks: ordered) }
                    }
                    PlaylistDurationSummaryView(
                        tracks: ordered, missingCount: 0, conflictCount: 0,
                        title: "Thời lượng kết quả đang hiện",
                        scopeDescription: "Đọc theo yêu cầu tối đa 1.000 bài đầu sau lọc; bài có định danh mơ hồ bị bỏ qua. Đây là ảnh chụp, có thể cũ nếu tệp đổi.",
                        showPlaylistExclusions: false
                    )
                    if ordered.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
                    ForEach(sections) { section in
                        Section {
                            CollectionPlaybackControls(tracks: section.tracks)
                            ForEach(section.tracks) { track in
                                Button { library.play(track, in: ordered); dismiss() } label: {
                                    HStack(spacing: 12) {
                                        CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                            .onAppear { library.ensureLocalArtwork(for: track) }
                                        VStack(alignment: .leading) {
                                            Text(library.displayTitle(track)).foregroundStyle(.primary).lineLimit(1)
                                            Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                }
                                .modifier(LocalCollectionActions(track: track))
                            }
                        } header: {
                            Text("\(section.id) · \(section.tracks.count) bài").id(section.id)
                        }
                    }
                }
                .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ hoặc album")
                .navigationTitle("Bài hát theo chữ")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Menu("Đến nhóm") {
                            ForEach(sections.prefix(80)) { section in
                                Button(section.id) { proxy.scrollTo(section.id, anchor: .top) }
                            }
                            if sections.count > 80 { Text("Chỉ hiện 80 nhóm đầu; cuộn để xem thêm.") }
                        }.disabled(sections.isEmpty)
                    }
                }
            }
        }
    }
}
