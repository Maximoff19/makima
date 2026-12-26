import Foundation
import Security

enum MakimaCredential {
    private static let account = "makima-gateway"

    /// Set once by `devicectl` when installing from the Mac, so the token never ships in the app bundle.
    private static let provisioningKey = "MAKIMA_PROVISION_TOKEN"

    static func load() -> String? {
        if let token = ProcessInfo.processInfo.environment[provisioningKey], token.count >= 32, save(token) {
            return token
        }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        let attributes: [String: Any] = query.merging([kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { _, new in new }
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}
