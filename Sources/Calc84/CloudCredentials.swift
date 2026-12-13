#if os(iOS)
import Foundation
import Security
import CalcCore

struct CloudLogin: Codable, Sendable {
    let email: String
    // MEGA session or Koofr app password.
    let secret: String
    var appKey: String? = nil
    // Older Keychain entries decode with no approval. A new sign-in never
    // inherits the old entry's permission, even when using the same address.
    var connectionID: UUID? = UUID()
    var approvedLibraryID: UUID? = nil

    func permitsUpload(to provider: CloudProvider, libraryID: UUID?) -> Bool {
        guard let libraryID, connectionID != nil else { return false }
        return CloudProvider.backupProviders.contains(provider) && approvedLibraryID == libraryID
    }
}

/// Only the non-secret parts of the sign-in needed for the confirmation.
struct CloudUploadDestination: Equatable {
    let provider: CloudProvider
    let email: String
    let connectionID: UUID?
    let libraryID: UUID
}

struct CloudCredentials {
    var service = (Bundle.main.bundleIdentifier ?? "studio.n3mo.calc84") + ".cloud.v1"
    private func query(_ provider: CloudProvider) -> [String: Any] {
        query(account: provider.rawValue)
    }
    private func query(account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrSynchronizable as String: false]
    }
    func load(_ provider: CloudProvider) throws -> CloudLogin? {
        var request = query(provider)
        request[kSecReturnData as String] = true; request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw CloudError.authentication }
        return try JSONDecoder().decode(CloudLogin.self, from: data)
    }
    func save(_ login: CloudLogin, for provider: CloudProvider) throws {
        let update: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(login),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query(provider) as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var request = query(provider); update.forEach { request[$0.key] = $0.value }
            status = SecItemAdd(request as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw CloudError.authentication }
    }
    func remove(_ provider: CloudProvider) throws {
        try remove(account: provider.rawValue)
    }
    private func remove(account: String) throws {
        let status = SecItemDelete(query(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CloudError.authentication }
    }

    // Migration only. Delete this app's obsolete local record without ever
    // loading its password or contacting the former service.
    func removeRetiredConnection(defaults: UserDefaults) throws {
        let account = "blomp"
        try remove(account: account)
        defaults.removeObject(forKey: "cloudReceipt." + account)
    }

    func approve(_ destination: CloudUploadDestination) throws {
        guard CloudProvider.backupProviders.contains(destination.provider),
              var login = try load(destination.provider),
              login.connectionID == destination.connectionID, login.email == destination.email
        else { throw CloudError.configuration }
        if login.connectionID == nil { login.connectionID = UUID() }
        login.approvedLibraryID = destination.libraryID
        try save(login, for: destination.provider)
    }
}
#endif
