import Foundation
import AppKit

enum E621APIError: LocalizedError {
    case missingCredentials
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case decodingError(Error)
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "Please enter your e621 Username and API Key in Settings (⌘,) to manage favorites."
        case .invalidURL:
            return "Could not construct a valid e621 API URL."
        case .httpError(let code, let message):
            if code == 401 {
                return "Authentication failed (HTTP 401). Check your e621 Username and API Key in Settings."
            } else if code == 403 {
                return "Access denied (HTTP 403). Ensure your User-Agent and API credentials are valid."
            } else if code == 422 {
                return "Unprocessable request (HTTP 422): \(message)"
            }
            return "e621 API returned HTTP \(code): \(message)"
        case .decodingError(let err):
            return "Failed to parse response from e621: \(err.localizedDescription)"
        case .networkError(let err):
            return "Network error: \(err.localizedDescription)"
        }
    }
}

actor E621APIClient {
    static let shared = E621APIClient()

    private let session: URLSession
    private let mediaSession: URLSession
    private var lastRequestTime: ContinuousClock.Instant?
    private let minimumInterval: Duration = .milliseconds(500)

    private init() {
        let apiConfig = URLSessionConfiguration.default
        apiConfig.timeoutIntervalForRequest = 25
        apiConfig.httpMaximumConnectionsPerHost = 4
        self.session = URLSession(configuration: apiConfig)

        let mediaConfig = URLSessionConfiguration.default
        mediaConfig.timeoutIntervalForRequest = 30
        mediaConfig.httpMaximumConnectionsPerHost = 12
        self.mediaSession = URLSession(configuration: mediaConfig)
    }

    // MARK: - Rate Limiter

    private func throttleIfNeeded() async {
        let now = ContinuousClock.now
        if let last = lastRequestTime {
            let nextAllowed = last + minimumInterval
            if now < nextAllowed {
                lastRequestTime = nextAllowed
                try? await Task.sleep(for: nextAllowed - now)
                return
            }
        }
        lastRequestTime = now
    }

    // MARK: - Request Builder

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        method: String = "GET",
        requireAuth: Bool = false,
        formBody: [String: String]? = nil
    ) throws -> URLRequest {
        let settings = AppSettings.shared
        if requireAuth && !settings.hasCredentials {
            throw E621APIError.missingCredentials
        }

        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        var components = URLComponents(string: "https://\(settings.host.rawValue)\(cleanPath)")
        if !queryItems.isEmpty {
            components?.queryItems = queryItems
        }

        guard let url = components?.url else {
            throw E621APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(settings.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if settings.hasCredentials {
            let username = settings.username.trimmingCharacters(in: .whitespacesAndNewlines)
            let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let authString = "\(username):\(apiKey)"
            if let authData = authString.data(using: .utf8) {
                request.setValue("Basic \(authData.base64EncodedString())", forHTTPHeaderField: "Authorization")
            }
        }

        if let formBody = formBody {
            var bodyComponents = URLComponents()
            bodyComponents.queryItems = formBody.map { URLQueryItem(name: $0.key, value: $0.value) }
            request.httpBody = bodyComponents.percentEncodedQuery?.data(using: .utf8)
            request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }

        return request
    }

    private func performData(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        await throttleIfNeeded()
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw E621APIError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw E621APIError.httpError(statusCode: 0, message: "Invalid HTTP response")
        }

        if !(200...299).contains(http.statusCode) {
            var serverMsg = HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if let jsonObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let reason = jsonObj["reason"] as? String {
                    serverMsg = reason
                } else if let message = jsonObj["message"] as? String {
                    serverMsg = message
                }
            }
            throw E621APIError.httpError(statusCode: http.statusCode, message: serverMsg)
        }

        return (data, http)
    }

    // MARK: - API Endpoints

    func fetchPosts(tags: String, page: Int = 1, limit: Int = 75) async throws -> [E621Post] {
        var queryItems = [
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 320))),
            URLQueryItem(name: "page", value: String(max(page, 1))),
            URLQueryItem(name: "mode", value: "extended")
        ]
        let trimmedTags = tags.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTags.isEmpty {
            queryItems.append(URLQueryItem(name: "tags", value: trimmedTags))
        }

        let request = try makeRequest(path: "/posts.json", queryItems: queryItems)
        let (data, _) = try await performData(for: request)

        do {
            let decoded = try JSONDecoder().decode(PostsResponse.self, from: data)
            return decoded.posts
        } catch {
            throw E621APIError.decodingError(error)
        }
    }

    /// Fetches the authenticated user's favorites ordered by most recently favorited (`GET /favorites.json`)
    func fetchFavorites(page: Int = 1, limit: Int = 75) async throws -> [E621Post] {
        let queryItems = [
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 320))),
            URLQueryItem(name: "page", value: String(max(page, 1))),
            URLQueryItem(name: "mode", value: "extended")
        ]

        let request = try makeRequest(path: "/favorites.json", queryItems: queryItems, requireAuth: true)
        let (data, _) = try await performData(for: request)

        do {
            let decoded = try JSONDecoder().decode(PostsResponse.self, from: data)
            return decoded.posts.map { post in
                var copy = post
                copy.isFavorited = true
                return copy
            }
        } catch {
            throw E621APIError.decodingError(error)
        }
    }

    func fetchPost(id: Int) async throws -> E621Post {
        let request = try makeRequest(
            path: "/posts/\(id).json",
            queryItems: [URLQueryItem(name: "mode", value: "extended")]
        )
        let (data, _) = try await performData(for: request)
        do {
            let decoded = try JSONDecoder().decode(SinglePostResponse.self, from: data)
            return decoded.post
        } catch {
            throw E621APIError.decodingError(error)
        }
    }

    /// Adds a post to the authenticated user's favorites (`POST /favorites.json`)
    func addFavorite(postId: Int) async throws -> E621Post? {
        let request = try makeRequest(
            path: "/favorites.json",
            method: "POST",
            requireAuth: true,
            formBody: ["post_id": String(postId)]
        )
        do {
            let (data, _) = try await performData(for: request)
            if let wrapped = try? JSONDecoder().decode(SinglePostResponse.self, from: data) {
                return wrapped.post
            }
            if let direct = try? JSONDecoder().decode(E621Post.self, from: data) {
                return direct
            }
            return nil
        } catch let E621APIError.httpError(statusCode, message)
            where statusCode == 422 && message.localizedCaseInsensitiveContains("already favorited") {
            return nil
        }
    }

    /// Removes a post from the authenticated user's favorites (`DELETE /favorites/{post_id}.json`)
    func removeFavorite(postId: Int) async throws {
        let request = try makeRequest(
            path: "/favorites/\(postId).json",
            method: "DELETE",
            requireAuth: true
        )
        _ = try await performData(for: request)
    }

    /// Fetches tag autocomplete suggestions (`GET /tags/autocomplete.json`)
    func autocompleteTags(prefix: String) async throws -> [AutocompleteTag] {
        let clean = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else { return [] }

        let queryItems = [
            URLQueryItem(name: "search[name_matches]", value: clean),
            URLQueryItem(name: "expiry", value: "7")
        ]
        let request = try makeRequest(path: "/tags/autocomplete.json", queryItems: queryItems)
        let (data, _) = try await performData(for: request)
        do {
            return try JSONDecoder().decode([AutocompleteTag].self, from: data)
        } catch {
            return []
        }
    }

    /// Fetches pool metadata (`GET /pools/{id}.json`)
    func fetchPool(id: Int) async throws -> E621Pool {
        let request = try makeRequest(path: "/pools/\(id).json")
        let (data, _) = try await performData(for: request)
        do {
            return try JSONDecoder().decode(E621Pool.self, from: data)
        } catch {
            throw E621APIError.decodingError(error)
        }
    }

    /// Fetches multiple pools by their IDs in a single API call (`GET /pools.json?search[id]=...`)
    func fetchPoolsByIds(_ ids: [Int]) async throws -> [E621Pool] {
        guard !ids.isEmpty else { return [] }
        let idList = ids.map(String.init).joined(separator: ",")
        let queryItems = [
            URLQueryItem(name: "search[id]", value: idList),
            URLQueryItem(name: "limit", value: String(min(max(ids.count, 1), 100)))
        ]
        let request = try makeRequest(path: "/pools.json", queryItems: queryItems)
        let (data, _) = try await performData(for: request)
        do {
            return try JSONDecoder().decode([E621Pool].self, from: data)
        } catch {
            throw E621APIError.decodingError(error)
        }
    }

    /// Searches and lists pools (`GET /pools.json`)
    func fetchPools(
        nameQuery: String = "",
        category: PoolCategoryFilter = .all,
        order: PoolSortOrder = .updatedAt,
        page: Int = 1,
        limit: Int = 40
    ) async throws -> [E621Pool] {
        var queryItems = [
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 100))),
            URLQueryItem(name: "page", value: String(max(page, 1))),
            URLQueryItem(name: "search[order]", value: order.rawValue)
        ]

        let trimmedName = nameQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            queryItems.append(URLQueryItem(name: "search[name_matches]", value: trimmedName))
        }

        if let categoryVal = category.apiValue {
            queryItems.append(URLQueryItem(name: "search[category]", value: categoryVal))
        }

        let request = try makeRequest(path: "/pools.json", queryItems: queryItems)
        let (data, _) = try await performData(for: request)
        do {
            return try JSONDecoder().decode([E621Pool].self, from: data)
        } catch {
            throw E621APIError.decodingError(error)
        }
    }

    /// Tests whether the configured Username and API Key authenticate properly
    func verifyCredentials() async throws -> Int {
        let settings = AppSettings.shared
        guard settings.hasCredentials else {
            throw E621APIError.missingCredentials
        }
        let request = try makeRequest(
            path: "/favorites.json",
            queryItems: [
                URLQueryItem(name: "limit", value: "1"),
                URLQueryItem(name: "mode", value: "extended")
            ],
            requireAuth: true
        )
        let (data, _) = try await performData(for: request)
        let decoded = try? JSONDecoder().decode(PostsResponse.self, from: data)
        return decoded?.posts.count ?? 1
    }

    /// Downloads raw media data concurrently with the proper User-Agent header
    nonisolated func downloadMediaData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue(AppSettings.shared.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await mediaSession.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw E621APIError.httpError(statusCode: http.statusCode, message: "Failed to download media")
        }
        return data
    }
}
