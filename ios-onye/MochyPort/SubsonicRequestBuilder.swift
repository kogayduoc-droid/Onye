import Foundation
import CryptoKit

/// Tạo yêu cầu Subsonic; không lưu hoặc ghi log mật khẩu/token.
enum SubsonicRequestBuilder {
    static func server(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: trimmed), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil else { return nil }
        return parts.url
    }

    static func make(server: URL, user: String, password: String, endpoint: String,
                     parameters: [URLQueryItem], salt: String) -> URL? {
        guard self.server(from: server.absoluteString) != nil, !user.isEmpty, !password.isEmpty, !salt.isEmpty else { return nil }
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        guard !endpoint.isEmpty, endpoint.allSatisfy({ allowed.contains($0) }),
              salt.allSatisfy({ allowed.contains($0) }) else { return nil }
        let reserved = Set(["u", "t", "s", "v", "c", "f"])
        guard parameters.allSatisfy({ !reserved.contains($0.name.lowercased()) }) else { return nil }
        let digest = Insecure.MD5.hash(data: Data((password + salt).utf8))
        let token = digest.map { String(format: "%02x", $0) }.joined()
        guard var components = URLComponents(url: server.appendingPathComponent("rest").appendingPathComponent(endpoint), resolvingAgainstBaseURL: false) else { return nil }
        components.queryItems = [URLQueryItem(name: "u", value: user), URLQueryItem(name: "t", value: token),
                                 URLQueryItem(name: "s", value: salt), URLQueryItem(name: "v", value: "1.16.1"),
                                 URLQueryItem(name: "c", value: "Onye"), URLQueryItem(name: "f", value: "json")] + parameters
        return components.url
    }
}
