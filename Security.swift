import Foundation
import Security
import CryptoKit

// MARK: - Keychain

enum Keychain {
    private static let service = "calcvault.secure"

    static func set(_ data: Data, for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = data
        // Readable only while the phone is unlocked; included in encrypted backups.
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(item as CFDictionary, nil)
    }

    static func get(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func deleteAll() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Secret code

enum Passcode {
    private static let account = "passcode"
    static let defaultCode = "8+8"

    static var isSet: Bool { Keychain.get(account) != nil }

    /// Stores a random salt + SHA-256(salt + code). The code itself is never saved.
    static func set(_ code: String) {
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        Keychain.set(salt + hash(normalize(code), salt: salt), for: account)
    }

    static func verify(_ code: String) -> Bool {
        guard let stored = Keychain.get(account), stored.count == 48 else { return false }
        let salt = Data(stored.prefix(16))
        let expected = Data(stored.suffix(32))
        return hash(normalize(code), salt: salt) == expected
    }

    /// Returns an error message, or nil if the code is acceptable.
    static func validate(_ code: String, confirm: String) -> String? {
        let c = normalize(code)
        let allowed = Set("0123456789.+−×÷")
        if !c.allSatisfy({ allowed.contains($0) }) { return "Use only digits and + − × ÷ ." }
        if !(3...12).contains(c.count) { return "Use 3 to 12 keys, e.g. 8+8 or 25×4." }
        if !c.contains(where: \.isNumber) { return "Include at least one number." }
        if c != normalize(confirm) { return "The two codes don't match." }
        return nil
    }

    /// Lets you type the code with a normal keyboard: * or x → ×, / → ÷, - → −.
    static func normalize(_ code: String) -> String {
        var out = ""
        for ch in code where !ch.isWhitespace {
            switch ch {
            case "*", "x", "X": out.append("×")
            case "/": out.append("÷")
            case "-", "–": out.append("−")
            default: out.append(ch)
            }
        }
        return out
    }

    private static func hash(_ code: String, salt: Data) -> Data {
        Data(SHA256.hash(data: salt + Data(code.utf8)))
    }
}

// MARK: - Encryption key

enum VaultKey {
    private static let account = "vaultKey"

    /// A random 256-bit AES key, created once and kept in the Keychain.
    static func load() -> SymmetricKey {
        if let data = Keychain.get(account) {
            return SymmetricKey(data: data)
        }
        let key = SymmetricKey(size: .bits256)
        Keychain.set(key.withUnsafeBytes { Data($0) }, for: account)
        return key
    }
}
