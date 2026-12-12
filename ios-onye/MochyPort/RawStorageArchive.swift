import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Bản lưu thô để hỗ trợ phân tích; không phải định dạng khôi phục tự động.
enum RawStorageArchive {
    static let maximumBytes = 10_000_000
    static let maximumNodes = 200_000
    static let keys = ["onye.playlists", "onye.favorites", "onye.recent", "onye.offline.info", "onye.track.overrides",
                       "onye.playCounts", "onye.lastListens", "onye.bookmarks", "onye.podcast.progress",
                       "onye.smart.collections", "onye.named.sessions"]
    enum Failure: Error { case tooLarge, invalid }

    static func snapshot(defaults: UserDefaults) -> [String: Any] {
        let all = defaults.dictionaryRepresentation()
        var selected: [String: Any] = [:]
        for key in keys { if let value = all[key] { selected[key] = value } }
        for (key, value) in all where key.hasPrefix("onye.lrc.") { selected[key] = value }
        return selected
    }
    static func make(defaults: UserDefaults, now: Date = Date()) throws -> Data {
        try make(snapshot: snapshot(defaults: defaults), now: now)
    }
    static func make(snapshot selected: [String: Any], now: Date = Date()) throws -> Data {
        var count = 0, size = 0
        func visit(_ value: Any, depth: Int) throws {
            count += 1
            guard count <= maximumNodes, depth <= 24 else { throw Failure.tooLarge }
            func add(_ amount: Int) throws {
                guard amount >= 0, amount <= maximumBytes - size else { throw Failure.tooLarge }
                size += amount
            }
            if let data = value as? Data { try add(data.count) }
            else if let text = value as? String { try add(text.utf8.count) }
            else if value is NSNumber || value is Date { try add(32) }
            else if let values = value as? [Any] {
                for item in values { try visit(item, depth: depth + 1) }
            } else if let values = value as? [String: Any] {
                for (key, item) in values { try add(key.utf8.count); try visit(item, depth: depth + 1) }
            } else { throw Failure.invalid }
        }
        try visit(selected, depth: 0)
        let archive: [String: Any] = ["format": "onye-raw-storage-v1", "createdAt": now, "values": selected]
        guard PropertyListSerialization.propertyList(archive, isValidFor: .binary) else { throw Failure.invalid }
        let data = try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)
        guard data.count <= maximumBytes else { throw Failure.tooLarge }
        return data
    }
}

struct RawStorageArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.binaryPropertyList] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
