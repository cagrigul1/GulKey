import Foundation
import Security

@MainActor
enum GeminiKeychain {
    enum Failure: LocalizedError {
        case unavailable

        var errorDescription: String? {
            "Gemini anahtarlığına erişilemedi. Kurulum ve imzalama ayarlarını kontrol et."
        }
    }

    // Both targets have the same first Keychain access group in GulKey.entitlements.
    // Keychain Services writes to that group when no access group is specified.
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.dildendile.translate.gemini",
        kSecAttrSynchronizable as String: false
    ]

    private static let apiKeyAccount = "personal-api-key"
    private static let automaticClipboardAccount = "automatic-cloud-clipboard"

    static func read() throws -> String? {
        try read(account: apiKeyAccount)
    }

    static func save(_ key: String) throws {
        try save(key, account: apiKeyAccount)
    }

    static func remove() throws {
        try remove(account: automaticClipboardAccount)
        try remove(account: apiKeyAccount)
    }

    static func automaticClipboardAllowed() throws -> Bool {
        try read(account: automaticClipboardAccount) == "allowed"
    }

    static func setAutomaticClipboardAllowed(_ allowed: Bool) throws {
        if allowed {
            try save("allowed", account: automaticClipboardAccount)
        } else {
            try remove(account: automaticClipboardAccount)
        }
    }

    private static func query(for account: String) -> [String: Any] {
        query.merging([kSecAttrAccount as String: account]) { _, account in account }
    }

    private static func read(account: String) throws -> String? {
        var request = query(for: account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else { throw Failure.unavailable }
        return key
    }

    private static func save(_ key: String, account: String) throws {
        let accountQuery = query(for: account)
        let value = Data(key.utf8)
        let update = [kSecValueData as String: value]
        let status = SecItemUpdate(accountQuery as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw Failure.unavailable }

        var entry = accountQuery
        entry[kSecValueData as String] = value
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else { throw Failure.unavailable }
    }

    private static func remove(account: String) throws {
        let status = SecItemDelete(query(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.unavailable }
    }
}
