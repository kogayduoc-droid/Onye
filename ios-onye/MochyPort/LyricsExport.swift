import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct LyricsExportPayload {
    let data: Data
    let filename: String
    let contentType: UTType
}

enum LyricsExport {
    static func prepare(raw: String?, title: String) -> LyricsExportPayload? {
        guard let raw = raw, raw.utf8.count <= LRCParser.maximumBytes else { return nil }
        let plain = raw.hasPrefix(LyricsImport.plainMarker)
        let content = plain ? String(raw.dropFirst(LyricsImport.plainMarker.count)) : raw
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if plain {
            guard !LyricsImport.plainLines(content).isEmpty else { return nil }
        } else {
            guard !LRCParser.parse(content).isEmpty else { return nil }
        }
        let ext = plain ? "txt" : "lrc"
        let forbidden = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let clean = title.components(separatedBy: forbidden).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let requested = clean.isEmpty || clean == "." || clean == ".." ? "Loi-bai-hat" : clean
        var name = ""
        var bytes = 0
        for character in requested {
            let piece = String(character)
            guard bytes + piece.utf8.count <= 180 else { break }
            name += piece
            bytes += piece.utf8.count
        }
        if name.isEmpty { name = "Loi-bai-hat" }
        if name.hasPrefix(".") { name.removeFirst(); name = "_" + name }
        let contentType = plain ? UTType.plainText : (UTType(filenameExtension: "lrc") ?? UTType.plainText)
        return LyricsExportPayload(data: Data(content.utf8), filename: name + "." + ext, contentType: contentType)
    }
}

struct LyricsExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    static var writableContentTypes: [UTType] { [.data, .plainText, UTType(filenameExtension: "lrc") ?? .plainText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
