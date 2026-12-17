import CryptoKit
import Foundation
import Security

nonisolated struct VaultError: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        SecCopyErrorMessageString(status, nil) as String?
    }
}

nonisolated struct Vault: Sendable {
    private let key: SymmetricKey

    init() throws {
        let item: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Bundle.main.bundleIdentifier!,
            kSecAttrAccount: "history",
        ]

        var found: CFTypeRef?
        let status = SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)

        switch status {
        case errSecSuccess:
            key = SymmetricKey(data: found as! Data)

        case errSecItemNotFound:
            let fresh = SymmetricKey(size: .bits256)
            let secret = fresh.withUnsafeBytes { Data($0) }
            let added = SecItemAdd(item.merging([kSecValueData: secret, kSecAttrLabel: "Clipboard history key"]) { $1 } as CFDictionary, nil)

            guard added == errSecSuccess else { throw VaultError(status: added) }
            key = fresh

        default:
            throw VaultError(status: status)
        }
    }

    func seal(_ data: Data) throws -> Data {
        try AES.GCM.seal(data, using: key).combined!
    }

    func open(_ data: Data) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }
}
