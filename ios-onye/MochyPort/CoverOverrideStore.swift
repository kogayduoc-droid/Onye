import Foundation
import CryptoKit

enum CoverOverrideStore {
    static let maximumInputBytes = 8_000_000
    static let maximumOutputBytes = 2_000_000

    static func filename(for id: String) -> String {
        let digest = SHA256.hash(data: Data(id.utf8))
        return digest.map { String(format: "%02x", $0) }.joined() + ".jpg"
    }

    static func readImage(_ url: URL) throws -> Data {
        let permitted = url.startAccessingSecurityScopedResource()
        defer { if permitted { url.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var error: NSError?
        var result: Result<Data, Error>?
        coordinator.coordinate(readingItemAt: url, options: [], error: &error) { readable in
            result = Result { try BoundedFileReader.read(readable, maximum: maximumInputBytes) }
        }
        if let error = error { throw error }
        guard let result = result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}
