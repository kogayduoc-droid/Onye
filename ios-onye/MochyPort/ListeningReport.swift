import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ListeningReportRow {
    let id: String
    let title: String
    let artist: String
    let album: String
    let available: Bool
    let count: Int?
    let lastListen: Double?
}

enum ListeningReport {
    static let maximumBytes = 10_000_000
    static let maximumRows = 100_000
    // Escape CSV and neutralize spreadsheet formula injection for user-provided strings.
    static func cell(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let risky = trimmed.first.map { "=+-@".contains($0) } ?? false
        let text = risky || input.hasPrefix("\t") || input.hasPrefix("\r") || input.hasPrefix("\n") ? "'" + input : input
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    static func encode(_ rows: [ListeningReportRow]) -> Data? {
        guard rows.count <= maximumRows else { return nil }
        let formatter = ISO8601DateFormatter()
        var output = Data([0xef, 0xbb, 0xbf])
        output.append(Data("ten_tep,ten_bai,nghe_si,album,co_tren_may,luot_nghe,ghi_nhan_gan_nhat_UTC\r\n".utf8))
        for row in rows {
            guard [row.id, row.title, row.artist, row.album].allSatisfy({ $0.utf8.count <= 8_000 }),
                  row.count.map({ (1...LocalPlayCounts.maximumCount).contains($0) }) ?? true,
                  row.lastListen.map({ $0.isFinite && (0...LocalLastListens.maximumTimestamp).contains($0) }) ?? true else { return nil }
            let date = row.lastListen.map { formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? ""
            let columns = [cell(row.id), cell(row.title), cell(row.artist), cell(row.album), row.available ? "yes" : "no", row.count.map(String.init) ?? "", date]
            let line = Data((columns.joined(separator: ",") + "\r\n").utf8)
            guard line.count <= maximumBytes - output.count else { return nil }
            output.append(line)
        }
        return output
    }
}

struct ListeningReportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= ListeningReport.maximumBytes else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
