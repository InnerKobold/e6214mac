import Foundation
import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers

enum SidebarDestination: Hashable {
    case browse
    case favorites
    case followedTags
    case pools
    case followedPools
    case poolDownloader
    case massDownloader
    case savedSearch(String)
}

@MainActor
final class BrowserViewModel: ObservableObject {
    @Published var sidebarSelection: SidebarDestination? = .browse {
        didSet {
            if sidebarSelection != oldValue {
                handleSidebarChange()
            }
        }
    }

    @Published var searchText: String = ""
    @Published var ratingFilter: PostRatingFilter = AppSettings.shared.browsingRatingFilter {
        didSet {
            if sidebarSelection != .favorites {
                AppSettings.shared.browsingRatingFilter = ratingFilter
            }
        }
    }
    @Published var sortOrder: PostSortOrder = AppSettings.shared.defaultSortOrder
    @Published var layoutMode: BrowseLayoutMode = AppSettings.shared.browseLayoutMode {
        didSet {
            AppSettings.shared.browseLayoutMode = layoutMode
        }
    }
    @Published var currentPage: Int = 1
    @Published var thumbnailSize: Double = AppSettings.shared.thumbnailSize {
        didSet {
            AppSettings.shared.thumbnailSize = thumbnailSize
        }
    }

    @Published var rawPosts: [E621Post] = []
    @Published var posts: [E621Post] = []
    @Published var scrollResetToken: Int = 0
    @Published var hiddenByBlacklistCount: Int = 0
    @Published var selectedPost: E621Post?
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var statusToast: String?

    // Tag Autocomplete
    @Published var autocompleteSuggestions: [AutocompleteTag] = []
    private var autocompleteTask: Task<Void, Never>?

    // Pool details cache for selected post
    @Published var loadedPools: [Int: E621Pool] = [:]
    @Published var requestedPoolIdToOpen: Int? = nil
    @Published var requestedTagToFollow: String? = nil
    @Published var requestedPoolToFollow: E621Pool? = nil
    @Published var requestedPoolIdToFollow: Int? = nil
    @Published var requestedPoolForDownloader: E621Pool? = nil
    @Published var requestedPoolIdForDownloader: Int? = nil

    // Track in-flight favorite requests by post ID
    @Published var favoritingPostIds: Set<Int> = []
    @Published var isDownloading: Bool = false
    @Published var showSettingsSheet: Bool = false

    private var fetchTask: Task<Void, Never>?
    private var hasPerformedInitialLoad: Bool = false
    private var cancellables = Set<AnyCancellable>()

    var isUsingRecentlyFavoritedOrder: Bool {
        guard case .favorites = sidebarSelection else { return false }
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedSearch.isEmpty else { return false }
        if AppSettings.shared.host == .e621 && ratingFilter != .all {
            return false
        }
        return true
    }

    var effectiveQuery: String {
        var parts: [String] = []

        if case .favorites = sidebarSelection {
            let user = AppSettings.shared.username.trimmingCharacters(in: .whitespacesAndNewlines)
            if !user.isEmpty {
                parts.append("fav:\(user)")
            }
        }

        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSearch.isEmpty {
            parts.append(trimmedSearch)
        }

        if AppSettings.shared.host == .e926 {
            if !trimmedSearch.contains("rating:") {
                parts.append("rating:s")
            }
        } else if let ratingTag = ratingFilter.tagQuery, !trimmedSearch.contains("rating:") {
            parts.append(ratingTag)
        }

        if sidebarSelection != .favorites,
           let sortTag = sortOrder.tagQuery,
           !trimmedSearch.contains("order:") {
            parts.append(sortTag)
        }

        return parts.joined(separator: " ")
    }

    init() {
        Publishers.CombineLatest(
            AppSettings.shared.$blacklistedTags,
            AppSettings.shared.$blacklistEnabled
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _ in
            self?.applyBlacklistFilter()
        }
        .store(in: &cancellables)
    }

    func applyBlacklistFilter() {
        let filtered = rawPosts.filter { !AppSettings.shared.isPostBlacklisted($0) }
        posts = filtered
        hiddenByBlacklistCount = max(0, rawPosts.count - filtered.count)

        if let currentSelected = selectedPost {
            if let updated = filtered.first(where: { $0.id == currentSelected.id }) {
                selectedPost = updated
            } else if AppSettings.shared.isPostBlacklisted(currentSelected) {
                selectedPost = filtered.first
            }
        }
    }

    func ensureInitialLoad() async {
        guard !hasPerformedInitialLoad else { return }
        hasPerformedInitialLoad = true
        await loadPosts(resetPage: true)
    }

    private func handleSidebarChange() {
        switch sidebarSelection {
        case .browse:
            ratingFilter = AppSettings.shared.browsingRatingFilter
            Task { await loadPosts(resetPage: true) }
        case .favorites:
            searchText = ""
            ratingFilter = .all
            Task { await loadPosts(resetPage: true) }
        case .savedSearch(let query):
            searchText = query
            Task { await loadPosts(resetPage: true) }
        case .followedTags, .pools, .followedPools, .poolDownloader, .massDownloader, .none:
            break
        }
    }

    func performSearch() {
        autocompleteSuggestions = []
        Task {
            await loadPosts(resetPage: true)
        }
    }

    func searchForTag(_ tag: String) {
        if sidebarSelection != .browse {
            sidebarSelection = .browse
        }
        searchText = tag
        autocompleteSuggestions = []
        Task {
            await loadPosts(resetPage: true)
        }
    }

    func appendTagToSearch(_ tag: String, negated: Bool = false) {
        let token = negated ? "-\(tag)" : tag
        let currentTokens = searchText.split(separator: " ").map(String.init)
        if !currentTokens.contains(token) {
            searchText = (currentTokens + [token]).joined(separator: " ")
        }
        autocompleteSuggestions = []
        Task {
            await loadPosts(resetPage: true)
        }
    }

    func updateAutocomplete(for fullInput: String) {
        autocompleteTask?.cancel()
        let tokens = fullInput.split(separator: " ", omittingEmptySubsequences: false)
        guard let lastToken = tokens.last else {
            autocompleteSuggestions = []
            return
        }
        var prefix = String(lastToken)
        if prefix.hasPrefix("-") || prefix.hasPrefix("~") {
            prefix.removeFirst()
        }
        if prefix.count < 2 || prefix.contains(":") {
            autocompleteSuggestions = []
            return
        }

        autocompleteTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            if let results = try? await E621APIClient.shared.autocompleteTags(prefix: prefix),
               !Task.isCancelled {
                self.autocompleteSuggestions = Array(results.prefix(8))
            }
        }
    }

    func applyAutocompleteTag(_ tag: AutocompleteTag) {
        var tokens = searchText.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        if tokens.isEmpty {
            searchText = tag.name + " "
        } else {
            let last = tokens.removeLast()
            let prefixSymbol = last.hasPrefix("-") ? "-" : (last.hasPrefix("~") ? "~" : "")
            tokens.append(prefixSymbol + tag.name)
            searchText = tokens.joined(separator: " ") + " "
        }
        autocompleteSuggestions = []
    }

    func loadPosts(resetPage: Bool = false) async {
        fetchTask?.cancel()
        if resetPage {
            currentPage = 1
        }

        if case .favorites = sidebarSelection, !AppSettings.shared.hasCredentials {
            rawPosts = []
            posts = []
            hiddenByBlacklistCount = 0
            selectedPost = nil
            isLoading = false
            errorMessage = "Enter your e621 Username and API Key in Settings (⌘,) to browse your Favorites."
            return
        }

        isLoading = true
        errorMessage = nil
        let useFavoritesEndpoint = isUsingRecentlyFavoritedOrder
        let query = effectiveQuery
        let page = currentPage
        let limit = AppSettings.shared.postsPerPage

        let task = Task {
            do {
                let fetched: [E621Post]
                if useFavoritesEndpoint {
                    let rawFavorites = try await E621APIClient.shared.fetchFavorites(page: page, limit: limit)
                    if AppSettings.shared.host == .e926 {
                        fetched = rawFavorites.filter { $0.rating.lowercased() == "s" }
                    } else {
                        fetched = rawFavorites
                    }
                } else {
                    fetched = try await E621APIClient.shared.fetchPosts(tags: query, page: page, limit: limit)
                }
                guard !Task.isCancelled else { return }
                self.rawPosts = fetched
                self.applyBlacklistFilter()
                self.scrollResetToken &+= 1
                if let currentSelected = self.selectedPost,
                   let updated = self.posts.first(where: { $0.id == currentSelected.id }) {
                    self.selectedPost = updated
                } else {
                    self.selectedPost = self.posts.first
                }
                self.isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
        fetchTask = task
        await task.value
    }

    func nextPage() {
        guard !isLoading && !rawPosts.isEmpty else { return }
        currentPage += 1
        Task { await loadPosts(resetPage: false) }
    }

    func previousPage() {
        guard !isLoading && currentPage > 1 else { return }
        currentPage -= 1
        Task { await loadPosts(resetPage: false) }
    }

    var selectedPostIndex: Int? {
        guard let current = selectedPost else { return nil }
        return posts.firstIndex(where: { $0.id == current.id })
    }

    func selectNextPost() {
        guard !posts.isEmpty else { return }
        if let current = selectedPost,
           let idx = posts.firstIndex(where: { $0.id == current.id }),
           idx + 1 < posts.count {
            selectedPost = posts[idx + 1]
        } else {
            selectedPost = posts.first
        }
    }

    func selectPreviousPost() {
        guard !posts.isEmpty else { return }
        if let current = selectedPost,
           let idx = posts.firstIndex(where: { $0.id == current.id }),
           idx > 0 {
            selectedPost = posts[idx - 1]
        } else {
            selectedPost = posts.last
        }
    }

    // MARK: - Favoriting

    func toggleFavorite(for post: E621Post) {
        guard !favoritingPostIds.contains(post.id) else { return }

        guard AppSettings.shared.hasCredentials else {
            showToast("Set your e621 Username & API Key in Settings (⌘,) to favorite posts.")
            showSettingsSheet = true
            return
        }

        let targetState = !post.isFavorited
        favoritingPostIds.insert(post.id)

        // Optimistic update
        updatePostInState(id: post.id, isFavorited: targetState, favDelta: targetState ? 1 : -1)

        Task {
            defer {
                favoritingPostIds.remove(post.id)
            }
            do {
                if targetState {
                    if let updatedPost = try await E621APIClient.shared.addFavorite(postId: post.id) {
                        replacePostInState(with: updatedPost, forceFavorited: true)
                    }
                    showToast("Added post #\(post.id) to favorites ♥")
                } else {
                    try await E621APIClient.shared.removeFavorite(postId: post.id)
                    showToast("Removed post #\(post.id) from favorites")
                }
            } catch {
                // Revert optimistic change
                updatePostInState(id: post.id, isFavorited: !targetState, favDelta: targetState ? -1 : 1)
                errorMessage = error.localizedDescription
            }
        }
    }

    private func updatePostInState(id: Int, isFavorited: Bool, favDelta: Int) {
        if let rawIdx = rawPosts.firstIndex(where: { $0.id == id }) {
            rawPosts[rawIdx].isFavorited = isFavorited
            rawPosts[rawIdx].favCount = max(0, rawPosts[rawIdx].favCount + favDelta)
        }
        if let idx = posts.firstIndex(where: { $0.id == id }) {
            posts[idx].isFavorited = isFavorited
            posts[idx].favCount = max(0, posts[idx].favCount + favDelta)
            PostQuickLookManager.shared.updateHoveredPostModel(posts[idx])
        }
        if selectedPost?.id == id {
            selectedPost?.isFavorited = isFavorited
            if let currentFavs = selectedPost?.favCount {
                selectedPost?.favCount = max(0, currentFavs + favDelta)
            }
            if let sel = selectedPost {
                PostQuickLookManager.shared.updateHoveredPostModel(sel)
            }
        }
        if var qlPost = PostQuickLookManager.shared.activePost, qlPost.id == id {
            qlPost.isFavorited = isFavorited
            qlPost.favCount = max(0, qlPost.favCount + favDelta)
            PostQuickLookManager.shared.updateHoveredPostModel(qlPost)
        }
    }

    private func replacePostInState(with updated: E621Post, forceFavorited: Bool? = nil) {
        var mod = updated
        if let forceFavorited {
            mod.isFavorited = forceFavorited
        }
        if let rawIdx = rawPosts.firstIndex(where: { $0.id == mod.id }) {
            rawPosts[rawIdx] = mod
        }
        if let idx = posts.firstIndex(where: { $0.id == mod.id }) {
            posts[idx] = mod
        }
        if selectedPost?.id == mod.id {
            selectedPost = mod
        }
        PostQuickLookManager.shared.updateHoveredPostModel(mod)
    }

    // MARK: - Relationships & Pools

    func loadPostById(_ id: Int) {
        if let existing = posts.first(where: { $0.id == id }) {
            selectedPost = existing
            return
        }
        Task {
            do {
                let post = try await E621APIClient.shared.fetchPost(id: id)
                selectedPost = post
            } catch {
                showToast("Failed to load post #\(id): \(error.localizedDescription)")
            }
        }
    }

    func fetchPoolIfNeeded(poolId: Int) async {
        guard loadedPools[poolId] == nil else { return }
        if let pool = try? await E621APIClient.shared.fetchPool(id: poolId) {
            loadedPools[poolId] = pool
        }
    }

    func openPoolInBrowser(_ poolId: Int) {
        requestedPoolIdToOpen = poolId
        sidebarSelection = .pools
    }

    func openPoolInDownloader(_ pool: E621Pool) {
        requestedPoolForDownloader = pool
        sidebarSelection = .poolDownloader
    }

    func openPoolIdInDownloader(_ poolId: Int) {
        if let loaded = loadedPools[poolId] {
            openPoolInDownloader(loaded)
        } else {
            requestedPoolIdForDownloader = poolId
            sidebarSelection = .poolDownloader
        }
    }

    func toggleFollowTag(_ tagQuery: String) {
        let trimmed = tagQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if AppSettings.shared.isFollowingTag(trimmed) {
            AppSettings.shared.unfollowTag(trimmed)
            showToast("Unfollowed \"\(trimmed)\"")
        } else {
            requestedTagToFollow = trimmed
            showToast("Following upload history for \"\(trimmed)\"")
        }
    }

    func toggleFollowPool(_ pool: E621Pool) {
        if AppSettings.shared.isFollowingPool(pool.id) {
            AppSettings.shared.unfollowPool(pool.id)
            showToast("Unfollowed pool \"\(pool.formattedName)\"")
        } else {
            requestedPoolToFollow = pool
            showToast("Following pool \"\(pool.formattedName)\"")
        }
    }

    func toggleFollowPoolById(_ poolId: Int) {
        if let loaded = loadedPools[poolId] {
            toggleFollowPool(loaded)
        } else if AppSettings.shared.isFollowingPool(poolId) {
            AppSettings.shared.unfollowPool(poolId)
            showToast("Unfollowed pool #\(poolId)")
        } else {
            requestedPoolIdToFollow = poolId
            showToast("Following pool #\(poolId)")
        }
    }

    // MARK: - Downloading

    func downloadPost(_ post: E621Post, promptForLocation: Bool = false) {
        guard let fileURL = post.resolvedFileURL else {
            showToast("No downloadable file URL for post #\(post.id)")
            return
        }

        Task {
            var destinationURL: URL?
            if promptForLocation {
                let savePanel = NSSavePanel()
                savePanel.nameFieldStringValue = post.suggestedFilename
                savePanel.canCreateDirectories = true
                savePanel.directoryURL = AppSettings.shared.lastSaveAsDirectoryURL
                let response = savePanel.runModal()
                if response == .OK, let chosenURL = savePanel.url {
                    AppSettings.shared.lastSaveAsDirectoryPath = chosenURL.deletingLastPathComponent().path
                    destinationURL = chosenURL
                } else {
                    return
                }
            } else {
                destinationURL = AppSettings.shared.downloadDirectoryURL.appendingPathComponent(post.suggestedFilename)
            }

            guard let targetURL = destinationURL else { return }
            isDownloading = true
            defer { isDownloading = false }

            do {
                let data = try await E621APIClient.shared.downloadMediaData(from: fileURL)
                try data.write(to: targetURL, options: .atomic)
                showToast("Saved \(targetURL.lastPathComponent)")
            } catch {
                showToast("Download failed: \(error.localizedDescription)")
            }
        }
    }

    func showToast(_ message: String) {
        withAnimation(.snappy) {
            statusToast = message
        }
        Task {
            try? await Task.sleep(for: .seconds(3))
            if statusToast == message {
                withAnimation(.snappy) {
                    statusToast = nil
                }
            }
        }
    }
}
