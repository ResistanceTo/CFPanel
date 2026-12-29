import Foundation
import Security

/// One secret in secure storage. Tests use an in-memory implementation.
nonisolated protocol SecureItem: Sendable {
    func read() throws -> Data?
    func write(_ data: Data) throws
    func delete() throws
}

/// A Keychain item that stays on this device and is readable only while it is unlocked.
nonisolated struct KeychainItem: SecureItem {
    let service: String
    var account = "primary"
    /// Early versions saved a synced item. Reading and deleting must find it as well.
    var includesSyncedItems = false

    func read() throws -> Data? {
        var query = query
        query[kSecMatchLimit] = kSecMatchLimitOne
        query[kSecReturnData] = true

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data else { throw KeychainError.invalidPayload }
            return data
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unhandled(status)
        }
    }

    func write(_ data: Data) throws {
        let attributes: [CFString: Any] = [
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData: data
        ]
        // Update in place first, so a failed save never leaves the user without the last good secret.
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw KeychainError.unhandled(status)
        }
    }

    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandled(status)
        }
    }

    private var query: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecAttrSynchronizable: includesSyncedItems ? kSecAttrSynchronizableAny : kCFBooleanFalse as Any
        ]
    }
}

nonisolated enum KeychainError: LocalizedError, Equatable {
    case invalidPayload
    case unhandled(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidPayload:
            "The saved Cloudflare credentials are invalid."
        case .unhandled(let status):
            "Keychain operation failed with status \(status)."
        }
    }
}
