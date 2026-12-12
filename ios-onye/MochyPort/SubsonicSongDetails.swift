import Foundation
import SwiftUI

/// Thông số do máy chủ mô tả cho tệp gốc, không phải phép đo luồng đang phát.
struct SubsonicSongTechnical: Decodable {
    let duration: Int?
    let bitrate: Int?
    let bitDepth: Int?
    let sampleRate: Int?
    let channels: Int?
    let size: Int64?
    let track: Int?
    let disc: Int?
    let year: Int?
    let contentType: String?

    enum CodingKeys: String, CodingKey { case duration, bitRate, bitDepth, samplingRate, channelCount, size, track, discNumber, year, contentType }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys, range: ClosedRange<Int64>) -> Int64? {
            let value: Int64?
            if let number = try? c.decode(Int64.self, forKey: key) { value = number }
            else if let text = try? c.decode(String.self, forKey: key), text.utf8.count <= 20 { value = Int64(text) }
            else { value = nil }
            return value.flatMap { range.contains($0) ? $0 : nil }
        }
        duration = number(.duration, range: 1...604_800).map { Int($0) }
        bitrate = number(.bitRate, range: 1...10_000_000).map { Int($0) }
        bitDepth = number(.bitDepth, range: 1...128).map { Int($0) }
        sampleRate = number(.samplingRate, range: 1...10_000_000).map { Int($0) }
        channels = number(.channelCount, range: 1...128).map { Int($0) }
        size = number(.size, range: 0...10_000_000_000_000)
        track = number(.track, range: 1...9_999).map { Int($0) }
        disc = number(.discNumber, range: 1...9_999).map { Int($0) }
        year = number(.year, range: 1...9_999).map { Int($0) }
        if let value = try? c.decode(String.self, forKey: .contentType), value.utf8.count <= 200,
           !value.isEmpty, !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            contentType = value
        } else { contentType = nil }
    }
    var hasAny: Bool {
        duration != nil || bitrate != nil || bitDepth != nil || sampleRate != nil || channels != nil || size != nil || track != nil || disc != nil || year != nil || contentType != nil
    }
    static func durationLabel(_ seconds: Int) -> String {
        let hours = seconds / 3_600, minutes = (seconds % 3_600) / 60, rest = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

struct ServerTechnicalSection: View {
    let technical: SubsonicSongTechnical
    var body: some View {
        Section("Máy chủ báo về tệp nguồn") {
            if let value = technical.duration { LabeledContent("Thời lượng", value: SubsonicSongTechnical.durationLabel(value)) }
            if let value = technical.contentType { LabeledContent("MIME", value: value) }
            if let value = technical.size { LabeledContent("Dung lượng", value: ByteCountFormatter.string(fromByteCount: value, countStyle: .file)) }
            if let value = technical.bitrate { LabeledContent("Bitrate", value: "\(value) kb/s") }
            if let value = technical.sampleRate { LabeledContent("Tần số lấy mẫu", value: "\(value) Hz") }
            if let value = technical.bitDepth { LabeledContent("Độ sâu bit", value: "\(value) bit") }
            if let value = technical.channels { LabeledContent("Số kênh", value: String(value)) }
            if let value = technical.track { LabeledContent("Số bài", value: String(value)) }
            if let value = technical.disc { LabeledContent("Đĩa", value: String(value)) }
            if let value = technical.year { LabeledContent("Năm", value: String(value)) }
            if !technical.hasAny { Text("Máy chủ không cung cấp thông số phù hợp.").foregroundStyle(.secondary) }
            Text("Đây là thông tin do máy chủ khai báo, có thể thiếu hoặc không đúng. Luồng phát/tệp tải có thể được chuyển mã nên thông số thực tế khác; không xác nhận chất lượng.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct ServerReplayGainSection: View {
    let gain: SubsonicReplayGain
    var body: some View {
        Section("ReplayGain máy chủ báo") {
            if let value = gain.trackGain { LabeledContent("Gain bài", value: String(format: "%+.2f dB", value)) }
            if let value = gain.albumGain { LabeledContent("Gain album", value: String(format: "%+.2f dB", value)) }
            if let value = gain.trackPeak { LabeledContent("Peak bài", value: String(format: "%.4f", value)) }
            if let value = gain.albumPeak { LabeledContent("Peak album", value: String(format: "%.4f", value)) }
            if let value = gain.baseGain { LabeledContent("Base gain", value: String(format: "%+.2f dB", value)) }
            if let value = gain.fallbackGain { LabeledContent("Fallback gain", value: String(format: "%+.2f dB", value)) }
            Text("Base gain và fallback gain chỉ hiển thị, không được áp dụng. Gain/peak chỉ áp dụng nếu bật riêng tính năng máy chủ và chọn chế độ ReplayGain; có thể bị giảm âm hai lần nếu máy chủ đã xử lý.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct SubsonicSongDetailsView: View {
    @Environment(\.dismiss) private var dismiss
    let song: SubsonicSong
    var body: some View {
        NavigationStack {
            List {
                Section("Bài hát") {
                    LabeledContent("Tên", value: String(song.title.prefix(300)))
                    LabeledContent("Nghệ sĩ", value: String((song.artist ?? "Không rõ").prefix(300)))
                    LabeledContent("Album", value: String((song.album ?? "Không rõ").prefix(300)))
                }
                ServerTechnicalSection(technical: song.technical)
                if let gain = song.serverReplayGain, gain.hasAny { ServerReplayGainSection(gain: gain) }
            }
            .navigationTitle("Thông tin máy chủ")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
