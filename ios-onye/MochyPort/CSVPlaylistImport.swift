import Foundation

struct CSVPlaylistTable {
    let rows: [[String]]
    let columns: Int
}

enum CSVPlaylistMatchMode: String, CaseIterable, Identifiable {
    case metadata = "Tên bài + nghệ sĩ"
    case filename = "Tên tệp chính xác"
    var id: String { rawValue }
}

struct CSVFilenamePlan: Equatable {
    let names: [String]
    let match: M3UCodec.ImportPlan
    let invalidCount: Int
    let duplicateCount: Int
    var included: [String] { match.included }
    var availableCount: Int { match.availableCount }
    var missingCount: Int { match.missingCount }
    var ambiguousCount: Int { match.ambiguousCount }
}

enum CSVPlaylistImport {
    static let maxBytes = 2_000_000
    static let maxRows = 10_001 // Một dòng tiêu đề và tối đa 10.000 bài.
    static let maxColumns = 50
    static let maxFieldBytes = 8_000
    enum Failure: Error { case invalid, tooLarge, unsupported, coordination }

    /// CSV UTF-8 với dấu nháy kép, escape "" và newline trong trường có nháy.
    static func parse(_ data: Data) throws -> CSVPlaylistTable {
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        guard var text = String(data: data, encoding: .utf8) else { throw Failure.invalid }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        var rows: [[String]] = [], row: [String] = [], field = ""
        var bytes = 0, quoted = false, closed = false, fieldStarted = false
        func appendField() throws {
            guard row.count < maxColumns else { throw Failure.tooLarge }
            row.append(field); field = ""; bytes = 0; closed = false; fieldStarted = false
        }
        func appendRow() throws {
            try appendField()
            guard rows.count < maxRows else { throw Failure.tooLarge }
            rows.append(row); row = []
        }
        var cursor = text.unicodeScalars.startIndex
        while cursor < text.unicodeScalars.endIndex {
            let scalar = text.unicodeScalars[cursor]
            let next = text.unicodeScalars.index(after: cursor)
            if quoted {
                if scalar == "\"" {
                    if next < text.unicodeScalars.endIndex && text.unicodeScalars[next] == "\"" {
                        field.append("\""); bytes += 1
                        guard bytes <= maxFieldBytes else { throw Failure.tooLarge }
                        cursor = text.unicodeScalars.index(after: next)
                    } else { quoted = false; closed = true; cursor = next }
                } else {
                    bytes += String(scalar).utf8.count
                    guard bytes <= maxFieldBytes else { throw Failure.tooLarge }
                    field.unicodeScalars.append(scalar); cursor = next
                }
                continue
            }
            if scalar == "," { try appendField(); cursor = next; continue }
            if scalar == "\r" || scalar == "\n" {
                try appendRow()
                if scalar == "\r", next < text.unicodeScalars.endIndex, text.unicodeScalars[next] == "\n" { cursor = text.unicodeScalars.index(after: next) }
                else { cursor = next }
                continue
            }
            guard !closed else { throw Failure.invalid }
            if scalar == "\"" {
                guard !fieldStarted else { throw Failure.invalid }
                quoted = true; fieldStarted = true; cursor = next; continue
            }
            bytes += String(scalar).utf8.count
            guard bytes <= maxFieldBytes else { throw Failure.tooLarge }
            field.unicodeScalars.append(scalar); fieldStarted = true; cursor = next
        }
        guard !quoted else { throw Failure.invalid }
        if fieldStarted || closed || !row.isEmpty { try appendRow() }
        guard !rows.isEmpty else { throw Failure.invalid }
        return CSVPlaylistTable(rows: rows, columns: rows.map(\.count).max() ?? 0)
    }

    struct SuggestedColumns: Equatable {
        let filename: Int?
        let title: Int?
        let artist: Int?
    }

    /// Gợi ý theo đúng nhãn cột phổ biến; tên cột trùng không được tự đoán.
    static func suggestedColumns(_ table: CSVPlaylistTable) -> SuggestedColumns {
        guard let first = table.rows.first else { return SuggestedColumns(filename: nil, title: nil, artist: nil) }
        let headers = first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func find(_ labels: Set<String>) -> Int? {
            let indices = headers.indices.filter { labels.contains(headers[$0]) }
            return indices.count == 1 ? indices.first : nil
        }
        return SuggestedColumns(filename: find(["ten_tep", "filename", "file_name"]),
                                title: find(["ten_bai", "title", "track_name"]),
                                artist: find(["nghe_si", "artist", "artist_name"]))
    }

    /// Chỉ gỡ dấu bảo vệ do CSV của Onye thêm, và chỉ khi người dùng chủ động chọn.
    static func cell(_ input: String, undoSpreadsheetProtection: Bool) -> String {
        guard undoSpreadsheetProtection, input.hasPrefix("'") else { return input }
        let remainder = String(input.dropFirst())
        let trimmed = remainder.trimmingCharacters(in: .whitespacesAndNewlines)
        let risky = trimmed.first.map { "=+-@".contains($0) } ?? false
        return risky || remainder.hasPrefix("\t") || remainder.hasPrefix("\r") || remainder.hasPrefix("\n") ? remainder : input
    }

    static func filenames(_ table: CSVPlaylistTable, column: Int, hasHeader: Bool, available: Set<String>,
                          keepMissing: Bool, undoSpreadsheetProtection: Bool, ambiguous: Set<String> = []) -> CSVFilenamePlan? {
        guard column >= 0, column < table.columns, available.count <= M3UMetadataImport.maximumTracks else { return nil }
        let rows = table.rows.dropFirst(hasHeader ? 1 : 0)
        guard rows.count <= M3UMetadataImport.maximum else { return nil }
        var names: [String] = [], seen = Set<String>()
        var invalid = 0, duplicates = 0
        for row in rows {
            guard column < row.count else { invalid += 1; continue }
            let value = cell(row[column], undoSpreadsheetProtection: undoSpreadsheetProtection)
            guard M3UCodec.validFilename(value) else { invalid += 1; continue }
            guard seen.insert(value).inserted else { duplicates += 1; continue }
            names.append(value)
        }
        let parsed = M3UCodec.ParseResult(names: names, invalidCount: invalid, duplicateCount: duplicates,
                                          mappedPathCount: 0, ambiguousCount: 0)
        let match = M3UCodec.plan(parsed, available: available, keepMissing: keepMissing, ambiguous: ambiguous)
        return CSVFilenamePlan(names: names, match: match, invalidCount: invalid, duplicateCount: duplicates)
    }

    static func metadata(_ table: CSVPlaylistTable, title: Int, artist: Int, hasHeader: Bool,
                         undoSpreadsheetProtection: Bool = false) -> M3UExtendedInput? {
        guard title >= 0, artist >= 0, title < table.columns, artist < table.columns, title != artist else { return nil }
        let rows = table.rows.dropFirst(hasHeader ? 1 : 0)
        guard rows.count <= M3UMetadataImport.maximum else { return nil }
        var entries: [M3UExtendedEntry] = []
        var invalid = 0
        for row in rows {
            guard title < row.count, artist < row.count else { invalid += 1; continue }
            let titleValue = cell(row[title], undoSpreadsheetProtection: undoSpreadsheetProtection)
            let artistValue = cell(row[artist], undoSpreadsheetProtection: undoSpreadsheetProtection)
            guard !titleValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !artistValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { invalid += 1; continue }
            entries.append(M3UExtendedEntry(artist: artistValue, title: titleValue))
        }
        return M3UExtendedInput(entries: entries, invalidCount: invalid)
    }

    static func read(_ url: URL) throws -> CSVPlaylistTable {
        guard url.pathExtension.lowercased() == "csv" else { throw Failure.unsupported }
        let permitted = url.startAccessingSecurityScopedResource()
        defer { if permitted { url.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var result: Result<Data, Error>?
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { readable in
            result = Result { try BoundedFileReader.read(readable, maximum: maxBytes) }
        }
        if let error = coordinationError { throw error }
        guard let result = result else { throw Failure.coordination }
        return try parse(result.get())
    }
}
