import Foundation
import Security

@MainActor
enum TranslationPreferences {
    enum Failure: LocalizedError {
        case unavailable

        var errorDescription: String? {
            "GulKey tercihleri saklanamadı."
        }
    }

    // Both targets have the same first Keychain access group in GulKey.entitlements.
    // Keychain Services writes to that group when no access group is specified.
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.dildendile.translate.gemini",
        kSecAttrSynchronizable as String: false
    ]

    static var automaticClipboard: Bool {
        (try? read(account: "automatic-online-clipboard")) == "allowed"
    }

    static func setAutomaticClipboard(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try save("allowed", account: "automatic-online-clipboard")
            } else {
                try remove(account: "automatic-online-clipboard")
            }
            return true
        } catch {
            return false
        }
    }

    static func corrections() -> [TranslationCorrection] {
        guard let stored = try? read(account: "personal-translation-corrections"),
              let data = stored.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([TranslationCorrection].self, from: data)) ?? []
    }

    static func remember(_ correction: TranslationCorrection) -> Bool {
        do {
            let values = TranslationCorrection.record(correction, in: corrections())
            let data = try JSONEncoder().encode(values)
            try save(String(decoding: data, as: UTF8.self), account: "personal-translation-corrections")
            return true
        } catch {
            return false
        }
    }

    static func translationTimings() -> [TranslationTiming] {
        guard let stored = try? read(account: "translation-timings"),
              let data = stored.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([TranslationTiming].self, from: data)) ?? []
    }

    static func recordTiming(_ sample: TranslationTiming) {
        let history = TranslationTiming.recording(sample, in: translationTimings())
        guard let data = try? JSONEncoder().encode(history) else { return }
        try? save(String(decoding: data, as: UTF8.self), account: "translation-timings")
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
