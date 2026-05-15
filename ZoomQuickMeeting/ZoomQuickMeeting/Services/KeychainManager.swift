import Foundation
import Security

enum KeychainError: LocalizedError {
    case duplicateItem
    case itemNotFound
    case unexpectedData
    case unhandledError(OSStatus)

    var errorDescription: String? {
        switch self {
        case .duplicateItem: return "Keychain item already exists"
        case .itemNotFound: return "Keychain item not found"
        case .unexpectedData: return "Unexpected data format in Keychain"
        case .unhandledError(let status): return "Keychain error: \(status)"
        }
    }
}

// @unchecked Sendable: Keychain API потокобезопасен на уровне ОС;
// cachedToken защищён NSLock.
final class KeychainManager: @unchecked Sendable {
    static let shared = KeychainManager()

    private let service = "com.zoomquickmeeting.app"
    private let tokenDataKey = "zoom_token_data"

    // In-memory кэш: Keychain читается только один раз за сессию.
    // Устраняет повторные системные диалоги «разрешить доступ к Keychain».
    private let lock = NSLock()
    private var cachedToken: OAuthToken?

    private init() {}

    func saveToken(_ token: OAuthToken) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(token)
        try save(data: data, forKey: tokenDataKey)
        lock.withLock { cachedToken = token }
    }

    func loadToken() throws -> OAuthToken {
        // Возвращаем кэш без обращения к Keychain
        if let cached = lock.withLock({ cachedToken }) {
            return cached
        }
        let data = try load(forKey: tokenDataKey)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let token = try decoder.decode(OAuthToken.self, from: data)
        lock.withLock { cachedToken = token }
        return token
    }

    func deleteToken() throws {
        lock.withLock { cachedToken = nil }
        try delete(forKey: tokenDataKey)
    }

    func hasToken() -> Bool {
        (try? loadToken()) != nil
    }

    // MARK: - Private Keychain operations

    private func save(data: Data, forKey key: String) throws {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key
        ]

        // SecAccessCreate с nil trustedApplications разрешает доступ любому приложению
        // без системного диалога «введите пароль связки ключей».
        // Это устраняет повторный запрос при каждом запуске из Xcode (разная подпись бинаря).
        // Для релиза с Developer ID проблема исчезает сама — подпись стабильна.
        var access: SecAccess?
        if SecAccessCreate("Zoom Quick Meeting" as CFString, nil, &access) == errSecSuccess,
           let access {
            query[kSecAttrAccess] = access
        }

        var status = SecItemUpdate(
            [kSecClass: kSecClassGenericPassword,
             kSecAttrService: service,
             kSecAttrAccount: key] as CFDictionary,
            [kSecValueData: data] as CFDictionary
        )

        if status == errSecItemNotFound {
            query[kSecValueData] = data
            status = SecItemAdd(query as CFDictionary, nil)
        }

        guard status == errSecSuccess else {
            throw KeychainError.unhandledError(status)
        }
    }

    private func load(forKey key: String) throws -> Data {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess else {
            throw status == errSecItemNotFound
                ? KeychainError.itemNotFound
                : KeychainError.unhandledError(status)
        }

        guard let data = result as? Data else {
            throw KeychainError.unexpectedData
        }
        return data
    }

    private func delete(forKey key: String) throws {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandledError(status)
        }
    }
}
