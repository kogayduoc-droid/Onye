import Foundation
import Security

/// Lưu bí mật trong Keychain, gắn với thiết bị; địa chỉ và tên đăng nhập nằm trong UserDefaults.
enum ServerCredentials {
    private static let service = "org.onye.subsonic"
    private static let serverKey = "onye.server.address"
    private static let usernameKey = "onye.server.username"

    private static func account(server: String, username: String) -> String {
        Data((server + "\n" + username).utf8).base64EncodedString()
    }

    static func save(server: String, username: String, password: String) throws {
        let previousServer = UserDefaults.standard.string(forKey: serverKey)
        let previousUsername = UserDefaults.standard.string(forKey: usernameKey)
        let identifier = account(server: server, username: username)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service, kSecAttrAccount as String: identifier]
        let data = Data(password.utf8)
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        UserDefaults.standard.set(server, forKey: serverKey)
        UserDefaults.standard.set(username, forKey: usernameKey)
        if let oldServer = previousServer, let oldUsername = previousUsername,
           account(server: oldServer, username: oldUsername) != identifier {
            removeKey(server: oldServer, username: oldUsername)
        }
    }

    static func load() throws -> (String, String, String)? {
        guard let server = UserDefaults.standard.string(forKey: serverKey),
              let username = UserDefaults.standard.string(forKey: usernameKey) else { return nil }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account(server: server, username: username),
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let password = String(data: data, encoding: .utf8) else { throw KeychainError(status: status) }
        return (server, username, password)
    }

    static func removeSaved() throws {
        if let server = UserDefaults.standard.string(forKey: serverKey),
           let username = UserDefaults.standard.string(forKey: usernameKey) {
            let status = removeKey(server: server, username: username)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
        }
        UserDefaults.standard.removeObject(forKey: serverKey)
        UserDefaults.standard.removeObject(forKey: usernameKey)
    }

    @discardableResult private static func removeKey(server: String, username: String) -> OSStatus {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account(server: server, username: username)]
        return SecItemDelete(query as CFDictionary)
    }
    struct KeychainError: Error { let status: OSStatus }
}
