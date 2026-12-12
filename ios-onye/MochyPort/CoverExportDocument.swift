import SwiftUI
import UniformTypeIdentifiers

struct CoverExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.jpeg] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              !data.isEmpty, data.count <= CoverOverrideStore.maximumOutputBytes else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
