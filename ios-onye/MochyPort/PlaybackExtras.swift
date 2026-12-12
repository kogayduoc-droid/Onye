import SwiftUI
import AVKit

enum PlaybackSpeed {
    static let supported: [Float] = [0.75, 1, 1.25, 1.5, 2]
    static func valid(_ value: Float) -> Bool { value.isFinite && supported.contains(value) }
}

struct AirPlayPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.tintColor = .secondaryLabel
        view.activeTintColor = .systemPurple
        view.accessibilityLabel = "Chọn thiết bị AirPlay"
        return view
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) { }
}

struct TrackInfoView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var audioDetails: LocalAudioDetails?
    @State private var detailsTrackID: String?
    @State private var loadingDetails = false
    @State private var detailsUnavailable = false
    var body: some View {
        NavigationStack {
            List {
                if let track = library.current {
                    Section("Bài hát") {
                        LabeledContent("Tên", value: library.displayTitle(track))
                        LabeledContent("Nghệ sĩ", value: library.displayArtist(track))
                        LabeledContent("Album", value: library.displayAlbum(track))
                        if let artist = library.effectiveAlbumArtist(track) { LabeledContent("Nghệ sĩ album", value: artist) }
                        if let genre = library.effectiveGenre(track) { LabeledContent("Thể loại", value: genre) }
                        if let number = library.effectiveDiscNumber(track) { LabeledContent("Đĩa", value: String(number)) }
                        if let number = library.effectiveTrackNumber(track) { LabeledContent("Số bài", value: String(number)) }
                        LabeledContent("Nguồn", value: track.stableID == nil ? "Tệp trên thiết bị" : "Máy chủ nhạc")
                    }
                    if track.stableID != nil, let details = library.metadata[track.id]?.serverTechnical {
                        ServerTechnicalSection(technical: details)
                    }
                    if track.stableID?.hasPrefix("subsonic:") == true {
                        if let gain = library.metadata[track.id]?.serverReplayGain, gain.hasAny { ServerReplayGainSection(gain: gain) }
                        Section("Áp dụng ReplayGain máy chủ") {
                            LabeledContent("Tùy chọn máy chủ", value: library.useServerReplayGain ? "Bật thử nghiệm" : "Tắt")
                            LabeledContent("Chế độ", value: library.replayGainMode.label)
                            LabeledContent("Hệ số hiện tại", value: String(format: "%.3f×", library.currentReplayGainMultiplier))
                            Text("Gain áp dụng được chụp khi mở bài hoặc đổi tùy chọn máy chủ, không tự cập nhật giữa bài. Hệ số không bao gồm âm lượng player và fade.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if track.stableID == nil {
                        Section("Tệp cục bộ") {
                            if let timestamp = library.localLastListens[track.id] {
                                LabeledContent("Ghi lượt nghe gần nhất", value: Date(timeIntervalSince1970: timestamp).formatted(date: .abbreviated, time: .shortened))
                            }
                            LabeledContent("Định dạng", value: track.url.pathExtension.uppercased())
                            if let size = try? track.url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                                LabeledContent("Dung lượng", value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                            }
                        }
                        Section("ReplayGain · thử nghiệm") {
                            let values = library.effectiveReplayGain(track)
                            LabeledContent("Chế độ", value: library.replayGainMode.label)
                            if let gain = values.trackGain { LabeledContent("Gain bài", value: String(format: "%+.2f dB", gain)) }
                            if let peak = values.trackPeak { LabeledContent("Peak bài", value: String(format: "%.4f", peak)) }
                            if let gain = values.albumGain { LabeledContent("Gain album", value: String(format: "%+.2f dB", gain)) }
                            if let peak = values.albumPeak { LabeledContent("Peak album", value: String(format: "%.4f", peak)) }
                            LabeledContent("Hệ số giảm âm", value: String(format: "%.3f×", library.currentReplayGainMultiplier))
                            Text("Đây là giá trị được chụp khi mở bài hoặc tiếp tục sau tạm dừng; metadata/tùy chỉnh mới không tự đổi âm lượng giữa bài. Hệ số chưa bao gồm âm lượng player và fade; không xác nhận đã chống clipping.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Section("Thông số âm thanh") {
                            if loadingDetails || detailsTrackID != track.id {
                                ProgressView("Đang đọc thông số…")
                            } else if let details = audioDetails {
                                if let codec = details.codec, !codec.isEmpty { LabeledContent("Codec (FourCC)", value: codec) }
                                if let rate = details.sampleRate { LabeledContent("Tần số lấy mẫu", value: String(format: "%.0f Hz", rate)) }
                                if let channels = details.channels { LabeledContent("Số kênh", value: String(channels)) }
                                if let bits = details.pcmBitDepth { LabeledContent("Độ sâu PCM", value: "\(bits) bit") }
                                if let bitrate = details.estimatedBitRate { LabeledContent("Bitrate ước lượng", value: String(format: "%.0f kb/s", bitrate / 1000)) }
                                LabeledContent("Số luồng âm thanh", value: String(details.audioTrackCount))
                                if details.formatCount > 1 { Text("Chỉ hiển thị mô tả định dạng đầu tiên trong luồng âm thanh đầu tiên.").font(.footnote).foregroundStyle(.secondary) }
                            } else if detailsUnavailable {
                                Text("Không đọc được thông số âm thanh từ tệp này.").foregroundStyle(.secondary)
                            }
                            Text("Thông số do hệ thống cung cấp có thể thiếu hoặc chỉ là ước lượng; không xác nhận chất lượng hay khả năng phát toàn bộ tệp.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } else { Text("Chưa có bài đang phát.").foregroundStyle(.secondary) }
            }
            .task(id: library.current?.id) {
                audioDetails = nil
                detailsTrackID = nil
                detailsUnavailable = false
                guard let track = library.current, track.stableID == nil, track.url.isFileURL else { loadingDetails = false; return }
                loadingDetails = true
                let details = try? await LocalAudioDetailsReader.read(track.url)
                guard !Task.isCancelled, library.current?.id == track.id else { return }
                audioDetails = details
                detailsTrackID = track.id
                detailsUnavailable = details == nil
                loadingDetails = false
            }
            .navigationTitle("Thông tin bài")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
