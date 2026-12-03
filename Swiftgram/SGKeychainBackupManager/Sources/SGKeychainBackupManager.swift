import Foundation
import Security

public enum KeychainError: Error {
    case unknown(OSStatus)
}

/// Keeps the backups of the sessions in the Keychain, which survives deleting the app.
///
/// The service name is the same for every install. It used to contain the bundle identifier, and a signing service that
/// changes the identifier on every install hid the backup of the previous install. Backups written under the old names
/// are still found, listed and removed together with the new ones.
public class KeychainBackupManager {
    public static let shared = KeychainBackupManager()
    private let service = "ayugram.sessionsbackup"
    private let legacySuffix = ".sessionsbackup"

    private init() {}

    private func isBackupService(_ name: String?) -> Bool {
        guard let name else {
            return false
        }
        return name == self.service || name.hasSuffix(self.legacySuffix)
    }

    /// Every backup item the app can see, with the service it was stored under.
    private func allItems(returnData: Bool) throws -> [(service: String, account: String, data: Data?)] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: returnData,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return []
        }
        guard status == errSecSuccess, let items = result as? [[String: Any]] else {
            throw KeychainError.unknown(status)
        }
        var found: [(service: String, account: String, data: Data?)] = []
        for item in items {
            let name = item[kSecAttrService as String] as? String
            guard self.isBackupService(name), let name, let account = item[kSecAttrAccount as String] as? String else {
                continue
            }
            found.append((name, account, item[kSecValueData as String] as? Data))
        }
        return found
    }

    // MARK: - Save Credentials
    public func saveSession(id: String, _ session: Data) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: self.service,
            kSecAttrAccount as String: id,
            kSecValueData as String: session,
            // After the first unlock, so a copy can also be made while the phone is locked in the background.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(query as CFDictionary, nil)

        if status == errSecDuplicateItem {
            let updateQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: self.service,
                kSecAttrAccount as String: id
            ]
            let attributesToUpdate: [String: Any] = [
                kSecValueData as String: session,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
            ]
            let updateStatus = SecItemUpdate(updateQuery as CFDictionary, attributesToUpdate as CFDictionary)
            if updateStatus != errSecSuccess {
                throw KeychainError.unknown(updateStatus)
            }
        } else if status != errSecSuccess {
            throw KeychainError.unknown(status)
        }
    }

    // MARK: - Delete Credentials
    public func deleteSession(for id: String) throws {
        for item in try self.allItems(returnData: false) where item.account == id {
            try self.delete(service: item.service, account: item.account)
        }
    }

    // MARK: - Retrieve All Accounts
    public func getAllSessons() throws -> [Data] {
        return try self.allItems(returnData: true).compactMap { $0.data }
    }

    // MARK: - Delete All Sessions
    public func deleteAllSessions() throws {
        for item in try self.allItems(returnData: false) {
            try self.delete(service: item.service, account: item.account)
        }
    }

    private func delete(service: String, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw KeychainError.unknown(status)
        }
    }
}
