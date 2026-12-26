// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct FloatingMiniPlayer: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accent: Color
    let onOpenPlayer: () -> Void

    @State private var dragOffset: CGFloat = 0

    private var progress: Double {
        guard library.duration.isFinite, library.duration > 0, library.position.isFinite else { return 0 }
        return min(1, max(0, library.position / library.duration))
    }

    var body: some View {
        if let track = library.current {
            ZStack(alignment: .bottom) {
                HStack(spacing: 12) {
                    // Khu vực bìa + tên bài hỗ trợ chạm mở player và vuốt ngang chuyển bài.
                    HStack(spacing: 12) {
                        CoverThumbnail(image: library.artwork(for: track.id), size: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .shadow(color: Color.black.opacity(0.24), radius: 4, y: 2)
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
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                    .offset(x: reduceMotion ? 0 : dragOffset * 0.35)
                    .onTapGesture {
                        onOpenPlayer()
                    }
                    .gesture(
                        DragGesture(minimumDistance: 18)
                            .onChanged { value in
                                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                                dragOffset = max(-70, min(70, value.translation.width))
                            }
                            .onEnded { value in
                                let dx = value.translation.width
                                let dy = value.translation.height
                                withAnimation(reduceMotion ? nil : OnyeDesign.spring) {
                                    dragOffset = 0
                                }
                                guard abs(dx) > abs(dy), abs(dx) > 48 else { return }
                                if dx < 0 { library.next() } else { library.previous() }
                            }
                    )

                    HStack(spacing: 2) {
                        Button {
                            library.toggle()
                        } label: {
                            Image(systemName: library.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.primary)
                        .accessibilityLabel(library.isPlaying ? "Tạm dừng" : "Phát")

                        Button {
                            library.next()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.primary)
                        .accessibilityLabel("Bài tiếp theo")
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 8)
                .frame(height: 60)

                // Thanh tiến độ siêu mảnh dọc mép dưới viên thuốc
                GeometryReader { geo in
                    let inset: CGFloat = 24
                    let width = max(0, geo.size.width - inset * 2)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(scheme == .dark ? 0.14 : 0.10))
                            .frame(width: width, height: 2.5)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [accent, OnyeDesign.mochyPink],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: width * progress, height: 2.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(height: 3)
                .padding(.bottom, 3)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: 520)
            .frame(height: 60)
            .liquidGlass(in: Capsule(), tint: accent, elevation: 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Trình phát thu nhỏ")
        }
    }
}
