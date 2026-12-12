import Foundation

struct WebDAVConnection {
    let directory: URL
    let username: String
    let password: String
}

enum WebDAVBackupPolicy {
    static let maximumBackupBytes = 10_000_000
    static let maximumResponseBytes = 65_536
    static let prefix = "onye-backup-"

    static func connection(address: String, username: String, password: String) -> WebDAVConnection? {
        let cleanedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanedAddress.utf8.count <= 4_000,
              let parts = URLComponents(string: cleanedAddress), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil, let url = parts.url,
              !username.isEmpty, !password.isEmpty, username.utf8.count <= 512, password.utf8.count <= 2_000,
              !username.contains(":"),
              !username.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              !password.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return WebDAVConnection(directory: url, username: username, password: password)
    }
    static func listingRequest(connection: WebDAVConnection) -> URLRequest? {
        guard self.connection(address: connection.directory.absoluteString, username: connection.username, password: connection.password) != nil else { return nil }
        var request = URLRequest(url: connection.directory)
        request.httpMethod = "PROPFIND"
        request.setValue("Basic " + Data((connection.username + ":" + connection.password).utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("<?xml version=\"1.0\" encoding=\"utf-8\"?><d:propfind xmlns:d=\"DAV:\"><d:prop><d:resourcetype/><d:getcontentlength/><d:getlastmodified/></d:prop></d:propfind>".utf8)
        return request
    }
    static func filename(_ id: UUID) -> String { prefix + id.uuidString.lowercased() + ".json" }
    static func validFilename(_ filename: String) -> Bool {
        guard filename.hasPrefix(prefix), filename.hasSuffix(".json") else { return false }
        let inner = String(filename.dropFirst(prefix.count).dropLast(5))
        guard let id = UUID(uuidString: inner) else { return false }
        return filename == self.filename(id)
    }
    static func request(connection: WebDAVConnection, filename: String, method: String, data: Data? = nil) -> URLRequest? {
        guard self.connection(address: connection.directory.absoluteString, username: connection.username, password: connection.password) != nil,
              validFilename(filename), ["GET", "PUT"].contains(method),
              (method == "GET" && data == nil) || (method == "PUT" && data != nil && !data!.isEmpty && data!.count <= maximumBackupBytes) else { return nil }
        let url = connection.directory.appendingPathComponent(filename, isDirectory: false)
        guard url.scheme?.lowercased() == "https", url.host == connection.directory.host else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Basic " + Data((connection.username + ":" + connection.password).utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if method == "PUT" {
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.setValue("*", forHTTPHeaderField: "If-None-Match")
            request.httpBody = data
        }
        return request
    }
}
