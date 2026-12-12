import Foundation
import Security

struct WebDAVProfile: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let address: String
    let username: String

    var isValid: Bool {
        !name.isEmpty && name == name.trimmingCharacters(in: .whitespacesAndNewlines) && name.count <= 120 &&
        !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) &&
        WebDAVBackupPolicy.connection(address: address, username: username, password: "validation") != nil
    }
}

enum WebDAVProfilePolicy {
    static let maximum = 20
    static func valid(_ profiles: [WebDAVProfile]) -> Bool {
        profiles.count <= maximum && Set(profiles.map(\.id)).count == profiles.count && profiles.allSatisfy(\.isValid)
    }
}

enum WebDAVProfileStore {
    private static let key = "onye.webdav.profiles"
    private static let service = "org.onye.webdav.profiles"
    enum Failure: Error { case invalid, full, corrupt, missing, keychain(OSStatus) }

    static func load() throws -> [WebDAVProfile] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        guard data.count <= 250_000, let profiles = try? JSONDecoder().decode([WebDAVProfile].self, from: data),
              WebDAVProfilePolicy.valid(profiles) else { throw Failure.corrupt }
        return profiles
    }
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString]
    }
    static func create(name: String, connection: WebDAVConnection) throws -> WebDAVProfile {
        let profile = WebDAVProfile(id: UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    address: connection.directory.absoluteString, username: connection.username)
        guard profile.isValid,
              WebDAVBackupPolicy.connection(address: profile.address, username: profile.username, password: connection.password) != nil else { throw Failure.invalid }
        var profiles = try load()
        guard profiles.count < WebDAVProfilePolicy.maximum else { throw Failure.full }
        profiles.append(profile)
        let data = try JSONEncoder().encode(profiles)
        guard data.count <= 250_000 else { throw Failure.full }
        var item = query(profile.id)
        item[kSecValueData as String] = Data(connection.password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        UserDefaults.standard.set(data, forKey: key)
        return profile
    }
    static func password(for profile: WebDAVProfile) throws -> String {
        guard profile.isValid, try load().contains(profile) else { throw Failure.missing }
        var item = query(profile.id)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        guard let data = result as? Data, let secret = String(data: data, encoding: .utf8),
              WebDAVBackupPolicy.connection(address: profile.address, username: profile.username, password: secret) != nil else { throw Failure.corrupt }
        return secret
    }
    static func delete(_ profile: WebDAVProfile) throws {
        var profiles = try load()
        guard profiles.contains(profile) else { throw Failure.missing }
        profiles.removeAll { $0.id == profile.id }
        let data = try JSONEncoder().encode(profiles)
        let status = SecItemDelete(query(profile.id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain(status) }
        UserDefaults.standard.set(data, forKey: key)
    }
}
