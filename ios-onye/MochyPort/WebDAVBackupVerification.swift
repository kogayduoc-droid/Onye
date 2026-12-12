import Foundation
import CryptoKit

enum WebDAVBackupVerification {
    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func matches(_ data: Data, expected: String) -> Bool {
        expected.count == 64 && sha256(data) == expected
    }
}
