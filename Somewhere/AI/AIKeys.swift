import Foundation
import Security

/// The user's keys, one for each provider, in the Mac's Keychain and nowhere else.
struct AIKeys: Sendable {
    var service = "com.rcurio.Nen.AI"

    /// `nil` when there is none.
    func key(for provider: AIProvider) throws -> String? {
        var query = query(for: provider)
        query[kSecReturnData] = true
        var found: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &found) {
        case errSecSuccess: return (found as? Data).flatMap { String(data: $0, encoding: .utf8) }
        case errSecItemNotFound: return nil
        default: throw AIFailure.keychain
        }
    }

    /// Takes the place of the key before. `nil` removes it.
    func set(_ key: String?, for provider: AIProvider) throws {
        let query = query(for: provider)
        let removed = SecItemDelete(query as CFDictionary)
        guard removed == errSecSuccess || removed == errSecItemNotFound else { throw AIFailure.keychain }
        guard let key else { return }
        let new = query.merging([kSecValueData: Data(key.utf8), kSecAttrLabel: "Somewhere"]) { $1 }
        guard SecItemAdd(new as CFDictionary, nil) == errSecSuccess else { throw AIFailure.keychain }
    }

    private func query(for provider: AIProvider) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: provider.rawValue]
    }
}
