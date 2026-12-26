// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct ProfileTabView: View {
    @EnvironmentObject private var library: LocalLibrary
    @EnvironmentObject private var audioLab: AudioLabController
    @Environment(\.colorScheme) private var scheme

    let accent: Color
    let onOpenAudioLab: () -> Void

    @AppStorage("onye.ui.appearance") private var appearanceRaw = OnyeAppearanceMode.system.rawValue
    @AppStorage("onye.ui.tabBarStyle") private var tabBarStyleRaw = OnyeTabBarStyle.detachedSearch.rawValue
    @AppStorage("onye.ui.nowPlayingStyle") private var nowPlayingStyleRaw = OnyeNowPlayingStyle.arcVinyl.rawValue

    @State private var showVolume = false
    @State private var showSleepTimer = false
    @State private var showBackup = false
    @State private var showOfflineStorage = false
    @State private var showServer = false
    @State private var showAbout = false
    @State private var showListenEvents = false
    @State private var showMostPlayed = false
    @State private var showDuplicates = false
    @State private var showBookmarks = false
    @State private var showSessions = false
    @State private var showSmartCollections = false

    private var sleepStatusText: String {
        if let end = library.sleepEnd, end > Date() {
            let minutes = max(1, Int(ceil(end.timeIntervalSinceNow / 60)))
            return "Còn khoảng \(minutes) phút"
        }
        if let tracks = library.sleepTracksRemaining, tracks > 0 {
            return tracks == 1 ? "Sau bài hiện tại" : "Sau \(tracks) bài"
        }
        return "Đang tắt"
    }

    private var audioLabSummary: String {
        if !audioLab.settings.enabled { return "Đang tắt" }
        var parts: [String] = [audioLab.settings.preset.title]
        if audioLab.settings.room3D { parts.append("3D") }
        if audioLab.settings.audio8D { parts.append("8D") }
        if audioLab.settings.crossmix { parts.append("Crossmix") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing))
                            Image(systemName: "waveform.circle.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 56, height: 56)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Onye iOS")
                                .font(.title3.bold())
                            Text("\(library.tracks.count) bài cục bộ · \(library.playlists.count) playlist · \(library.favorites.count) yêu thích")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Giao diện Liquid Glass") {
                    Picker("Chế độ sáng / tối", selection: $appearanceRaw) {
                        ForEach(OnyeAppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode.rawValue)
                        }
                    }
                    Picker("Thanh điều hướng", selection: $tabBarStyleRaw) {
                        ForEach(OnyeTabBarStyle.allCases) { style in
                            Text(style.label).tag(style.rawValue)
                        }
                    }
                    Picker("Kiểu màn hình Đang phát", selection: $nowPlayingStyleRaw) {
                        ForEach(OnyeNowPlayingStyle.allCases) { style in
                            Text(style.shortTitle).tag(style.rawValue)
                        }
                    }
                }

                Section("Âm thanh & Phát nhạc") {
                    Button {
                        onOpenAudioLab()
                    } label: {
                        HStack {
                            Label("Equalizer & Audio Lab", systemImage: "slider.vertical.3")
                            Spacer()
                            Text(audioLabSummary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(.primary)

                    Button {
                        showVolume = true
                    } label: {
                        HStack {
                            Label("Âm lượng riêng của Onye", systemImage: "speaker.wave.2")
                            Spacer()
                            Text("\(library.playerVolumePercent)%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)

                    Button {
                        showSleepTimer = true
                    } label: {
                        HStack {
                            Label("Hẹn giờ tắt nhạc", systemImage: "moon.zzz")
                            Spacer()
                            Text(sleepStatusText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)

                    Picker("Tốc độ phát", selection: Binding(get: { library.playbackRate }, set: { library.setPlaybackRate($0) })) {
                        ForEach(PlaybackSpeed.supported, id: \.self) { speed in
                            Text("\(String(format: "%g", speed))×").tag(speed)
                        }
                    }

                    Picker("ReplayGain", selection: Binding(get: { library.replayGainMode }, set: { library.setReplayGainMode($0) })) {
                        ForEach(ReplayGainMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                }

                Section("Thư viện, Sao lưu & Máy chủ") {
                    Button { showBackup = true } label: { Label("Sao lưu & Khôi phục (JSON / WebDAV)", systemImage: "archivebox") }
                    Button { showOfflineStorage = true } label: { Label("Quản lý bản tải & Dung lượng", systemImage: "arrow.down.circle") }
                    Button { showServer = true } label: { Label("Máy chủ nhạc Subsonic / Navidrome", systemImage: "network") }
                    Button { showMostPlayed = true } label: { Label("Thống kê nghe nhiều trên máy", systemImage: "chart.bar.fill") }
                    Button { showListenEvents = true } label: { Label("Lịch sử lượt nghe tùy chọn", systemImage: "clock.badge.checkmark") }
                    Button { showSessions = true } label: { Label("Phiên phát cục bộ đã lưu", systemImage: "bookmark.circle") }
                    Button { showSmartCollections = true } label: { Label("Danh sách động", systemImage: "wand.and.stars") }
                    Button { showBookmarks = true } label: { Label("Dấu vị trí phát", systemImage: "bookmark") }
                    Button { showDuplicates = true } label: { Label("Kiểm tra tệp nhạc trùng", systemImage: "doc.on.doc") }
                }
                .foregroundStyle(.primary)

                Section("Ghi công & Giấy phép") {
                    Button { showAbout = true } label: {
                        Label("Giới thiệu Onye & Ghi công Mochy Music", systemImage: "info.circle")
                    }
                    .foregroundStyle(.primary)

                    Text("Onye là phần mềm mã nguồn mở miễn phí (GPL-3.0), không có tường phí hay quảng cáo. Phát triển dựa trên Mochy Music của realidkroo, kế thừa ViviMusic và Metrolist.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Color.clear.frame(height: 110).listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(OnyeDesign.ambientGradient(accent: accent, scheme: scheme).ignoresSafeArea())
            .navigationTitle("Hồ sơ")
            .sheet(isPresented: $showVolume) { PlayerVolumeView().environmentObject(library) }
            .sheet(isPresented: $showSleepTimer) { SleepTimerView().environmentObject(library) }
            .sheet(isPresented: $showBackup) { LibraryBackupView().environmentObject(library) }
            .sheet(isPresented: $showOfflineStorage) { OfflineStorageView().environmentObject(library) }
            .sheet(isPresented: $showServer) { SubsonicSearchView().environmentObject(library) }
            .sheet(isPresented: $showAbout) { AboutOnyeView() }
            .sheet(isPresented: $showListenEvents) { LocalListenEventsView().environmentObject(library) }
            .sheet(isPresented: $showMostPlayed) { MostPlayedView().environmentObject(library) }
            .sheet(isPresented: $showDuplicates) { DuplicateAudioView().environmentObject(library) }
            .sheet(isPresented: $showBookmarks) { LocalBookmarksView().environmentObject(library) }
            .sheet(isPresented: $showSessions) { SavedSessionView().environmentObject(library) }
            .sheet(isPresented: $showSmartCollections) { SmartCollectionView().environmentObject(library) }
        }
    }
}
