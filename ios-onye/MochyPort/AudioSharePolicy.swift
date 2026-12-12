import Foundation

/// Chỉ chia sẻ tệp thường do Onye quản lý; không xuất URL phát máy chủ.
enum AudioSharePolicy {
    static func validURL(candidate: URL, folder: URL, isLocal: Bool, available: Set<String>) -> URL? {
        guard isLocal, candidate.isFileURL, !candidate.lastPathComponent.isEmpty,
              available.contains(candidate.lastPathComponent) else { return nil }
        let expected = folder.appendingPathComponent(candidate.lastPathComponent).standardizedFileURL
        guard candidate.standardizedFileURL == expected,
              let values = try? expected.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
        return expected
    }
}
