import SwiftUI

enum RecapSelection {
    case artist(LocalArtistKey)
    case album(AlbumGroupKey)
    var title: String {
        switch self { case .artist(let key): return key.displayName; case .album(let key): return key.displayName }
    }
    func matches(artist: String?, album: String?, albumArtist: String?) -> Bool {
        switch self {
        case .artist(let key): return ArtistRules.key(artist) == key
        case .album(let key): return AlbumGrouping.key(album: album, albumArtist: albumArtist, artist: artist) == key
        }
    }
}

struct RecapGroupView: View {
    @EnvironmentObject private var library: LocalLibrary
    let selection: RecapSelection
    @State private var query = ""
    @State private var showPlayer = false

    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let songs = library.tracks.filter { track in
            (library.localPlayCounts[track.id] ?? 0) > 0 &&
            selection.matches(artist: library.effectiveArtist(track), album: library.effectiveAlbum(track), albumArtist: library.effectiveAlbumArtist(track)) &&
            LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle(track), artist: library.displayArtist(track),
                                       album: library.displayAlbum(track), genre: library.effectiveGenre(track), filename: track.id)
        }.sorted {
            let left = library.localPlayCounts[$0.id] ?? 0, right = library.localPlayCounts[$1.id] ?? 0
            if left != right { return left > right }
            let comparison = library.displayTitle($0).localizedStandardCompare(library.displayTitle($1))
            return comparison == .orderedSame ? $0.id < $1.id : comparison == .orderedAscending
        }
        List {
            Section {
                Text("Chỉ các tệp hiện có lượt ghi trên máy. Danh sách dùng dữ liệu hiện tại, có thể khác bảng tổng kết chụp trước đó. Phát và thêm hàng đợi dùng kết quả đang hiện sau tìm kiếm.")
                    .font(.footnote).foregroundStyle(.secondary)
                if !songs.isEmpty { CollectionPlaybackControls(tracks: songs) }
            }
            if songs.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
            ForEach(songs) { track in
                Button {
                    library.play(track, in: songs)
                    showPlayer = true
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(library.displayTitle(track)).foregroundStyle(.primary)
                            Text("\(library.displayArtist(track)) · \(library.displayAlbum(track))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(library.localPlayCounts[track.id] ?? 0) lượt").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Tìm bài trong nhóm")
        .navigationTitle(selection.title)
        .sheet(isPresented: $showPlayer) { PlayerView().environmentObject(library) }
    }
}
