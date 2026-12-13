import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// M3U đơn giản dùng tên tệp tương đối trong thư viện Onye, không xử lý URL hay đường dẫn ngoài.
enum M3UCodec {
    static func validFilename(_ name: String) -> Bool {
        guard !name.isEmpty, name != ".", name != "..", name.utf8.count <= 2_000,
              !name.contains("/"), !name.contains("\\"),
              !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return false }
        return true
    }

    private static func pathLine(_ filename: String) -> String? {
        guard validFilename(filename) else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return filename.addingPercentEncoding(withAllowedCharacters: allowed).map { "./" + $0 }
    }

    static func encode(_ filenames: [String]) -> Data {
        let lines = filenames.compactMap(pathLine)
        return Data((["#EXTM3U"] + lines).joined(separator: "\n").appending("\n").utf8)
    }

    /// Từ chối xuất dữ liệu mà chính bộ nhập không thể khôi phục đầy đủ.
    static func encodeValidated(_ filenames: [String]) -> Data? {
        guard filenames.count <= 10_000, Set(filenames).count == filenames.count,
              filenames.allSatisfy(validFilename) else { return nil }
        let result = encode(filenames)
        guard result.count <= 2_000_000 else { return nil }
        return result
    }

    /// Thêm EXTINF khi metadata đủ rõ; luôn giữ đường dẫn tên tệp cho từng mục.
    static func encodeExtended(_ names: [String], metadata: [String: M3UExtendedEntry]) -> (data: Data, withMetadata: Int)? {
        guard names.count <= 10_000, Set(names).count == names.count, names.allSatisfy(validFilename) else { return nil }
        var data = Data("#EXTM3U\n".utf8)
        var count = 0
        for name in names {
            guard let path = pathLine(name) else { return nil }
            var prefix = ""
            if let item = metadata[name] {
                let artist = item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let fields = [artist, title]
                if !artist.isEmpty, !title.isEmpty, !artist.contains(" - "),
                   fields.allSatisfy({ $0.utf8.count <= 2_000 && !$0.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) }) {
                    prefix = "#EXTINF:-1,\(artist) - \(title)\n"
                    count += 1
                }
            }
            let row = Data((prefix + path + "\n").utf8)
            guard row.count <= 2_000_000 - data.count else { return nil }
            data.append(row)
        }
        return (data, count)
    }

    struct ParseResult {
        let names: [String]
        let invalidCount: Int
        let duplicateCount: Int
        let mappedPathCount: Int
        let ambiguousCount: Int
    }
    struct ImportVariants {
        let strict: ParseResult
        let basename: ParseResult
        let extended: M3UExtendedInput
    }

    static func decode(_ data: Data) -> [String]? { parse(data)?.names }

    /// Chế độ tên gốc là tùy chọn: chỉ trích tên, tuyệt đối không mở đường dẫn/URL bên ngoài.
    static func parse(_ data: Data, pathBasenames: Bool = false) -> ParseResult? {
        guard data.count <= 2_000_000, let decodedText = String(data: data, encoding: .utf8) else { return nil }
        let text = decodedText.hasPrefix("\u{FEFF}") ? String(decodedText.dropFirst()) : decodedText
        var entries = 0, invalid = 0, duplicates = 0
        var seenSources = Set<String>()
        var resolved: [(name: String, source: String, mapped: Bool)] = []
        var sourceByName: [String: String] = [:]
        var ambiguous = Set<String>()
        for line in text.components(separatedBy: .newlines) {
            let value = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty || value.hasPrefix("#") { continue }
            entries += 1
            guard entries <= 10_000 else { return nil }
            guard value.utf8.count <= 8_000, !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { invalid += 1; continue }
            let relative = value.hasPrefix("./") ? String(value.dropFirst(2)) : value
            let decoded = relative.removingPercentEncoding ?? relative
            var name = decoded
            let isPath = decoded.contains("/") || decoded.contains("\\")
            if isPath {
                guard pathBasenames else { invalid += 1; continue }
                // Không xử lý URL hoặc URI, kể cả file:. Ổ đĩa Windows là ngoại lệ.
                let chars = Array(decoded.utf8)
                let windowsDrive = chars.count >= 3 && ((65...90).contains(chars[0]) || (97...122).contains(chars[0])) && chars[1] == 58 && (chars[2] == 47 || chars[2] == 92)
                if !windowsDrive, let colon = decoded.firstIndex(of: ":") {
                    let scheme = decoded[..<colon]
                    if !scheme.isEmpty && scheme.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+.-").contains($0) }) { invalid += 1; continue }
                }
                let parts = decoded.replacingOccurrences(of: "\\", with: "/").components(separatedBy: "/")
                guard let last = parts.last, !last.isEmpty else { invalid += 1; continue }
                name = last
            }
            guard validFilename(name) else { invalid += 1; continue }
            let source = decoded.replacingOccurrences(of: "\\", with: "/")
            guard seenSources.insert(source).inserted else { duplicates += 1; continue }
            if let previous = sourceByName[name], previous != source { ambiguous.insert(name) }
            else { sourceByName[name] = source }
            resolved.append((name, source, isPath))
        }
        let names = resolved.filter { !ambiguous.contains($0.name) }.map(\.name)
        let mapped = resolved.filter { $0.mapped && !ambiguous.contains($0.name) }.count
        let discarded = resolved.filter { ambiguous.contains($0.name) }.count
        return ParseResult(names: names, invalidCount: invalid, duplicateCount: duplicates, mappedPathCount: mapped, ambiguousCount: discarded)
    }

    struct ImportPlan: Equatable {
        let included: [String]
        let availableCount: Int
        let missingCount: Int
        let ambiguousCount: Int
        let availableIDs: Set<String>
        let ambiguousIDs: Set<String>
    }

    /// ID mơ hồ không phải tệp thiếu và không được giữ như tham chiếu thiếu.
    static func plan(_ parsed: ParseResult, available: Set<String>, keepMissing: Bool,
                     ambiguous: Set<String> = []) -> ImportPlan {
        let valid = parsed.names.filter { !ambiguous.contains($0) }
        let present = valid.filter { available.contains($0) }
        return ImportPlan(included: keepMissing ? valid : present, availableCount: present.count,
                          missingCount: valid.count - present.count, ambiguousCount: parsed.names.count - valid.count,
                          availableIDs: Set(present), ambiguousIDs: Set(parsed.names.filter { ambiguous.contains($0) }))
    }

    enum ImportFailure: Error { case unsupported, empty, invalid, coordination }
    private static func readData(_ url: URL) throws -> Data {
        guard ["m3u", "m3u8", "txt"].contains(url.pathExtension.lowercased()) else { throw ImportFailure.unsupported }
        let permitted = url.startAccessingSecurityScopedResource()
        defer { if permitted { url.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var error: NSError?
        var result: Result<Data, Error>?
        coordinator.coordinate(readingItemAt: url, options: [], error: &error) { readable in
            result = Result { try BoundedFileReader.read(readable, maximum: 2_000_000) }
        }
        if let error = error { throw error }
        guard let result = result else { throw ImportFailure.coordination }
        let data = try result.get()
        guard !data.isEmpty else { throw ImportFailure.empty }
        return data
    }
    static func readImport(_ url: URL) throws -> ParseResult {
        guard let parsed = parse(try readData(url)) else { throw ImportFailure.invalid }
        return parsed
    }
    static func readVariants(_ url: URL) throws -> ImportVariants {
        let data = try readData(url)
        guard let strict = parse(data), let basename = parse(data, pathBasenames: true),
              let extended = M3UMetadataImport.parse(data) else { throw ImportFailure.invalid }
        return ImportVariants(strict: strict, basename: basename, extended: extended)
    }

}

struct M3UDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum M3UExportScope: String, CaseIterable, Identifiable {
    case all = "Giữ cả mục thiếu tệp"
    case available = "Chỉ xuất bài có trên máy"
    var id: String { rawValue }
}

struct M3UExportPlan {
    let data: Data
    let included: Int
    let missing: Int
    let omitted: Int
    let extendedEntries: Int
    let withoutExtendedMetadata: Int
}

extension M3UCodec {
    /// Không tự ý bỏ mục: scope luôn do người dùng chọn trước khi xuất.
    static func planExport(names: [String], available: Set<String>, scope: M3UExportScope,
                           metadata: [String: M3UExtendedEntry]? = nil) -> M3UExportPlan? {
        let missing = names.filter { !available.contains($0) }.count
        let included = scope == .all ? names : names.filter { available.contains($0) }
        let data: Data
        let extended: Int
        if let metadata = metadata {
            guard let encoded = encodeExtended(included, metadata: metadata) else { return nil }
            data = encoded.data; extended = encoded.withMetadata
        } else {
            guard let encoded = encodeValidated(included) else { return nil }
            data = encoded; extended = 0
        }
        return M3UExportPlan(data: data, included: included.count, missing: missing, omitted: names.count - included.count,
                             extendedEntries: extended, withoutExtendedMetadata: metadata == nil ? 0 : included.count - extended)
    }
}
