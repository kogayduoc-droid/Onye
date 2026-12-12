import Foundation
import Security

struct ServerProfile: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let server: String
    let username: String
    var isValid: Bool {
        !name.isEmpty && name == name.trimmingCharacters(in: .whitespacesAndNewlines) && name.count <= 120 &&
        !username.isEmpty && username == username.trimmingCharacters(in: .whitespacesAndNewlines) && username.utf8.count <= 1_000 &&
        server.utf8.count <= 4_000 && SubsonicRequestBuilder.server(from: server) != nil
    }
}

enum ServerProfilePolicy {
    static let limit = 20
    static func valid(_ profiles: [ServerProfile]) -> Bool {
        profiles.count <= limit && Set(profiles.map(\.id)).count == profiles.count && profiles.allSatisfy(\.isValid)
    }
}

/// Profiles contain no secret; passwords reside only in a separate Keychain service.
enum ServerProfileStore {
    private static let key = "onye.server.profiles"
    private static let service = "org.onye.subsonic.profiles"
    enum Failure: Error { case invalid, full, corrupt, missing, keychain(OSStatus) }

    static func loadProfiles() throws -> [ServerProfile] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        guard data.count <= 250_000, let profiles = try? JSONDecoder().decode([ServerProfile].self, from: data),
              ServerProfilePolicy.valid(profiles) else { throw Failure.corrupt }
        return profiles
    }

    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString]
    }

    static func create(name: String, server: String, username: String, password: String) throws -> ServerProfile {
        let profile = ServerProfile(id: UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    server: server, username: username.trimmingCharacters(in: .whitespacesAndNewlines))
        guard profile.isValid, !password.isEmpty, password.utf8.count <= 10_000 else { throw Failure.invalid }
        var profiles = try loadProfiles()
        guard profiles.count < ServerProfilePolicy.limit else { throw Failure.full }
        profiles.append(profile)
        let encoded = try JSONEncoder().encode(profiles)
        guard encoded.count <= 250_000 else { throw Failure.full }
        var item = query(profile.id)
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        UserDefaults.standard.set(encoded, forKey: key)
        return profile
    }

    static func password(for profile: ServerProfile) throws -> String {
        guard try loadProfiles().contains(profile), profile.isValid else { throw Failure.missing }
        var item = query(profile.id)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        guard let data = result as? Data, let password = String(data: data, encoding: .utf8), !password.isEmpty else { throw Failure.corrupt }
        return password
    }

    static func delete(_ profile: ServerProfile) throws {
        var profiles = try loadProfiles()
        guard profiles.contains(profile) else { throw Failure.missing }
        profiles.removeAll { $0.id == profile.id }
        let encoded = try JSONEncoder().encode(profiles)
        let status = SecItemDelete(query(profile.id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain(status) }
        UserDefaults.standard.set(encoded, forKey: key)
    }
}
