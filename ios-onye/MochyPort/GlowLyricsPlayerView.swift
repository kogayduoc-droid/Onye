// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct GlowLyricsPlayerView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accent: Color
    let lyrics: SavedLyricsSnapshot
    let onChangeOffset: (Double) -> Void
    let onOpenLyricsEditor: () -> Void
    let onOpenAudioLab: () -> Void
    let onOpenQueue: () -> Void

    @AppStorage("onye.lyrics.autoFollow") private var autoFollow = true
    @AppStorage("onye.lyrics.wordHighlight") private var wordHighlight = true
    @State private var isScrubbing = false
    @State private var scrubTrackID: String?
    @State private var scrubPosition: Double = 0

    private var activeLineID: Int? {
        guard lyrics.trackID == library.current?.id, lyrics.isTimed else { return nil }
        return LRCParser.activeLineID(lyrics.lines, position: library.position + lyrics.timingOffset)
    }

    private var badgeText: String? {
        guard let current = library.current else { return nil }
        return AudioFormatBadge.label(for: current, metadata: library.metadata[current.id])
    }

    var body: some View {
        VStack(spacing: 12) {
            compactHeader
                .padding(.horizontal, 20)

            lyricsScrollArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if lyrics.trackID == library.current?.id, !lyrics.lines.isEmpty, lyrics.isTimed {
                lyricsTimingBar
                    .padding(.horizontal, 20)
            }

            bottomControls
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
        }
        .onChange(of: library.current?.id) { _ in
            isScrubbing = false
            scrubTrackID = nil
        }
    }

    private var compactHeader: some View {
        HStack(spacing: 12) {
            if let track = library.current {
                CoverThumbnail(image: library.artwork(for: track.id), size: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .shadow(color: Color.black.opacity(0.25), radius: 5, y: 2)
                    .onAppear { library.ensureLocalArtwork(for: track) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(library.current.map { library.displayTitle($0) } ?? "Chưa có bài hát")
                    .font(.headline)
                    .lineLimit(1)
                Text(library.current.map { library.displayArtist($0) } ?? "Onye iOS")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let badge = badgeText {
                Text(badge)
                    .font(.caption2.weight(.heavy))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.22), in: Capsule())
                    .overlay { Capsule().strokeBorder(accent.opacity(0.55), lineWidth: 0.8) }
                    .foregroundStyle(accent)
            }
        }
        .padding(10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: accent, elevation: 6)
    }

    private var lyricsScrollArea: some View {
        Group {
            if lyrics.trackID != library.current?.id || lyrics.lines.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 38))
                        .foregroundStyle(accent)
                    Text("Chưa có lời cho bài này")
                        .font(.headline)
                    Text("Bạn có thể tìm lời trực tuyến, đọc lời nhúng hoặc nhập tệp LRC/TXT.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Mở trình quản lý lời") {
                        onOpenLyricsEditor()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                }
                .padding(24)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 22) {
                            Color.clear.frame(height: 16)
                            ForEach(lyrics.lines) { line in
                                let isActive = lyrics.isTimed && line.id == activeLineID
                                Button {
                                    guard lyrics.isTimed,
                                          let currentID = library.current?.id,
                                          currentID == lyrics.trackID,
                                          let target = SavedLyricsLoader.clampedSeekTarget(
                                            lineTime: line.time,
                                            offset: lyrics.timingOffset,
                                            duration: library.duration
                                          ) else { return }
                                    library.seek(to: target)
                                } label: {
                                    renderedGlowText(line: line, isActive: isActive)
                                        .font(isActive ? .title2.weight(.heavy) : .title3.weight(.bold))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .blur(radius: (!lyrics.isTimed || isActive || reduceMotion) ? 0 : 0.7)
                                        .opacity(!lyrics.isTimed ? 0.92 : (isActive ? 1.0 : 0.42))
                                        .shadow(color: isActive ? .white.opacity(scheme == .dark ? 0.72 : 0.0) : .clear, radius: isActive ? 12 : 0)
                                        .shadow(color: isActive ? accent.opacity(0.65) : .clear, radius: isActive ? 16 : 0)
                                        .scaleEffect(isActive && !reduceMotion ? 1.02 : 1.0, anchor: .leading)
                                        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: isActive)
                                }
                                .buttonStyle(.plain)
                                .id(line.id)
                            }
                            Color.clear.frame(height: 48)
                        }
                        .padding(.horizontal, 24)
                    }
                    .id(lyrics.trackID)
                    .onChange(of: activeLineID) { id in
                        guard autoFollow, lyrics.isTimed, let id = id else { return }
                        if reduceMotion {
                            proxy.scrollTo(id, anchor: .center)
                        } else {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                proxy.scrollTo(id, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    private func renderedGlowText(line: LyricLine, isActive: Bool) -> Text {
        let activeColor: Color = scheme == .dark ? .white : .primary
        let dimColor: Color = scheme == .dark ? .white.opacity(0.45) : .secondary
        guard wordHighlight, lyrics.isTimed, isActive, !line.words.isEmpty else {
            return Text(line.text).foregroundColor(isActive || !lyrics.isTimed ? activeColor : dimColor)
        }
        let time = library.position + lyrics.timingOffset
        return line.words.reduce(Text("")) { acc, word in
            acc + Text(word.text).foregroundColor(word.time <= time ? activeColor : dimColor)
        }
    }

    private var lyricsTimingBar: some View {
        HStack(spacing: 14) {
            Button {
                guard let currentID = library.current?.id, currentID == lyrics.trackID,
                      let prevTime = LRCParser.adjacentTime(lyrics.lines, position: library.position + lyrics.timingOffset, forward: false),
                      let target = SavedLyricsLoader.clampedSeekTarget(lineTime: prevTime, offset: lyrics.timingOffset, duration: library.duration) else { return }
                library.seek(to: target)
            } label: {
                Image(systemName: "backward.end.fill").font(.caption)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Câu lời trước")

            Button {
                guard let currentID = library.current?.id, currentID == lyrics.trackID,
                      let nextTime = LRCParser.adjacentTime(lyrics.lines, position: library.position + lyrics.timingOffset, forward: true),
                      let target = SavedLyricsLoader.clampedSeekTarget(lineTime: nextTime, offset: lyrics.timingOffset, duration: library.duration) else { return }
                library.seek(to: target)
            } label: {
                Image(systemName: "forward.end.fill").font(.caption)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Câu lời sau")

            Spacer()

            Menu {
                Toggle("Tự cuộn theo câu", isOn: $autoFollow)
                Toggle("Tô sáng từng từ (Enhanced LRC)", isOn: $wordHighlight)
                Divider()
                Button("Lời sớm hơn 0,25 giây") { onChangeOffset(lyrics.timingOffset + 0.25) }
                Button("Lời chậm hơn 0,25 giây") { onChangeOffset(lyrics.timingOffset - 0.25) }
                Button("Đặt lại độ lệch (0,00s)") { onChangeOffset(0) }
                Divider()
                Button("Mở trình sửa & tìm lời") { onOpenLyricsEditor() }
            } label: {
                Label(String(format: "Lệch %+.2fs", lyrics.timingOffset), systemImage: "timer")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .liquidGlass(in: Capsule(), tint: accent, elevation: 4)
    }

    private var bottomControls: some View {
        VStack(spacing: 12) {
            // Thanh tua tuyến tính có bảo vệ track ID
            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: {
                            let val = (isScrubbing && scrubTrackID == library.current?.id) ? scrubPosition : library.position
                            return min(max(0, val), max(library.duration, 0.001))
                        },
                        set: { value in
                            scrubPosition = value
                            if !isScrubbing { library.seek(to: value) }
                        }
                    ),
                    in: 0...max(library.duration, 0.001),
                    onEditingChanged: { editing in
                        if editing {
                            scrubPosition = library.position
                            scrubTrackID = library.current?.id
                            isScrubbing = true
                        } else if isScrubbing {
                            let expected = scrubTrackID
                            isScrubbing = false
                            scrubTrackID = nil
                            if expected == library.current?.id {
                                library.seek(to: scrubPosition)
                            }
                        }
                    }
                )
                .tint(accent)
                .disabled(library.duration <= 0)

                HStack {
                    Text(onyeTimeText((isScrubbing && scrubTrackID == library.current?.id) ? scrubPosition : library.position))
                    Spacer()
                    Text(onyeTimeText(library.duration))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            // Cụm điều khiển thoáng
            HStack(spacing: 26) {
                Button { library.toggleShuffle() } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(library.shuffle ? accent : .secondary)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel(library.shuffle ? "Ngẫu nhiên: bật" : "Ngẫu nhiên: tắt")

                Button { library.previous() } label: {
                    Image(systemName: "backward.fill").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Bài trước")

                Button { library.toggle() } label: {
                    Image(systemName: library.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 32, weight: .bold))
                        .frame(width: 56, height: 56)
                }
                .accessibilityLabel(library.isPlaying ? "Tạm dừng" : "Phát")

                Button { library.next() } label: {
                    Image(systemName: "forward.fill").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Bài tiếp theo")

                Button { library.cycleRepeat() } label: {
                    Image(systemName: library.repeatMode == 2 ? "repeat.1" : "repeat")
                        .foregroundStyle(library.repeatMode == 0 ? .secondary : accent)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel(library.repeatMode == 0 ? "Lặp: tắt" : library.repeatMode == 1 ? "Lặp danh sách" : "Lặp một bài")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)

            // Thanh âm lượng ngang
            HStack(spacing: 10) {
                Image(systemName: "speaker.fill").font(.caption).foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { Double(library.playerVolumePercent) },
                        set: { library.setPlayerVolume(Int(round($0))) }
                    ),
                    in: 0...100
                )
                .tint(accent)
                Image(systemName: "speaker.wave.3.fill").font(.caption).foregroundStyle(.secondary)
            }

            // 3 icon đáy: Lời, Tai nghe (Audio Lab), Hàng chờ
            HStack(spacing: 42) {
                Button { onOpenLyricsEditor() } label: {
                    Image(systemName: "quote.bubble.fill").foregroundStyle(accent).frame(width: 44, height: 36)
                }
                .accessibilityLabel("Quản lý lời bài hát")
                Button { onOpenAudioLab() } label: {
                    Image(systemName: "headphones").foregroundStyle(.primary).frame(width: 44, height: 36)
                }
                .accessibilityLabel("Audio Lab Equalizer")
                Button { onOpenQueue() } label: {
                    Image(systemName: "list.bullet").foregroundStyle(.primary).frame(width: 44, height: 36)
                }
                .accessibilityLabel("Hàng chờ")
            }
            .buttonStyle(.plain)
            .font(.title3)
        }
    }
}
