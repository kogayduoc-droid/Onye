import Foundation
import AVFoundation
import AudioToolbox
import CoreMedia

struct LocalAudioDetails {
    let codec: String?
    let sampleRate: Double?
    let channels: UInt32?
    let pcmBitDepth: UInt32?
    let estimatedBitRate: Double?
    let audioTrackCount: Int
    let formatCount: Int
}

enum LocalAudioDetailsReader {
    static func fourCC(_ code: UInt32) -> String {
        let bytes = [UInt8((code >> 24) & 255), UInt8((code >> 16) & 255), UInt8((code >> 8) & 255), UInt8(code & 255)]
        guard bytes.allSatisfy({ (32...126).contains($0) }), let text = String(bytes: bytes, encoding: .ascii) else {
            return String(format: "0x%08X", code)
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
    static func positive(_ value: Double, maximum: Double) -> Double? {
        value.isFinite && value > 0 && value <= maximum ? value : nil
    }
    static func read(_ url: URL) async throws -> LocalAudioDetails? {
        // Chỉ đọc tệp trên thiết bị, không mở URL máy chủ có thể chứa token.
        guard url.isFileURL else { return nil }
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        try Task.checkCancellation()
        guard let track = tracks.first else { return nil }
        let formats = try await track.load(.formatDescriptions)
        try Task.checkCancellation()
        let bitRate = (try? await track.load(.estimatedDataRate)).flatMap { positive(Double($0), maximum: 1_000_000_000) }
        try Task.checkCancellation()
        let description = formats.first.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }
        let rate = description.flatMap { positive($0.mSampleRate, maximum: 1_000_000) }
        let channels = description.flatMap { (1...256).contains($0.mChannelsPerFrame) ? $0.mChannelsPerFrame : nil }
        let bits = description.flatMap { $0.mFormatID == kAudioFormatLinearPCM && (1...128).contains($0.mBitsPerChannel) ? $0.mBitsPerChannel : nil }
        let codec = description.map { fourCC($0.mFormatID) }
        return LocalAudioDetails(codec: codec, sampleRate: rate, channels: channels, pcmBitDepth: bits,
                                 estimatedBitRate: bitRate, audioTrackCount: tracks.count, formatCount: formats.count)
    }
}
