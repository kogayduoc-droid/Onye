// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct NowPlayingSheet: View {
    @EnvironmentObject private var library: LocalLibrary
    @EnvironmentObject private var audioLab: AudioLabController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("onye.ui.nowPlayingStyle") private var styleRaw = OnyeNowPlayingStyle.arcVinyl.rawValue

    @State private var lyrics = SavedLyricsSnapshot.empty(trackID: "")
    @State private var showQueue = false
    @State private var showLyricsEditor = false
    @State private var showTrackInfo = false
    @State private var showSleepTimer = false
    @State private var showABRepeat = false
    @State private var showPlayerVolume = false
    @State private var showAddToPlaylist = false
    @State private var showClassicPlayer = false
    @State private var audioShare: AudioShareDraft?
    @State private var bookmarkMessage: String?

    private var selectedStyle: OnyeNowPlayingStyle {
        OnyeNowPlayingStyle(rawValue: styleRaw) ?? .arcVinyl
    }

    private var ambientAccent: Color {
        guard let id = library.current?.id else { return OnyeDesign.mochyAccent }
        return ArtworkColorExtractor.averageRGB(from: library.artwork(for: id)).color
    }

    var body: some View {
        ZStack {
            OnyeDesign.ambientGradient(accent: ambientAccent, scheme: scheme)
                .ignoresSafeArea()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: library.current?.id)

            VStack(spacing: 10) {
                topStyleBar
                    .padding(.horizontal, 14)
                    .padding(.top, 10)

                Group {
                    switch selectedStyle {
                    case .arcVinyl:
                        ArcVinylPlayerView(
                            accent: ambientAccent,
                            lyrics: lyrics,
                            onOpenQueue: { showQueue = true },
                            onOpenAudioLab: { selectStyle(.audioLab) },
                            onOpenLyricsEditor: { showLyricsEditor = true }
                        )
                    case .glowLyrics:
                        GlowLyricsPlayerView(
                            accent: ambientAccent,
                            lyrics: lyrics,
                            onChangeOffset: { newOffset in
                                guard let id = library.current?.id, id == lyrics.trackID else { return }
                                let saved = SavedLyricsLoader.saveOffset(newOffset, trackID: id)
                                lyrics = SavedLyricsSnapshot(trackID: id, lines: lyrics.lines, isTimed: lyrics.isTimed, timingOffset: saved)
                            },
                            onOpenLyricsEditor: { showLyricsEditor = true },
                            onOpenAudioLab: { selectStyle(.audioLab) },
                            onOpenQueue: { showQueue = true }
                        )
                    case .cinematic:
                        CinematicPlayerView(
                            accent: ambientAccent,
                            lyrics: lyrics,
                            onOpenQueue: { showQueue = true },
                            onOpenLyricsEditor: { showLyricsEditor = true }
                        )
                    case .audioLab:
                        AudioLabPlayerView(
                            accent: ambientAccent,
                            onOpenPlayerVolume: { showPlayerVolume = true }
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { reloadLyrics() }
        .onChange(of: library.current?.id) { _ in reloadLyrics() }
        .sheet(isPresented: $showQueue) { NowPlayingQueueDrawer().environmentObject(library) }
        .sheet(isPresented: $showLyricsEditor, onDismiss: { reloadLyrics() }) { LocalLyricsView().environmentObject(library) }
        .sheet(isPresented: $showTrackInfo) { TrackInfoView().environmentObject(library) }
        .sheet(isPresented: $showSleepTimer) { SleepTimerView().environmentObject(library) }
        .sheet(isPresented: $showABRepeat) { ABRepeatView().environmentObject(library) }
        .sheet(isPresented: $showPlayerVolume) { PlayerVolumeView().environmentObject(library) }
        .sheet(isPresented: $showAddToPlaylist) { AddToPlaylistView(track: library.current).environmentObject(library) }
        .sheet(isPresented: $showClassicPlayer) { PlayerView().environmentObject(library) }
        .sheet(item: $audioShare) { draft in AudioShareSheet(url: draft.url) }
        .alert("Onye", isPresented: Binding(get: { bookmarkMessage != nil }, set: { if !$0 { bookmarkMessage = nil } })) {
            Button("Đóng", role: .cancel) { bookmarkMessage = nil }
        } message: {
            Text(bookmarkMessage ?? "")
        }
    }

    private var topStyleBar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .liquidGlass(in: Circle(), elevation: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Thu gọn màn hình Đang phát")

            // Viên thuốc chia đều 4 phong cách vừa khít chiều ngang iPhone (không bị cắt chữ)
            HStack(spacing: 2) {
                ForEach(OnyeNowPlayingStyle.allCases) { style in
                    let isSelected = selectedStyle == style
                    Button {
                        selectStyle(style)
                    } label: {
                        Text(style.shortTitle)
                            .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(isSelected ? .white : .primary.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(LinearGradient(colors: [ambientAccent, OnyeDesign.mochyPink], startPoint: .leading, endPoint: .trailing))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .liquidGlass(in: Capsule(), tint: ambientAccent, elevation: 4)

            Menu {
                Button("Thông tin bài hát") { showTrackInfo = true }
                Button("Thêm vào playlist") { showAddToPlaylist = true }.disabled(library.current == nil)
                Button("Quản lý / Tìm lời bài hát") { showLyricsEditor = true }
                Divider()
                if let current = library.current, current.stableID == nil {
                    Button("Lưu dấu vị trí hiện tại") {
                        bookmarkMessage = library.saveCurrentBookmark()
                            ? "Đã lưu dấu vị trí hiện tại."
                            : "Không thể lưu dấu: cần bài cục bộ có thời lượng và vị trí hợp lệ."
                    }
                    if library.bookmarks[current.id] != nil {
                        Button("Tua tới dấu đã lưu") {
                            if !library.seekToCurrentBookmark() {
                                bookmarkMessage = "Không thể tua tới dấu đã lưu."
                            }
                        }
                    }
                    Button("Chia sẻ tệp nhạc") { audioShare = library.shareAudio(current) }
                }
                Button(library.abRange == nil ? "Lặp đoạn A–B" : "Lặp đoạn A–B · đang bật") { showABRepeat = true }
                Button("Hẹn giờ tắt nhạc") { showSleepTimer = true }
                Button("Âm lượng player (\(library.playerVolumePercent)%)") { showPlayerVolume = true }
                Menu("Tốc độ phát · \(String(format: "%g", library.playbackRate))×") {
                    ForEach(PlaybackSpeed.supported, id: \.self) { speed in
                        Button { library.setPlaybackRate(speed) } label: {
                            if speed == library.playbackRate { Label("\(String(format: "%g", speed))×", systemImage: "checkmark") }
                            else { Text("\(String(format: "%g", speed))×") }
                        }
                    }
                }
                Divider()
                Button("Mở trình phát cổ điển") { showClassicPlayer = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .liquidGlass(in: Circle(), elevation: 4)
            }
            .accessibilityLabel("Tùy chọn thêm")
        }
    }

    private func selectStyle(_ style: OnyeNowPlayingStyle) {
        if reduceMotion {
            styleRaw = style.rawValue
        } else {
            withAnimation(OnyeDesign.spring) {
                styleRaw = style.rawValue
            }
        }
    }

    private func reloadLyrics() {
        guard let id = library.current?.id else {
            lyrics = SavedLyricsSnapshot.empty(trackID: "")
            return
        }
        lyrics = SavedLyricsLoader.load(trackID: id)
    }
}
