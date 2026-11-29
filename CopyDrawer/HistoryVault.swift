import CryptoKit
import Foundation
import LocalAuthentication
import Security

enum HistoryVaultError: Error {
    case canceled
    case authenticationFailed
    case authenticationUnavailable
    case corrupt
    case verificationFailed
    case keyMissing
    case io
}

/// AES-GCM encryption for history at rest. The key lives in the keychain
/// (this-device, when unlocked) without a biometry ACL, so an enrollment
/// change cannot destroy the key. Touch ID / password is an app-level gate.
enum HistoryVault {

    static let magic = Data("CDV1".utf8)
    static let encryptedFileName = "history.json.enc"
    static let backupFileName = "history.json.bak"
    static let keyService = "com.amrkz.copydrawer.history"
    static let keyAccount = "aes-gcm-256"

    // MARK: - Crypto (key is injected so the harness can test without Keychain)

    static func seal(_ plaintext: Data, key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.seal(plaintext, using: key)
        guard let combined = box.combined else { throw HistoryVaultError.corrupt }
        return magic + combined
    }

    static func open(_ blob: Data, key: SymmetricKey) throws -> Data {
        guard blob.starts(with: magic), blob.count > magic.count + 28 else {
            throw HistoryVaultError.corrupt
        }
        let combined = Data(blob.dropFirst(magic.count))
        let box = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(box, using: key)
    }

    /// Write ciphertext, then read it back and require a byte-identical decrypt
    /// before the destination path is replaced. On failure the previous
    /// destination (if any) is left untouched.
    static func writeEncryptedAtomically(
        plaintext: Data,
        to encURL: URL,
        key: SymmetricKey,
        fm: FileManager = .default
    ) throws {
        let sealed = try seal(plaintext, key: key)
        let tmp = encURL.appendingPathExtension("tmp")
        try sealed.write(to: tmp, options: .atomic)
        do {
            let roundtrip = try open(Data(contentsOf: tmp), key: key)
            guard roundtrip == plaintext else { throw HistoryVaultError.verificationFailed }
            if fm.fileExists(atPath: encURL.path) {
                _ = try fm.replaceItemAt(encURL, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: encURL)
            }
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
    }

    static func writePlaintextAtomically(_ plaintext: Data, to url: URL, fm: FileManager = .default) throws {
        let tmp = url.appendingPathExtension("tmp")
        try plaintext.write(to: tmp, options: .atomic)
        let roundtrip = try Data(contentsOf: tmp)
        guard roundtrip == plaintext else {
            try? fm.removeItem(at: tmp)
            throw HistoryVaultError.verificationFailed
        }
        if fm.fileExists(atPath: url.path) {
            _ = try fm.replaceItemAt(url, withItemAt: tmp)
        } else {
            try fm.moveItem(at: tmp, to: url)
        }
    }

    /// After a verified encrypted file exists, retire `history.json` to `.bak`.
    /// If the rename fails, both files may remain; the caller prefers `.enc`.
    static func enableEncryption(
        plaintextURL: URL,
        encryptedURL: URL,
        backupURL: URL,
        plaintext: Data,
        key: SymmetricKey,
        fm: FileManager = .default
    ) throws {
        try writeEncryptedAtomically(plaintext: plaintext, to: encryptedURL, key: key)
        guard fm.fileExists(atPath: plaintextURL.path) else { return }
        if fm.fileExists(atPath: backupURL.path) {
            try fm.removeItem(at: backupURL)
        }
        try fm.moveItem(at: plaintextURL, to: backupURL)
    }

    /// After a verified plaintext file exists, remove the encrypted file.
    static func disableEncryption(
        plaintextURL: URL,
        encryptedURL: URL,
        plaintext: Data,
        fm: FileManager = .default
    ) throws {
        try writePlaintextAtomically(plaintext, to: plaintextURL, fm: fm)
        if fm.fileExists(atPath: encryptedURL.path) {
            try fm.removeItem(at: encryptedURL)
        }
    }

    // MARK: - Keychain

    static func loadKey() -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keyService,
            kSecAttrAccount as String: keyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, data.count == 32 else {
            return nil
        }
        return SymmetricKey(data: data)
    }

    static func storeKey(_ key: SymmetricKey) throws {
        let data = key.withUnsafeBytes { Data($0) }
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keyService,
            kSecAttrAccount as String: keyAccount
        ]
        SecItemDelete(deleteQuery as CFDictionary)
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keyService,
            kSecAttrAccount as String: keyAccount,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: data
        ]
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw HistoryVaultError.io }
    }

    static func loadOrCreateKey() throws -> SymmetricKey {
        if let existing = loadKey() { return existing }
        let key = SymmetricKey(size: .bits256)
        try storeKey(key)
        return key
    }

    // MARK: - LocalAuthentication gate

    /// Touch ID when the Mac has it, otherwise the Mac login password.
    static func authenticate(reason: String) async -> Result<Void, HistoryVaultError> {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return .failure(.authenticationUnavailable)
        }
        do {
            let ok = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            return ok ? .success(()) : .failure(.authenticationFailed)
        } catch let err as LAError where err.code == .userCancel || err.code == .appCancel || err.code == .systemCancel {
            return .failure(.canceled)
        } catch {
            return .failure(.authenticationFailed)
        }
    }
}
