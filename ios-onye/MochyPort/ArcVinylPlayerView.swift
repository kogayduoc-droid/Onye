// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct ArcVinylPlayerView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accent: Color
    let lyrics: SavedLyricsSnapshot
    let onOpenQueue: () -> Void
    let onOpenAudioLab: () -> Void
    let onOpenLyricsEditor: () -> Void

    @State private var showGlowOverlay = false
    @State private var isScrubbing = false
    @State private var scrubTrackID: String?
    @State private var scrubProgress: Double = 0

    private var activeProgress: Double {
        if isScrubbing, scrubTrackID == library.current?.id { return scrubProgress }
        guard library.duration.isFinite, library.duration > 0, library.position.isFinite else { return 0 }
        return min(1, max(0, library.position / library.duration))
    }

    private var displayedTime: Double {
        activeProgress * max(0, library.duration)
    }

    private var activeLyricLine: LyricLine? {
        guard lyrics.trackID == library.current?.id, lyrics.isTimed else { return nil }
        guard let id = LRCParser.activeLineID(lyrics.lines, position: library.position + lyrics.timingOffset) else { return nil }
        return lyrics.lines.first(where: { $0.id == id })
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let discSize = min(460, max(280, width * 1.06))
            let visibleDiscHeight = min(geo.size.height * 0.44, discSize * 0.62)

            VStack(spacing: 12) {
                // Đĩa cong ló từ mép trên xuống + thanh tua cung tròn ôm mép dưới đĩa
                ZStack(alignment: .bottom) {
                    vinylDisc(size: discSize)
                        .frame(width: width, height: visibleDiscHeight, alignment: .bottom)
                        .clipped()
                        .opacity(showGlowOverlay ? 0.24 : 1.0)
                        .scaleEffect(showGlowOverlay ? 0.92 : 1.0)
                        .animation(reduceMotion ? nil : OnyeDesign.spring, value: showGlowOverlay)

                    if showGlowOverlay {
                        glowOverlayBox
                            .frame(height: visibleDiscHeight - 26)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 22)
                            .transition(.opacity)
                    }

                    curvedArcSeekBar(width: min(width - 28, 380))
                        .frame(height: 54)
                        .offset(y: 16)
                }
                .padding(.bottom, 12)

                // Bố cục 3 cột: Trái (4 icon dọc) • Giữa (Thông tin + Tim/Tai nghe + Điều khiển) • Phải (Âm lượng dọc)
                HStack(alignment: .center, spacing: 10) {
                    leftIconColumn
                        .frame(width: 48)

                    centerControlColumn
                        .frame(maxWidth: .infinity)

                    verticalVolumeColumn
                        .frame(width: 48)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onChange(of: library.current?.id) { _ in
            isScrubbing = false
            scrubTrackID = nil
        }
    }

    private func vinylDisc(size: CGFloat) -> some View {
        let angle = ArcSeekGeometry.vinylDegrees(position: library.position, reduceMotion: reduceMotion)
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.14), Color(white: 0.04), Color.black],
                        center: .center,
                        startRadius: size * 0.18,
                        endRadius: size * 0.5
                    )
                )
                .overlay {
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), Color.white.opacity(0.04), accent.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                }
                .shadow(color: accent.opacity(0.35), radius: 22, y: 10)

            // Rãnh đĩa tinh tế
            ForEach([0.44, 0.39, 0.34], id: \.self) { ratio in
                Circle()
                    .stroke(Color.white.opacity(0.06), lineWidth: 0.8)
                    .frame(width: size * ratio * 2, height: size * ratio * 2)
            }

            // Bìa nhạc ở tâm đĩa
            Group {
                if let id = library.current?.id, let image = library.artwork(for: id) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay {
                            Image(systemName: "music.note")
                                .font(.system(size: 52, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                }
            }
            .frame(width: size * 0.56, height: size * 0.56)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.black.opacity(0.6), lineWidth: 3)
            }

            // Tâm trục đĩa
            Circle()
                .fill(OnyeDesign.canvas(for: scheme))
                .frame(width: 24, height: 24)
                .overlay {
                    Circle().stroke(Color.white.opacity(0.3), lineWidth: 1.5)
                }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(angle))
    }

    private var glowOverlayBox: some View {
        VStack(spacing: 10) {
            if lyrics.trackID == library.current?.id, !lyrics.lines.isEmpty {
                if let active = activeLyricLine {
                    Text(active.text)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: accent.opacity(0.95), radius: 12)
                        .shadow(color: .white.opacity(0.75), radius: 4)
                    if let nextIdx = lyrics.lines.firstIndex(where: { $0.id == active.id }).map({ $0 + 1 }),
                       lyrics.lines.indices.contains(nextIdx) {
                        Text(lyrics.lines[nextIdx].text)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                } else {
                    Text(lyrics.lines.first?.text ?? "")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                }
            } else {
                Text("Chưa có lời bài hát")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Button("Tìm / Nhập lời") { onOpenLyricsEditor() }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: accent)
    }

    private func curvedArcSeekBar(width: CGFloat) -> some View {
        let start = CGPoint(x: 24, y: 12)
        let end = CGPoint(x: max(60, width - 24), y: 12)
        let control = CGPoint(x: (start.x + end.x) / 2, y: 50)
        let thumb = ArcSeekGeometry.point(t: activeProgress, start: start, control: control, end: end)

        return ZStack {
            // Đường cung nền
            Path { path in
                path.move(to: start)
                path.addQuadCurve(to: end, control: control)
            }
            .stroke(Color.primary.opacity(scheme == .dark ? 0.22 : 0.16), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            // Đường cung đã phát
            Path { path in
                path.move(to: start)
                path.addQuadCurve(to: end, control: control)
            }
            .trim(from: 0, to: activeProgress)
            .stroke(
                LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .leading, endPoint: .trailing),
                style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
            )
            .shadow(color: accent.opacity(0.65), radius: 6)

            // Chấm sáng trượt dọc cung tròn
            Circle()
                .fill(.white)
                .frame(width: isScrubbing ? 18 : 13, height: isScrubbing ? 18 : 13)
                .shadow(color: accent, radius: 8)
                .position(thumb)

            // 2 mốc thời gian nghiêng nhẹ hai bên
            HStack {
                Text(onyeTimeText(displayedTime))
                    .rotationEffect(.degrees(8))
                Spacer()
                Text(onyeTimeText(library.duration))
                    .rotationEffect(.degrees(-8))
            }
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .offset(y: 18)
        }
        .frame(width: width, height: 54)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard library.duration > 0, let currentID = library.current?.id else { return }
                    if !isScrubbing {
                        isScrubbing = true
                        scrubTrackID = currentID
                    }
                    guard scrubTrackID == currentID else { return }
                    scrubProgress = ArcSeekGeometry.progress(for: value.location.x, startX: start.x, endX: end.x)
                }
                .onEnded { value in
                    let expectedID = scrubTrackID
                    isScrubbing = false
                    scrubTrackID = nil
                    guard expectedID == library.current?.id, library.duration > 0 else { return }
                    let p = ArcSeekGeometry.progress(for: value.location.x, startX: start.x, endX: end.x)
                    library.seek(to: p * library.duration)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Thanh tua cung tròn")
        .accessibilityValue("\(onyeTimeText(displayedTime)) trên \(onyeTimeText(library.duration))")
        .accessibilityAdjustableAction { direction in
            guard library.duration > 0 else { return }
            let delta = Double(library.jumpSeconds)
            let next = direction == .increment ? min(library.duration, library.position + delta) : max(0, library.position - delta)
            library.seek(to: next)
        }
    }

    private var leftIconColumn: some View {
        VStack(spacing: 14) {
            columnIcon(systemName: showGlowOverlay ? "quote.bubble.fill" : "quote.bubble", active: showGlowOverlay, label: "Bật hoặc tắt lời Glow") {
                showGlowOverlay.toggle()
            }
            columnIcon(systemName: "list.bullet", active: false, label: "Hàng chờ") {
                onOpenQueue()
            }
            columnIcon(systemName: "shuffle", active: library.shuffle, label: library.shuffle ? "Phát ngẫu nhiên: đang bật" : "Phát ngẫu nhiên: đang tắt") {
                library.toggleShuffle()
            }
            columnIcon(
                systemName: library.repeatMode == 2 ? "repeat.1" : "repeat",
                active: library.repeatMode != 0,
                label: library.repeatMode == 0 ? "Lặp: tắt" : library.repeatMode == 1 ? "Lặp danh sách" : "Lặp một bài"
            ) {
                library.cycleRepeat()
            }
        }
        .padding(.vertical, 10)
        .liquidGlass(in: Capsule(), tint: accent, elevation: 6)
    }

    private func columnIcon(systemName: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(active ? accent : Color.primary.opacity(0.75))
                .frame(width: 40, height: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var centerControlColumn: some View {
        let isFav = library.current.map { library.isFavorite($0) } ?? false
        let favDisabled = library.current?.serverFavoriteKey.map { library.updatingServerFavorites.contains($0) } ?? false

        return VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text(library.current.map { library.displayArtist($0) } ?? "Onye iOS")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text((library.current.map { library.displayTitle($0) } ?? "CHƯA CÓ BÀI HÁT").uppercased())
                    .font(.headline.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }

            // Viên kính nhỏ gồm Tim (♡) & Tai nghe (Audio Lab)
            HStack(spacing: 16) {
                Button {
                    if let track = library.current { library.toggleFavorite(track) }
                } label: {
                    Image(systemName: isFav ? "heart.fill" : "heart")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isFav ? .pink : .primary)
                        .frame(width: 44, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(favDisabled || library.current == nil)
                .accessibilityLabel(isFav ? "Bỏ yêu thích" : "Yêu thích")

                Divider().frame(height: 18)

                Button {
                    onOpenAudioLab()
                } label: {
                    Image(systemName: "headphones")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 44, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mở Audio Lab Equalizer")
            }
            .padding(.horizontal, 12)
            .liquidGlass(in: Capsule(), tint: accent, elevation: 6)

            // Cụm nút điều khiển kính bo tròn với Play/Pause hình squircle nổi bật
            HStack(spacing: 14) {
                Button { library.previous() } label: {
                    Image(systemName: "backward.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Bài trước")

                Button { library.toggle() } label: {
                    Image(systemName: library.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 62, height: 62)
                        .background(
                            LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                        )
                        .shadow(color: accent.opacity(0.55), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(library.isPlaying ? "Tạm dừng" : "Phát")

                Button { library.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Bài tiếp theo")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous), tint: accent, elevation: 8)
        }
    }

    private var verticalVolumeColumn: some View {
        let ratio = CGFloat(min(100, max(0, library.playerVolumePercent))) / 100.0
        return VStack(spacing: 8) {
            Button {
                library.setPlayerVolume(min(100, library.playerVolumePercent + 10))
            } label: {
                Image(systemName: "plus")
                    .font(.caption.bold())
                    .frame(width: 36, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tăng âm lượng player")

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.primary.opacity(scheme == .dark ? 0.16 : 0.12))
                        .frame(width: 8)
                    Capsule()
                        .fill(
                            LinearGradient(colors: [OnyeDesign.mochyPink, accent], startPoint: .bottom, endPoint: .top)
                        )
                        .frame(width: 8, height: h * ratio)
                        .shadow(color: accent.opacity(0.8), radius: 6)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let normalized = 1.0 - min(1, max(0, value.location.y / h))
                            library.setPlayerVolume(Int(round(normalized * 100)))
                        }
                )
            }
            .frame(height: 112)

            Button {
                library.setPlayerVolume(max(0, library.playerVolumePercent - 10))
            } label: {
                Image(systemName: "minus")
                    .font(.caption.bold())
                    .frame(width: 36, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Giảm âm lượng player")
        }
        .padding(.vertical, 10)
        .liquidGlass(in: Capsule(), tint: accent, elevation: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Thanh âm lượng dọc \(library.playerVolumePercent)%")
    }
}
