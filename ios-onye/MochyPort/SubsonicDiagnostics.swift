import Foundation

struct SubsonicDiagnosticEnvelope: Decodable {
    let response: Response
    enum CodingKeys: String, CodingKey { case response = "subsonic-response" }
    struct APIError: Decodable { let code: Int? }
    struct Extension: Decodable { let name: String; let versions: [Int] }
    struct Response: Decodable {
        let status: String
        let version: String?
        let openSubsonic: Bool?
        let error: APIError?
        let openSubsonicExtensions: [Extension]?
    }
}

struct SubsonicDiagnosticResult {
    let apiVersion: String?
    let openSubsonic: Bool?
    /// nil means not determined, not "no extensions".
    let extensions: [String: [Int]]?
}

enum SubsonicDiagnostics {
    static func safeError(_ code: Int?) -> String {
        switch code {
        case 10: return "Máy chủ báo thiếu tham số."
        case 20: return "Phiên bản API client không tương thích; client cần cập nhật."
        case 30: return "Phiên bản API máy chủ không tương thích."
        case 40: return "Máy chủ từ chối xác thực; kiểm tra tài khoản và mật khẩu."
        case 41: return "Máy chủ báo không hỗ trợ token cho tài khoản LDAP."
        case 50: return "Tài khoản không có quyền cho thao tác này."
        case 60: return "Máy chủ báo hết thời gian dùng thử."
        case 70: return "Máy chủ không tìm thấy dữ liệu yêu cầu."
        default: return "Máy chủ từ chối yêu cầu."
        }
    }
    static func apiVersion(_ text: String?) -> String? {
        guard let text = text, !text.isEmpty, text.utf8.count <= 30,
              text.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 }) else { return nil }
        return text
    }
    static func extensions(_ entries: [SubsonicDiagnosticEnvelope.Extension]?) -> [String: [Int]]? {
        guard let entries = entries, entries.count <= 100 else { return nil }
        var result: [String: [Int]] = [:]
        for entry in entries {
            let bytes = entry.name.utf8
            guard !bytes.isEmpty, bytes.count <= 80,
                  bytes.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 95 || $0 == 45 }),
                  entry.versions.count <= 30, entry.versions.allSatisfy({ (1...1000).contains($0) }) else { return nil }
            result[entry.name] = Array(Set((result[entry.name] ?? []) + entry.versions)).sorted()
        }
        return result
    }
}
