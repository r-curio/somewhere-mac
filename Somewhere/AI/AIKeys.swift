import Foundation
import Security

/// The user's keys, one for each provider, in the Mac's Keychain and nowhere else.
struct AIKeys: Sendable {
    var service = "com.rcurio.Nen.AI"

    func key(for provider: AIProvider) -> String? {
        var query = query(for: provider)
        query[kSecReturnData] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Takes the place of the key before. `nil` removes it. False if the Keychain won't.
    @discardableResult
    func set(_ key: String?, for provider: AIProvider) -> Bool {
        let query = query(for: provider)
        let removed = SecItemDelete(query as CFDictionary)
        guard let key else { return removed == errSecSuccess || removed == errSecItemNotFound }
        let new = query.merging([kSecValueData: Data(key.utf8), kSecAttrLabel: "Somewhere"]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    private func query(for provider: AIProvider) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: provider.rawValue]
    }
}
