// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

enum SearchTabRules {
    static let maxRenderedTracks = 200

    static func cappedTracks(_ matches: [Track], limit: Int = maxRenderedTracks) -> (visible: [Track], hiddenCount: Int) {
        let clamped = max(0, limit)
        if matches.count <= clamped {
            return (matches, 0)
        }
        return (Array(matches.prefix(clamped)), matches.count - clamped)
    }
}

struct SearchTabView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.colorScheme) private var scheme

    let accent: Color
    let onOpenPlayer: () -> Void

    @State private var query = ""
    @FocusState private var isFocused: Bool
    @State private var showRecentSearchHistory = false
    @State private var showServerSearch = false
    @State private var showAlbums = false
    @State private var showArtists = false
    @State private var showPlaylists = false

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var allMatchedTracks: [Track] {
        guard !trimmedQuery.isEmpty else { return [] }
        return library.filteredTracks(
            query: trimmedQuery,
            favoritesOnly: false,
            downloadedOnly: false,
            sort: .title,
            listenFilter: .all
        )
    }

    private var matchedPlaylists: [LocalPlaylist] {
        guard !trimmedQuery.isEmpty else { return [] }
        let needle = LibrarySearch.normalized(trimmedQuery)
        return library.playlists.filter { LibrarySearch.matches(needle: needle, fields: [$0.name]) }
    }

    private var recentOpenedTracks: [Track] {
        let map = HomeTabRules.uniqueTrackMap(library.tracks)
        return library.recentSearchTrackIDs.compactMap { map[$0] }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                searchInputBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if trimmedQuery.isEmpty {
                            emptyQueryContent
                        } else {
                            resultsContent
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 156)
                }
            }
            .background(OnyeDesign.ambientGradient(accent: accent, scheme: scheme).ignoresSafeArea())
            .navigationTitle("Tìm kiếm")
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    isFocused = true
                }
            }
            .sheet(isPresented: $showRecentSearchHistory) { RecentSearchTracksView().environmentObject(library) }
            .sheet(isPresented: $showServerSearch) { SubsonicSearchView().environmentObject(library) }
            .sheet(isPresented: $showAlbums) { LocalAlbumsView().environmentObject(library) }
            .sheet(isPresented: $showArtists) { LocalArtistsView().environmentObject(library) }
            .sheet(isPresented: $showPlaylists) { PlaylistListView().environmentObject(library) }
        }
    }

    private var searchInputBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Tìm bài hát, nghệ sĩ, album trên máy…", text: $query)
                .focused($isFocused)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Xóa từ khóa")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .liquidGlass(in: Capsule(), tint: accent, elevation: 6)
    }

    private var emptyQueryContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                quickPill(title: "Album", icon: "square.stack.fill") { showAlbums = true }
                quickPill(title: "Nghệ sĩ", icon: "music.mic") { showArtists = true }
                quickPill(title: "Playlist", icon: "music.note.list") { showPlaylists = true }
                quickPill(title: "Subsonic", icon: "network") { showServerSearch = true }
            }

            if !recentOpenedTracks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Đã mở gần đây khi tìm")
                            .font(.headline)
                        Spacer()
                        Button("Quản lý") { showRecentSearchHistory = true }
                            .font(.subheadline)
                            .foregroundStyle(accent)
                    }

                    ForEach(recentOpenedTracks.prefix(12)) { track in
                        trackRow(track, playPool: recentOpenedTracks)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                    Text("Tìm kiếm hoàn toàn cục bộ")
                        .font(.headline)
                    Text("Từ khóa không được gửi lên mạng. Dùng nút Subsonic ở trên nếu bạn muốn tìm trên máy chủ nhạc riêng.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: accent, elevation: 4)
            }
        }
    }

    private var resultsContent: some View {
        let matches = allMatchedTracks
        let capped = SearchTabRules.cappedTracks(matches)
        return VStack(alignment: .leading, spacing: 16) {
            if matches.isEmpty && matchedPlaylists.isEmpty {
                VStack(spacing: 10) {
                    Text("Không tìm thấy kết quả cho \"\(trimmedQuery)\"")
                        .font(.headline)
                    Button("Tìm trên máy chủ Subsonic") { showServerSearch = true }
                        .buttonStyle(.bordered)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            } else {
                if !matchedPlaylists.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Playlist (\(matchedPlaylists.count))")
                            .font(.headline)
                        ForEach(matchedPlaylists) { playlist in
                            Button {
                                let tracks = library.playlistTracks(playlist.id)
                                guard !tracks.isEmpty else { return }
                                library.playCollection(tracks, shuffled: false)
                                onOpenPlayer()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "music.note.list")
                                        .foregroundStyle(accent)
                                        .frame(width: 38, height: 38)
                                        .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        Text("\(playlist.trackIDs.count) mục").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle.fill").foregroundStyle(accent)
                                }
                                .padding(10)
                                .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), elevation: 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !matches.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Bài hát (\(matches.count))")
                                .font(.headline)
                            Spacer()
                            Button("Phát tất cả") {
                                library.playCollection(matches, shuffled: false)
                                onOpenPlayer()
                            }
                            .font(.subheadline)
                            .foregroundStyle(accent)
                        }

                        if capped.hiddenCount > 0 {
                            Text("Đang hiển thị \(capped.visible.count)/\(matches.count) bài đầu tiên (ẩn \(capped.hiddenCount) bài để giữ mượt). Phát tất cả vẫn dùng đủ kết quả.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        LazyVStack(spacing: 8) {
                            ForEach(capped.visible) { track in
                                trackRow(track, playPool: matches)
                            }
                        }
                    }
                }
            }
        }
    }

    private func trackRow(_ track: Track, playPool: [Track]) -> some View {
        Button {
            library.rememberSearchTrack(track, query: trimmedQuery)
            library.play(track, in: playPool)
            onOpenPlayer()
        } label: {
            HStack(spacing: 12) {
                CoverThumbnail(image: library.artwork(for: track.id), size: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onAppear { library.ensureLocalArtwork(for: track) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(library.displayTitle(track))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(library.displayArtist(track))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if let badge = AudioFormatBadge.label(for: track, metadata: library.metadata[track.id]) {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(accent.opacity(0.18), in: Capsule())
                        .foregroundStyle(accent)
                }
                if library.current?.id == track.id {
                    Image(systemName: "waveform")
                        .foregroundStyle(accent)
                }
            }
            .padding(8)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), elevation: 3)
        }
        .buttonStyle(.plain)
    }

    private func quickPill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.subheadline)
                Text(title)
                    .font(.caption2.weight(.medium))
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), tint: accent, elevation: 4)
        }
        .buttonStyle(.plain)
    }
}
