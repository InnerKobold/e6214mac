import Foundation
import Security
import Combine

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard
    private let keychainService = "com.evanlands.E621Browser"
    private let keychainAccount = "e621_api_key"

    @Published var username: String {
        didSet {
            defaults.set(username.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "e621_username")
        }
    }

    @Published var apiKey: String {
        didSet {
            let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            saveAPIKeyToKeychain(trimmed)
        }
    }

    @Published var host: E621Host {
        didSet {
            defaults.set(host.rawValue, forKey: "e621_host")
        }
    }

    @Published var postsPerPage: Int {
        didSet {
            defaults.set(postsPerPage, forKey: "e621_posts_per_page")
        }
    }

    @Published var useSampleForViewing: Bool {
        didSet {
            defaults.set(useSampleForViewing, forKey: "e621_use_sample")
        }
    }

    @Published var downloadDirectoryPath: String {
        didSet {
            defaults.set(downloadDirectoryPath, forKey: "e621_download_dir")
        }
    }

    @Published var savedSearches: [String] {
        didSet {
            defaults.set(savedSearches, forKey: "e621_saved_searches")
        }
    }

    var hasCredentials: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var userAgent: String {
        let userPart = username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "anonymous_mac_user"
            : username.trimmingCharacters(in: .whitespacesAndNewlines)
        return "E621MacBrowser/1.0 (by \(userPart) on e621)"
    }

    var downloadDirectoryURL: URL {
        if !downloadDirectoryPath.isEmpty {
            let url = URL(fileURLWithPath: (downloadDirectoryPath as NSString).expandingTildeInPath)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    private init() {
        self.username = defaults.string(forKey: "e621_username") ?? ""
        if let rawHost = defaults.string(forKey: "e621_host"),
           let parsedHost = E621Host(rawValue: rawHost) {
            self.host = parsedHost
        } else {
            self.host = .e621
        }
        let savedLimit = defaults.integer(forKey: "e621_posts_per_page")
        self.postsPerPage = savedLimit > 0 ? savedLimit : 75
        if defaults.object(forKey: "e621_use_sample") != nil {
            self.useSampleForViewing = defaults.bool(forKey: "e621_use_sample")
        } else {
            self.useSampleForViewing = true
        }
        let defaultDownloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? "~/Downloads"
        self.downloadDirectoryPath = defaults.string(forKey: "e621_download_dir") ?? defaultDownloads
        self.savedSearches = defaults.stringArray(forKey: "e621_saved_searches") ?? [
            "order:rank",
            "order:favcount rating:s",
            "animated"
        ]
        self.apiKey = ""
        self.apiKey = loadAPIKeyFromKeychain()
    }

    func toggleSavedSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let idx = savedSearches.firstIndex(of: trimmed) {
            savedSearches.remove(at: idx)
        } else {
            savedSearches.insert(trimmed, at: 0)
        }
    }

    func isSavedSearch(_ query: String) -> Bool {
        savedSearches.contains(query.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: - Keychain Operations

    private func saveAPIKeyToKeychain(_ key: String) {
        let data = Data(key.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)

        if !key.isEmpty {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            let status = SecItemAdd(addQuery as CFDictionary, nil)
            if status != errSecSuccess {
                defaults.set(key, forKey: "e621_api_key_fallback")
            } else {
                defaults.removeObject(forKey: "e621_api_key_fallback")
            }
        } else {
            defaults.removeObject(forKey: "e621_api_key_fallback")
        }
    }

    private func loadAPIKeyFromKeychain() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let str = String(data: data, encoding: .utf8) {
            return str
        }
        return defaults.string(forKey: "e621_api_key_fallback") ?? ""
    }
}
