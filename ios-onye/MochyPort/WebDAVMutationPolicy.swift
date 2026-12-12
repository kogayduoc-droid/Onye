import Foundation

enum WebDAVMutationPolicy {
    static let folderName = "Onye Backups"

    static func strongETag(_ raw: String?) -> String? {
        guard let raw = raw, raw.utf8.count >= 2, raw.utf8.count <= 512 else { return nil }
        let bytes = Array(raw.utf8)
        guard bytes.first == 34, bytes.last == 34,
              bytes.dropFirst().dropLast().allSatisfy({ $0 == 33 || (35...126).contains($0) }) else { return nil }
        return raw
    }

    static func folderURL(_ connection: WebDAVConnection) -> URL? {
        guard WebDAVBackupPolicy.connection(address: connection.directory.absoluteString, username: connection.username, password: connection.password) != nil else { return nil }
        return connection.directory.appendingPathComponent(folderName, isDirectory: true)
    }

    static func request(connection: WebDAVConnection, method: String, filename: String? = nil, etag: String? = nil) -> URLRequest? {
        guard WebDAVBackupPolicy.connection(address: connection.directory.absoluteString, username: connection.username, password: connection.password) != nil else { return nil }
        let url: URL
        switch method {
        case "MKCOL":
            guard filename == nil, etag == nil, let folder = folderURL(connection) else { return nil }
            url = folder
        case "HEAD", "DELETE":
            guard let filename = filename, WebDAVBackupPolicy.validFilename(filename) else { return nil }
            if method == "DELETE" { guard strongETag(etag) != nil else { return nil } }
            else { guard etag == nil else { return nil } }
            url = connection.directory.appendingPathComponent(filename, isDirectory: false)
        default: return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Basic " + Data((connection.username + ":" + connection.password).utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        if method == "HEAD" { request.setValue("no-cache", forHTTPHeaderField: "Cache-Control") }
        if method == "DELETE" { request.setValue(etag, forHTTPHeaderField: "If-Match") }
        return request
    }
}
