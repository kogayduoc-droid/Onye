import Combine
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
    @State private var dateFilter: RecentlyAddedFilter = .all
    @State private var referenceDate = Date()
    @State private var referenceTimeZone = TimeZone.current
    @Environment(\.scenePhase) private var scenePhase
    private let clock = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        let now = referenceDate
        let calendar = RecentlyAddedRules.calendar(timeZone: referenceTimeZone)
        let songs = library.filteredTracks(query: query, favoritesOnly: onlyFavorites, downloadedOnly: onlyDownloaded, sort: .createdDate)
            .filter { library.localIndex.matches($0) && dateFilter.includes(RecentlyAddedRules.bucket($0.fileCreatedAt, now: now, calendar: calendar)) }
        let grouped = Dictionary(grouping: songs) { RecentlyAddedRules.bucket($0.fileCreatedAt, now: now, calendar: calendar) }
        let sections = grouped.keys.sorted(by: RecentlyAddedRules.less).map { AddedSection(id: $0, tracks: grouped[$0] ?? []) }
        let ordered = sections.flatMap(\.tracks)
        NavigationStack {
            List {
                Section {
                    Text("Nhóm theo ngày tạo bản sao tệp mà hệ thống cung cấp, không phải thời điểm thêm chính xác. Nhập lại, khôi phục hoặc đổi đồng hồ có thể làm ngày khác đi; bài không rõ ngày vẫn hiển thị.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Picker("Nhóm ngày", selection: $dateFilter) {
                        ForEach(RecentlyAddedFilter.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Chỉ hiện yêu thích", isOn: $onlyFavorites)
                    Toggle("Chỉ hiện bản tải được nhận diện", isOn: $onlyDownloaded)
                    if !ordered.isEmpty { CollectionPlaybackControls(tracks: ordered) }
                    Text("Phát và thêm hàng đợi dùng \(ordered.count) kết quả đang hiện.").font(.caption).foregroundStyle(.secondary)
                }
                PlaylistDurationSummaryView(
                    tracks: ordered, missingCount: 0, conflictCount: 0,
                    title: "Thời lượng kết quả đang hiện",
                    scopeDescription: "Đọc theo yêu cầu, tối đa 1.000 bài đầu trong kết quả sau lọc. Không gồm bài có định danh mơ hồ. Đây là ảnh chụp, có thể thay đổi nếu tệp đổi; ngày tạo tệp không phải ngày nhập Android.",
                    showPlaylistExclusions: false
                )
                if ordered.isEmpty { Text(library.tracks.isEmpty ? "Chưa có bài trên máy." : "Không tìm thấy bài phù hợp.").foregroundStyle(.secondary) }
                ForEach(sections) { section in
                    Section(RecentlyAddedRules.title(section.id)) {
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
                                    Spacer()
                                    if let relative = RecentlyAddedRules.relativeCreationDate(track.fileCreatedAt, now: now, calendar: calendar) {
                                        Text(relative).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .modifier(LocalCollectionActions(track: track))
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ hoặc album")
            .onReceive(clock) { current in refreshDateIfNeeded(current) }
            .onChange(of: scenePhase) { phase in
                if phase == .active { refreshDateIfNeeded(Date()) }
            }
            .navigationTitle("Nhạc mới thêm")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }

    private func refreshDateIfNeeded(_ current: Date) {
        let zone = TimeZone.current
        if RecentlyAddedRules.needsRefresh(reference: referenceDate, current: current,
                                           referenceTimeZone: referenceTimeZone, currentTimeZone: zone) {
            referenceDate = current
            referenceTimeZone = zone
        }
    }
}
