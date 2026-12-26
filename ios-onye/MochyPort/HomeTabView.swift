// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

enum HomeTabRules {
    static let maxMostPlayed = 8
    static let maxRecent = 12
    static let maxCrossmix = 40

    static func uniqueTrackMap(_ tracks: [Track]) -> [String: Track] {
        var counts: [String: Int] = [:]
        for track in tracks { counts[track.id, default: 0] += 1 }
        var map: [String: Track] = [:]
        for track in tracks where counts[track.id] == 1 {
            map[track.id] = track
        }
        return map
    }

    static func mostPlayed(tracks: [Track], playCounts: [String: Int], limit: Int = maxMostPlayed) -> [(track: Track, count: Int)] {
        let map = uniqueTrackMap(tracks)
        return playCounts.compactMap { id, count -> (Track, Int)? in
            guard count > 0, let track = map[id] else { return nil }
            return (track, count)
        }
        .sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.id < rhs.0.id
        }
        .prefix(max(0, limit))
        .map { (track: $0.0, count: $0.1) }
    }

    static func recentTracks(tracks: [Track], recentIDs: [String], limit: Int = maxRecent) -> [Track] {
        let map = uniqueTrackMap(tracks)
        var seen = Set<String>()
        var result: [Track] = []
        for id in recentIDs {
            guard !seen.contains(id), let track = map[id] else { continue }
            seen.insert(id)
            result.append(track)
            if result.count >= limit { break }
        }
        return result
    }

    static func spinGacha(tracks: [Track], excludingID: String? = nil) -> Track? {
        let unique = Array(uniqueTrackMap(tracks).values)
        guard !unique.isEmpty else { return nil }
        if unique.count == 1 { return unique[0] }
        let pool = excludingID.map { id in unique.filter { $0.id != id } } ?? unique
        return (pool.isEmpty ? unique : pool).randomElement()
    }

    static func crossmixTracks(tracks: [Track], favorites: Set<String>, playCounts: [String: Int], recentIDs: [String], limit: Int = maxCrossmix) -> [Track] {
        let map = uniqueTrackMap(tracks)
        var scored: [(Track, Int)] = map.values.map { track in
            var score = 1
            if favorites.contains(track.id) { score += 4 }
            if let plays = playCounts[track.id], plays > 0 { score += min(5, plays) }
            if recentIDs.prefix(20).contains(track.id) { score += 2 }
            return (track, score)
        }
        scored.sort { $0.1 > $1.1 }
        var pool = Array(scored.prefix(max(limit, 1)).map(\.0))
        pool.shuffle()
        return pool
    }
}

struct HomeTabView: View {
    @EnvironmentObject private var library: LocalLibrary
    @EnvironmentObject private var audioLab: AudioLabController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accent: Color
    let onOpenPlayer: () -> Void
    let onOpenAudioLab: () -> Void

    @State private var gachaTrack: Track?
    @State private var gachaSpinAngle: Double = 0
    @State private var importing = false
    @State private var showFavorites = false
    @State private var showPlaylists = false
    @State private var showRecent = false
    @State private var showRecentlyAdded = false
    @State private var showMostPlayed = false
    @State private var showAlphabetical = false
    @State private var showServer = false

    private var mostPlayedItems: [(track: Track, count: Int)] {
        HomeTabRules.mostPlayed(tracks: library.tracks, playCounts: library.localPlayCounts)
    }

    private var recentItems: [Track] {
        HomeTabRules.recentTracks(tracks: library.tracks, recentIDs: library.recentIDs)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    heroCarouselSection

                    if library.tracks.isEmpty {
                        emptyLibraryCard
                    } else {
                        quickShortcutsSection

                        if !mostPlayedItems.isEmpty {
                            mostPlayedRail
                        }

                        if !recentItems.isEmpty {
                            recentRail
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 156)
            }
            .background(OnyeDesign.ambientGradient(accent: accent, scheme: scheme).ignoresSafeArea())
            .navigationTitle("Trang chủ")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onOpenAudioLab()
                    } label: {
                        Image(systemName: "slider.vertical.3")
                    }
                    .accessibilityLabel("Mở Audio Lab Equalizer")
                }
            }
            .onAppear {
                if gachaTrack == nil {
                    gachaTrack = HomeTabRules.spinGacha(tracks: library.tracks)
                }
            }
            .onChange(of: library.tracks.count) { _ in
                if let currentGacha = gachaTrack, !library.tracks.contains(where: { $0.id == currentGacha.id }) {
                    gachaTrack = HomeTabRules.spinGacha(tracks: library.tracks)
                } else if gachaTrack == nil {
                    gachaTrack = HomeTabRules.spinGacha(tracks: library.tracks)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): library.importFiles(urls)
                case .failure(let error): library.errorMessage = error.localizedDescription
                }
            }
            .sheet(isPresented: $showPlaylists) { PlaylistListView().environmentObject(library) }
            .sheet(isPresented: $showRecent) { RecentTracksView().environmentObject(library) }
            .sheet(isPresented: $showRecentlyAdded) { RecentlyAddedView().environmentObject(library) }
            .sheet(isPresented: $showMostPlayed) { MostPlayedView().environmentObject(library) }
            .sheet(isPresented: $showAlphabetical) { AlphabeticalSongsView().environmentObject(library) }
            .sheet(isPresented: $showServer) { SubsonicSearchView().environmentObject(library) }
            .sheet(isPresented: $showFavorites) { LocalFavoritesQuickSheet(onOpenPlayer: onOpenPlayer).environmentObject(library) }
        }
    }

    private var heroCarouselSection: some View {
        TabView {
            mostPlayedHeroCard
                .padding(.horizontal, 2)
            gachaHeroCard
                .padding(.horizontal, 2)
            crossmixHeroCard
                .padding(.horizontal, 2)
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        .frame(height: 196)
    }

    private var mostPlayedHeroCard: some View {
        let top = mostPlayedItems.first
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let topTrack = top?.track {
                    CoverThumbnail(image: library.artwork(for: topTrack.id), size: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onAppear { library.ensureLocalArtwork(for: topTrack) }
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "flame.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                    }
                    .frame(width: 68, height: 68)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("NGHE LẠI NHIỀU NHẤT")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                    Text(top.map { library.displayTitle($0.track) } ?? "Chưa có lượt nghe")
                        .font(.headline)
                        .lineLimit(2)
                    Text(top.map { "\(library.displayArtist($0.track)) · \($0.count) lượt" } ?? "Phát nhạc để tạo bảng xếp hạng trên máy")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    let tracks = mostPlayedItems.map(\.track)
                    guard !tracks.isEmpty else { return }
                    library.playCollection(tracks, shuffled: false)
                    onOpenPlayer()
                } label: {
                    Label("Phát ngay", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(mostPlayedItems.isEmpty)

                Button("Thống kê") {
                    showMostPlayed = true
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: accent)
    }

    private var gachaHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let track = gachaTrack {
                    CoverThumbnail(image: library.artwork(for: track.id), size: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .rotationEffect(.degrees(reduceMotion ? 0 : gachaSpinAngle))
                        .onAppear { library.ensureLocalArtwork(for: track) }
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [.orange, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "die.face.5.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                    }
                    .frame(width: 68, height: 68)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("MOCHY GACHA")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.orange)
                    Text(gachaTrack.map { library.displayTitle($0) } ?? "Quay bài ngẫu nhiên")
                        .font(.headline)
                        .lineLimit(2)
                    Text(gachaTrack.map { library.displayArtist($0) } ?? "Thêm nhạc vào thư viện để bắt đầu quay")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    let picked = HomeTabRules.spinGacha(tracks: library.tracks, excludingID: gachaTrack?.id)
                    if reduceMotion {
                        gachaTrack = picked
                    } else {
                        withAnimation(OnyeDesign.spring) {
                            gachaSpinAngle += 360
                            gachaTrack = picked
                        }
                    }
                } label: {
                    Label("Quay bài", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(library.tracks.isEmpty)

                if let picked = gachaTrack {
                    Button {
                        library.play(picked, in: library.tracks)
                        onOpenPlayer()
                    } label: {
                        Label("Nghe luôn", systemImage: "play.fill")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: .orange)
    }

    private var crossmixHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [.teal, accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "waveform.path.ecg")
                        .font(.title)
                        .foregroundStyle(.white)
                }
                .frame(width: 68, height: 68)

                VStack(alignment: .leading, spacing: 4) {
                    Text("CROSSMIX")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.teal)
                    Text("Trộn nhạc theo gu của bạn")
                        .font(.headline)
                        .lineLimit(2)
                    Text("Kết hợp Yêu thích, Nghe nhiều và hiệu ứng Crossmix trong Audio Lab")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    let mix = HomeTabRules.crossmixTracks(
                        tracks: library.tracks,
                        favorites: library.favorites,
                        playCounts: library.localPlayCounts,
                        recentIDs: library.recentIDs
                    )
                    guard !mix.isEmpty else { return }
                    audioLab.setCrossmix(true)
                    library.playCollection(mix, shuffled: true)
                    onOpenPlayer()
                } label: {
                    Label("Bắt đầu Crossmix", systemImage: "shuffle")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .disabled(library.tracks.isEmpty)

                Button("Audio Lab") {
                    onOpenAudioLab()
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: .teal)
    }

    private var emptyLibraryCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.house.fill")
                .font(.system(size: 42))
                .foregroundStyle(accent)
            Text("Chưa có bài hát trên máy")
                .font(.headline)
            Text("Nhập tệp âm thanh từ ứng dụng Tệp hoặc kết nối máy chủ Subsonic để bắt đầu nghe nhạc.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Thêm nhạc") { importing = true }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                Button("Máy chủ Subsonic") { showServer = true }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: accent)
    }

    private var quickShortcutsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lối tắt nhanh")
                .font(.title3.bold())
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                shortcutTile(title: "Yêu thích", subtitle: "\(library.favorites.count) bài", icon: "heart.fill", tint: .pink) {
                    showFavorites = true
                }
                shortcutTile(title: "Playlist", subtitle: "\(library.playlists.count) danh sách", icon: "music.note.list", tint: accent) {
                    showPlaylists = true
                }
                shortcutTile(title: "Phát gần đây", subtitle: "\(recentItems.count) bài", icon: "clock.arrow.circlepath", tint: .blue) {
                    showRecent = true
                }
                shortcutTile(title: "Nhạc mới thêm", subtitle: "Theo ngày tệp", icon: "sparkles.rectangle.stack", tint: .orange) {
                    showRecentlyAdded = true
                }
                shortcutTile(title: "Theo chữ cái", subtitle: "\(library.tracks.count) bài", icon: "textformat.abc", tint: .teal) {
                    showAlphabetical = true
                }
                shortcutTile(title: "Subsonic", subtitle: "Máy chủ nhạc", icon: "network", tint: .indigo) {
                    showServer = true
                }
            }
        }
    }

    private func shortcutTile(title: String, subtitle: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: tint, elevation: 6)
        }
        .buttonStyle(.plain)
    }

    private var mostPlayedRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Nghe nhiều trên máy")
                    .font(.title3.bold())
                Spacer()
                Button("Xem tất cả") { showMostPlayed = true }
                    .font(.subheadline)
                    .foregroundStyle(accent)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(mostPlayedItems, id: \.track.id) { entry in
                        Button {
                            library.play(entry.track, in: mostPlayedItems.map(\.track))
                            onOpenPlayer()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                CoverThumbnail(image: library.artwork(for: entry.track.id), size: 128)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .onAppear { library.ensureLocalArtwork(for: entry.track) }
                                Text(library.displayTitle(entry.track))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text("\(entry.count) lượt · \(library.displayArtist(entry.track))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 128)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var recentRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Phát gần đây")
                    .font(.title3.bold())
                Spacer()
                Button("Xem tất cả") { showRecent = true }
                    .font(.subheadline)
                    .foregroundStyle(accent)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(recentItems) { track in
                        Button {
                            library.play(track, in: recentItems)
                            onOpenPlayer()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                CoverThumbnail(image: library.artwork(for: track.id), size: 112)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .onAppear { library.ensureLocalArtwork(for: track) }
                                Text(library.displayTitle(track))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(library.displayArtist(track))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 112)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct LocalFavoritesQuickSheet: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let onOpenPlayer: () -> Void

    private var favoriteTracks: [Track] {
        library.tracks.filter { library.favorites.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if favoriteTracks.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "heart.slash").font(.largeTitle).foregroundStyle(.pink)
                        Text("Chưa có bài hát yêu thích").font(.headline)
                        Text("Nhấn biểu tượng trái tim trong trình phát để lưu bài yêu thích cục bộ.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.padding()
                } else {
                    List(favoriteTracks) { track in
                        Button {
                            library.play(track, in: favoriteTracks)
                            dismiss()
                            onOpenPlayer()
                        } label: {
                            HStack(spacing: 12) {
                                CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                    .onAppear { library.ensureLocalArtwork(for: track) }
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary).lineLimit(1)
                                    Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "heart.fill").foregroundStyle(.pink)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Yêu thích cục bộ")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Phát tất cả") {
                        library.playCollection(favoriteTracks, shuffled: false)
                        dismiss()
                        onOpenPlayer()
                    }.disabled(favoriteTracks.isEmpty)
                }
            }
        }
    }
}
