import Foundation

enum OpenAudioPolicy {
    static let supportedExtensions: Set<String> = ["mp3", "m4a", "m4b", "mp4", "aac", "wav", "aif", "aiff", "flac", "caf", "alac"]
    static func accepts(_ url: URL) -> Bool {
        url.isFileURL && (url.host == nil || url.host == "" || url.host == "localhost") &&
        url.query == nil && url.fragment == nil && supportedExtensions.contains(url.pathExtension.lowercased())
    }
}
