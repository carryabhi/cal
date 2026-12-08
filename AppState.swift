import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published private(set) var hasPasscode: Bool
    /// Non-nil only while the vault is unlocked. Dropping it clears decrypted data from memory.
    @Published private(set) var vault: VaultStore?

    init() {
        // Keychain items survive deleting the app. On a fresh install, wipe any
        // leftovers so an old secret code does not carry over.
        let launchedKey = "didLaunchBefore"
        if !UserDefaults.standard.bool(forKey: launchedKey) {
            Keychain.deleteAll()
            UserDefaults.standard.set(true, forKey: launchedKey)
        }
        // Default secret: type 8+8 and press = to open the vault.
        if !Passcode.isSet {
            Passcode.set(Passcode.defaultCode)
        }
        hasPasscode = true
    }

    func setPasscode(_ code: String) {
        Passcode.set(code)
        hasPasscode = true
    }

    /// Called when "=" is pressed. Returns true (and opens the vault) if the
    /// keys typed since the last clear match the secret code.
    func tryUnlock(with keys: String) -> Bool {
        guard keys.count >= 2, Passcode.verify(keys) else { return false }
        vault = VaultStore()
        return true
    }

    func lock() {
        vault = nil
    }
}
