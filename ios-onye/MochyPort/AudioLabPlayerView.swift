// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct AudioLabPlayerView: View {
    @EnvironmentObject private var library: LocalLibrary
    @EnvironmentObject private var audioLab: AudioLabController
    @Environment(\.colorScheme) private var scheme

    let accent: Color
    let onOpenPlayerVolume: () -> Void

    private var isLocalTrack: Bool {
        library.current?.url.isFileURL ?? true
    }

    private var eqGradient: LinearGradient {
        LinearGradient(
            colors: [.teal, .yellow, .orange],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                // Header trạng thái DSP
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Equalizer & Audio Lab")
                            .font(.headline.bold())
                        Text(isLocalTrack
                             ? "DSP thời gian thực đang gắn cho nhạc cục bộ"
                             : "Stream máy chủ phát trực tiếp qua AVPlayer (DSP chỉ áp cho tệp cục bộ)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { audioLab.settings.enabled },
                        set: { audioLab.setEnabled($0) }
                    ))
                    .labelsHidden()
                    .tint(accent)
                    .accessibilityLabel("Bật hoặc tắt Audio Lab")
                }
                .padding(14)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: accent, elevation: 6)

                // Bảng Equalizer 5 cần dọc (+4dB đến -4dB)
                VStack(spacing: 12) {
                    HStack {
                        Text("+4 dB").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        Text("0 dB").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        Text("-4 dB").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }

                    HStack(spacing: 12) {
                        ForEach(AudioLabBand.standard) { band in
                            verticalBandSlider(band: band)
                        }
                    }
                    .frame(height: 210)
                    .opacity(audioLab.settings.enabled ? 1.0 : 0.45)
                    .allowsHitTesting(audioLab.settings.enabled)
                }
                .padding(16)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: accent, elevation: 8)

                // 3 nút hiệu ứng: 3D Room, 8D Audio, Crossmix
                HStack(spacing: 10) {
                    effectButton(title: "3D Room", icon: "cube.transparent", active: audioLab.settings.room3D) {
                        audioLab.toggleRoom3D()
                    }
                    effectButton(title: "8D Audio", icon: "dot.radiowaves.left.and.right", active: audioLab.settings.audio8D) {
                        audioLab.toggleAudio8D()
                    }
                    effectButton(title: "Crossmix", icon: "waveform.path.ecg", active: audioLab.settings.crossmix) {
                        audioLab.toggleCrossmix()
                    }
                }
                .disabled(!audioLab.settings.enabled)
                .opacity(audioLab.settings.enabled ? 1.0 : 0.5)

                // Danh sách preset
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Preset âm thanh")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button("Đặt lại") { audioLab.reset() }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AudioLabPreset.allCases) { preset in
                                let selected = audioLab.settings.preset == preset
                                Button {
                                    audioLab.selectPreset(preset)
                                } label: {
                                    Text(preset.title)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .foregroundStyle(selected ? .white : .primary)
                                        .background {
                                            if selected {
                                                Capsule().fill(LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .leading, endPoint: .trailing))
                                            } else {
                                                Capsule().fill(.ultraThinMaterial)
                                            }
                                        }
                                        .overlay {
                                            Capsule().strokeBorder(Color.white.opacity(selected ? 0.35 : 0.16), lineWidth: 0.8)
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: accent, elevation: 6)

                // Thanh âm lượng nhanh + điều khiển phát gọn
                HStack(spacing: 14) {
                    Button {
                        onOpenPlayerVolume()
                    } label: {
                        Label("Âm lượng \(library.playerVolumePercent)%", systemImage: "speaker.wave.2.fill")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlass(in: Capsule(), elevation: 4)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button { library.previous() } label: {
                        Image(systemName: "backward.fill").frame(width: 36, height: 36)
                    }
                    Button { library.toggle() } label: {
                        Image(systemName: library.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3.bold())
                            .frame(width: 44, height: 44)
                            .background(accent.opacity(0.24), in: Circle())
                    }
                    Button { library.next() } label: {
                        Image(systemName: "forward.fill").frame(width: 36, height: 36)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }

    private func verticalBandSlider(band: AudioLabBand) -> some View {
        let gain = audioLab.settings.normalizedGains[band.index]
        let normalized = (gain - AudioLabSettings.minGainDB) / (AudioLabSettings.maxGainDB - AudioLabSettings.minGainDB)

        return VStack(spacing: 8) {
            Text(String(format: "%+.1f", gain))
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(abs(gain) > 0.05 ? accent : .secondary)

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                let thumbY = h * CGFloat(1.0 - normalized)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.primary.opacity(scheme == .dark ? 0.14 : 0.10))
                        .frame(width: 10)
                    Capsule()
                        .fill(eqGradient)
                        .frame(width: 10, height: max(8, h * CGFloat(normalized)))
                        .shadow(color: Color.teal.opacity(0.45), radius: 6)

                    Circle()
                        .fill(.white)
                        .frame(width: 20, height: 20)
                        .shadow(color: accent.opacity(0.85), radius: 8)
                        .position(x: geo.size.width / 2, y: min(h - 10, max(10, thumbY)))
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = 1.0 - min(1.0, max(0.0, Double(value.location.y / h)))
                            let db = AudioLabSettings.minGainDB + ratio * (AudioLabSettings.maxGainDB - AudioLabSettings.minGainDB)
                            let snapped = (db * 5.0).rounded() / 5.0
                            audioLab.setBandGain(index: band.index, gainDB: snapped)
                        }
                )
            }

            Text(band.label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dải \(band.label)")
        .accessibilityValue(String(format: "%+.1f dB", gain))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.5 : -0.5
            audioLab.setBandGain(index: band.index, gainDB: gain + step)
        }
    }

    private func effectButton(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.headline)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? .white : .primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [accent, OnyeDesign.mochyPink], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: accent.opacity(0.5), radius: 10, y: 4)
                }
            }
            .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: active ? accent : .clear, elevation: 6)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}
