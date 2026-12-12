import Foundation

enum RemoteFavoriteClient {
    private struct Envelope: Decodable {
        struct Response: Decodable { let status: String }
        let response: Response
        enum CodingKeys: String, CodingKey { case response = "subsonic-response" }
    }
    enum Failure: Error { case invalidResponse }

    static func isSuccess(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(Envelope.self, from: data).response.status) == "ok"
    }

    static func update(url: URL) async throws {
        guard url.scheme?.lowercased() == "https" else { throw Failure.invalidResponse }
        let data = try await BoundedHTTPData.get(url, maximum: 1_000_000)
        guard isSuccess(data) else { throw Failure.invalidResponse }
    }
}
