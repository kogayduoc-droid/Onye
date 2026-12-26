// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct CinematicPlayerView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accent: Color
    let lyrics: SavedLyricsSnapshot
    let onOpenQueue: () -> Void
    let onOpenLyricsEditor: () -> Void

    @State private var lyricsExpanded = false
    @State private var dragX: CGFloat = 0
    @State private var isScrubbing = false
    @State private var scrubTrackID: String?
    @State private var scrubPosition: Double = 0

    private var currentQueueIndex: Int? {
        guard let id = library.current?.id else { return nil }
        return library.queue.firstIndex(where: { $0.id == id })
    }

    private var previousTrack: Track? {
        guard let idx = currentQueueIndex, !library.queue.isEmpty else { return nil }
        if idx > 0 { return library.queue[idx - 1] }
        return library.queue.count > 1 ? library.queue.last : nil
    }

    private var nextTrack: Track? {
        guard let idx = currentQueueIndex, !library.queue.isEmpty else { return nil }
        if idx + 1 < library.queue.count { return library.queue[idx + 1] }
        return library.queue.count > 1 ? library.queue.first : nil
    }

    private var activeLyricIndex: Int? {
        guard lyrics.trackID == library.current?.id, lyrics.isTimed else { return nil }
        guard let id = LRCParser.activeLineID(lyrics.lines, position: library.position + lyrics.timingOffset) else { return nil }
        return lyrics.lines.firstIndex(where: { $0.id == id })
    }

    var body: some View {
        VStack(spacing: 14) {
            if !lyricsExpanded {
                squareArtworkCarousel
                    .frame(height: 280)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            // Tiêu đề + Nghệ sĩ + Badge + Yêu thích
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(library.current.map { library.displayTitle($0) } ?? "Chưa có bài hát")
                        .font(.title3.bold())
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(library.current.map { library.displayArtist($0) } ?? "Onye iOS")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if let current = library.current,
                           let badge = AudioFormatBadge.label(for: current, metadata: library.metadata[current.id]) {
                            Text(badge)
                                .font(.caption2.weight(.heavy))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accent.opacity(0.20), in: Capsule())
                                .foregroundStyle(accent)
                        }
                    }
                }
                Spacer()
                let isFav = library.current.map { library.isFavorite($0) } ?? false
                Button {
                    if let track = library.current { library.toggleFavorite(track) }
                } label: {
                    Image(systemName: isFav ? "heart.fill" : "heart")
                        .font(.title3)
                        .foregroundStyle(isFav ? .pink : .primary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(library.current == nil)
                .accessibilityLabel(isFav ? "Bỏ yêu thích" : "Yêu thích")
            }
            .padding(.horizontal, 22)

            // Khung lời đồng bộ 2 dòng (chạm để mở rộng toàn bộ ngay tại chỗ)
            inlineLyricsCard
                .padding(.horizontal, 20)

            // Thanh tua + điều khiển phát
            VStack(spacing: 10) {
                VStack(spacing: 3) {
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
                                if expected == library.current?.id { library.seek(to: scrubPosition) }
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

                HStack(spacing: 26) {
                    Button { library.toggleShuffle() } label: {
                        Image(systemName: "shuffle").foregroundStyle(library.shuffle ? accent : .secondary).frame(width: 36, height: 36)
                    }
                    Button { library.previous() } label: {
                        Image(systemName: "backward.fill").font(.title2).frame(width: 44, height: 44)
                    }
                    Button { library.toggle() } label: {
                        Image(systemName: library.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 32, weight: .bold))
                            .frame(width: 58, height: 58)
                    }
                    Button { library.next() } label: {
                        Image(systemName: "forward.fill").font(.title2).frame(width: 44, height: 44)
                    }
                    Button { library.cycleRepeat() } label: {
                        Image(systemName: library.repeatMode == 2 ? "repeat.1" : "repeat")
                            .foregroundStyle(library.repeatMode == 0 ? .secondary : accent)
                            .frame(width: 36, height: 36)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
            }
            .padding(.horizontal, 22)

            // Đáy màn hình gồm 2 viên thuốc: Lời bài hát & Danh sách phát ^
            HStack(spacing: 12) {
                Button {
                    withAnimation(reduceMotion ? nil : OnyeDesign.spring) {
                        lyricsExpanded.toggle()
                    }
                } label: {
                    Label(lyricsExpanded ? "Thu gọn lời" : "Lời bài hát", systemImage: "quote.bubble")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .liquidGlass(in: Capsule(), tint: lyricsExpanded ? accent : .clear, elevation: 6)
                }
                .buttonStyle(.plain)

                Button {
                    onOpenQueue()
                } label: {
                    HStack(spacing: 6) {
                        Text("Danh sách phát")
                        Image(systemName: "chevron.up")
                            .font(.caption.bold())
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .liquidGlass(in: Capsule(), tint: accent, elevation: 6)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .onChange(of: library.current?.id) { _ in
            isScrubbing = false
            scrubTrackID = nil
        }
    }

    /// Băng chuyền ảnh bìa chuẩn vuông: trung tâm 268x268, 2 bìa kề 264x264 ló tự nhiên ra hai mép màn hình (không bóp dẹt).
    private var squareArtworkCarousel: some View {
        GeometryReader { geo in
            let centerX = geo.size.width / 2
            let centerY = geo.size.height / 2
            let sideSpacing: CGFloat = 268 + 18

            ZStack {
                if let prev = previousTrack {
                    artworkSquare(track: prev, size: 264, cornerRadius: 24)
                        .opacity(0.65)
                        .blur(radius: 1.2)
                        .position(x: centerX - sideSpacing + dragX, y: centerY)
                        .onTapGesture { library.previous() }
                        .accessibilityLabel("Bài trước: \(library.displayTitle(prev))")
                }

                if let next = nextTrack {
                    artworkSquare(track: next, size: 264, cornerRadius: 24)
                        .opacity(0.65)
                        .blur(radius: 1.2)
                        .position(x: centerX + sideSpacing + dragX, y: centerY)
                        .onTapGesture { library.next() }
                        .accessibilityLabel("Bài tiếp: \(library.displayTitle(next))")
                }

                artworkSquare(track: library.current, size: 268, cornerRadius: 26)
                    .shadow(color: accent.opacity(0.40), radius: 20, y: 10)
                    .position(x: centerX + dragX, y: centerY)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        dragX = max(-140, min(140, value.translation.width))
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        withAnimation(reduceMotion ? nil : OnyeDesign.spring) {
                            dragX = 0
                        }
                        guard abs(dx) > 56 else { return }
                        if dx < 0 { library.next() } else { library.previous() }
                    }
            )
        }
    }

    private func artworkSquare(track: Track?, size: CGFloat, cornerRadius: CGFloat) -> some View {
        Group {
            if let track = track, let image = library.artwork(for: track.id) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Image(systemName: "music.note")
                            .font(.system(size: 64, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.82))
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onAppear {
            if let track = track { library.ensureLocalArtwork(for: track) }
        }
    }

    private var inlineLyricsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if lyrics.trackID != library.current?.id || lyrics.lines.isEmpty {
                HStack {
                    Text("Chưa có lời bài hát")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Thêm lời") { onOpenLyricsEditor() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                }
            } else if lyricsExpanded {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(lyrics.lines) { line in
                                let isActive = lyrics.isTimed && activeLyricIndex.map { lyrics.lines[$0].id == line.id } == true
                                Button {
                                    guard lyrics.isTimed,
                                          let target = SavedLyricsLoader.clampedSeekTarget(lineTime: line.time, offset: lyrics.timingOffset, duration: library.duration) else { return }
                                    library.seek(to: target)
                                } label: {
                                    Text(line.text)
                                        .font(isActive ? .headline.weight(.heavy) : .subheadline.weight(.medium))
                                        .foregroundStyle(isActive || !lyrics.isTimed ? Color.primary : Color.secondary.opacity(0.6))
                                        .shadow(color: isActive ? accent.opacity(0.75) : .clear, radius: 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .id(line.id)
                            }
                        }
                    }
                    .onChange(of: activeLyricIndex) { idx in
                        guard let idx = idx, lyrics.lines.indices.contains(idx) else { return }
                        let id = lyrics.lines[idx].id
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                let currentIdx = activeLyricIndex ?? 0
                let currentLine = lyrics.lines.indices.contains(currentIdx) ? lyrics.lines[currentIdx].text : ""
                let nextLine = lyrics.lines.indices.contains(currentIdx + 1) ? lyrics.lines[currentIdx + 1].text : nil
                VStack(alignment: .leading, spacing: 4) {
                    Text(currentLine)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(scheme == .dark ? .white : .primary)
                        .shadow(color: accent.opacity(0.75), radius: 8)
                        .lineLimit(1)
                    if let nextLine = nextLine {
                        Text(nextLine)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : OnyeDesign.spring) {
                        lyricsExpanded = true
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: lyricsExpanded ? .infinity : nil)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: accent, elevation: 6)
    }
}
