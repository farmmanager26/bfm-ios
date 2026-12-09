import Foundation
import CryptoKit

/// Local 4-digit PIN (Android: users.pinCode + usePinLogin). The PIN is never stored in clear text:
/// the Keychain keeps "salt:sha256(salt + pin)" per Firebase uid.
enum PinStore {
    private static func account(_ uid: String) -> String { "pin-" + uid }
    private static let lastUidKey = "bfm.lastUid"

    static var lastUid: String? {
        get { UserDefaults.standard.string(forKey: lastUidKey) }
        set { UserDefaults.standard.set(newValue, forKey: lastUidKey) }
    }

    static func isEnabled(uid: String) -> Bool {
        KeychainStore.load(account: account(uid)) != nil
    }

    static func set(_ pin: String, uid: String) {
        let salt = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        let value = salt + ":" + hash(pin, salt: salt)
        KeychainStore.save(Data(value.utf8), account: account(uid))
    }

    static func verify(_ pin: String, uid: String) -> Bool {
        guard let data = KeychainStore.load(account: account(uid)),
              let stored = String(data: data, encoding: .utf8) else { return false }
        let parts = stored.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return false }
        return hash(pin, salt: parts[0]) == parts[1]
    }

    static func clear(uid: String) {
        KeychainStore.delete(account: account(uid))
    }

    private static func hash(_ pin: String, salt: String) -> String {
        SHA256.hash(data: Data((salt + pin).utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
