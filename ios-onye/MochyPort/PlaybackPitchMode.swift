import AVFoundation

enum PlaybackPitchMode: String, CaseIterable, Identifiable {
    case system, music, voice, varispeed
    var id: String { rawValue }
    static func fromStored(_ raw: String?) -> PlaybackPitchMode { raw.flatMap(Self.init(rawValue:)) ?? .system }
    var label: String {
        switch self {
        case .system: return "Mặc định iOS"
        case .music: return "Giữ cao độ · nhạc"
        case .voice: return "Giữ cao độ · giọng nói"
        case .varispeed: return "Cao độ đổi theo tốc độ"
        }
    }
    /// nil nghĩa là dùng thuật toán ban đầu của AVPlayerItem, không tự đoán mặc định của iOS.
    var algorithm: AVAudioTimePitchAlgorithm? {
        switch self {
        case .system: return nil
        case .music: return .spectral
        case .voice: return .timeDomain
        case .varispeed: return .varispeed
        }
    }
}
