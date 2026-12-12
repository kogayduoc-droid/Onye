import Foundation

/// Đọc tối đa giới hạn cộng một byte, không phụ thuộc metadata kích thước từ nhà cung cấp tệp.
enum BoundedFileReader {
    enum Failure: Error { case tooLarge, invalidLimit }

    static func read(_ url: URL, maximum: Int) throws -> Data {
        guard maximum >= 0, maximum < Int.max else { throw Failure.invalidLimit }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var data = Data()
        let probeLimit = maximum + 1
        while data.count < probeLimit {
            guard let chunk = try file.read(upToCount: min(65_536, probeLimit - data.count)), !chunk.isEmpty else { break }
            data.append(chunk)
        }
        guard data.count <= maximum else { throw Failure.tooLarge }
        return data
    }
}
