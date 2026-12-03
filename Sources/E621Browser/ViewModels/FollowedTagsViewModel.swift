import Foundation
import SwiftUI
import AppKit
import Combine

@MainActor
final class FollowedTagsViewModel: ObservableObject {
    static let shared = FollowedTagsViewModel()

    @Published var newTagInput: String = ""
    @Published var selectedSubscriptionId: UUID? = nil // nil = All Followed Tags
    @Published var feedFilter: FollowedFeedFilter = .newOnly

    @Published var isChecking: Bool = false
    @Published var checkingStatusText: String? = nil
    @Published var errorMessage: String? = nil

    @Published var newPostsBySubscriptionId: [UUID: [E621Post]] = [:]
    @Published var recentPostsBySubscriptionId: [UUID: [E621Post]] = [:]

    // Track in-flight batch Quick Save operations per tag section (or overall)
    @Published var savingSubscriptionIds: Set<UUID> = []
    @Published var savingProgressBySubscriptionId: [UUID: String] = [:]
    @Published var isSavingAllDisplayed: Bool = false
    @Published var savingAllProgressText: String? = nil

    // Tag Autocomplete for adding followed tags
    @Published var autocompleteSuggestions: [AutocompleteTag] = []
    private var autocompleteTask: Task<Void, Never>?

    private var hasPerformedLaunchCheck: Bool = false

    var subscriptions: [FollowedTagSubscription] {
        AppSettings.shared.followedTags
    }

    var totalNewPostsCount: Int {
        var uniqueIds = Set<Int>()
        for sub in subscriptions {
            for post in (newPostsBySubscriptionId[sub.id] ?? []) where !AppSettings.shared.isPostBlacklisted(post) {
                uniqueIds.insert(post.id)
            }
        }
        return uniqueIds.count
    }

    func newCount(for subscriptionId: UUID) -> Int {
        (newPostsBySubscriptionId[subscriptionId] ?? [])
            .filter { !AppSettings.shared.isPostBlacklisted($0) }
            .count
    }

    func isPostNew(_ postId: Int, in subscriptionId: UUID? = nil) -> Bool {
        if let subscriptionId {
            return newPostsBySubscriptionId[subscriptionId]?.contains(where: { $0.id == postId }) == true
        }
        for sub in subscriptions {
            if let list = newPostsBySubscriptionId[sub.id],
               list.contains(where: { $0.id == postId }) {
                return true
            }
        }
        return false
    }

    /// Subscriptions that should be displayed as distinct section cards in the current view (matching Followed Pools).
    var activeTagSections: [(subscription: FollowedTagSubscription, posts: [E621Post])] {
        let sourceMap = (feedFilter == .newOnly) ? newPostsBySubscriptionId : recentPostsBySubscriptionId
        let targetSubs: [FollowedTagSubscription]
        if let selectedId = selectedSubscriptionId {
            targetSubs = subscriptions.filter { $0.id == selectedId }
        } else {
            targetSubs = subscriptions
        }

        return targetSubs.compactMap { sub in
            let posts = (sourceMap[sub.id] ?? []).filter { !AppSettings.shared.isPostBlacklisted($0) }
            guard !posts.isEmpty else { return nil }
            return (sub, posts)
        }
    }

    var allActiveSectionsHaveAssignedFolders: Bool {
        let sections = activeTagSections
        return !sections.isEmpty && sections.allSatisfy { $0.subscription.hasAssignedFolder }
    }

    func matchedFollowedTags(for post: E621Post) -> [String] {
        var matched: [String] = []
        for sub in subscriptions {
            let inNew = newPostsBySubscriptionId[sub.id]?.contains(where: { $0.id == post.id }) == true
            let inRecent = recentPostsBySubscriptionId[sub.id]?.contains(where: { $0.id == post.id }) == true
            if inNew || inRecent {
                matched.append(sub.query)
            }
        }
        return matched
    }

    var displayedPosts: [E621Post] {
        let sourceDictionaries = (feedFilter == .newOnly) ? newPostsBySubscriptionId : recentPostsBySubscriptionId

        if let selectedId = selectedSubscriptionId {
            return (sourceDictionaries[selectedId] ?? []).filter { !AppSettings.shared.isPostBlacklisted($0) }
        }

        // Combine across all followed subscriptions, deduplicating by post ID and sorting newest first
        var seen = Set<Int>()
        var combined: [E621Post] = []
        for sub in subscriptions {
            for post in (sourceDictionaries[sub.id] ?? []) where !AppSettings.shared.isPostBlacklisted(post) {
                if seen.insert(post.id).inserted {
                    combined.append(post)
                }
            }
        }
        return combined.sorted { $0.id > $1.id }
    }

    // MARK: - Startup & Refresh Checks

    func performStartupCheckIfNeeded(browserVM: BrowserViewModel) async {
        guard !hasPerformedLaunchCheck else { return }
        hasPerformedLaunchCheck = true

        // Keep baselinePostId untouched across launches so new posts stay in the New Posts page until manually cleared
        guard !AppSettings.shared.followedTags.isEmpty else { return }
        await checkAllFollowedTags()

        let newCount = totalNewPostsCount
        if newCount > 0 {
            browserVM.showToast("\(newCount) new post\(newCount == 1 ? "" : "s") waiting in Followed Tags!")
        }
    }

    func checkAllFollowedTags() async {
        let currentSubs = AppSettings.shared.followedTags
        guard !currentSubs.isEmpty else {
            isChecking = false
            checkingStatusText = nil
            return
        }

        isChecking = true
        errorMessage = nil

        for (index, sub) in currentSubs.enumerated() {
            checkingStatusText = "Checking \"\(sub.query)\" (\(index + 1)/\(currentSubs.count))…"
            await checkSingleSubscription(sub)
        }

        isChecking = false
        checkingStatusText = nil
    }

    func checkSingleSubscription(_ subscription: FollowedTagSubscription) async {
        var effectiveQuery = subscription.query
        if AppSettings.shared.host == .e926 && !effectiveQuery.contains("rating:") {
            effectiveQuery += " rating:s"
        }

        do {
            let fetched = try await E621APIClient.shared.fetchPosts(tags: effectiveQuery, page: 1, limit: 45)
            let sortedNewestFirst = fetched.sorted { $0.id > $1.id }
            recentPostsBySubscriptionId[subscription.id] = sortedNewestFirst

            var updatedSub = subscription
            updatedSub.lastCheckedAt = Date()
            let newestFetchedId = sortedNewestFirst.first?.id

            if let baseline = updatedSub.baselinePostId {
                let clearedSet = Set(updatedSub.clearedPostIds)
                let newUploads = sortedNewestFirst.filter { $0.id > baseline && !clearedSet.contains($0.id) }
                newPostsBySubscriptionId[subscription.id] = newUploads
                if let newestFetchedId {
                    updatedSub.latestObservedPostId = max(updatedSub.latestObservedPostId ?? baseline, newestFetchedId)
                }
            } else {
                // First time following this tag: set current newest post as baseline so future uploads appear in New Posts
                updatedSub.baselinePostId = newestFetchedId
                updatedSub.latestObservedPostId = newestFetchedId
                updatedSub.clearedPostIds = []
                newPostsBySubscriptionId[subscription.id] = []
            }

            AppSettings.shared.updateFollowedSubscription(updatedSub)
        } catch {
            errorMessage = "Failed checking \"\(subscription.query)\": \(error.localizedDescription)"
        }
    }

    // MARK: - Follow / Unfollow / Baseline Actions

    func followInputTag() {
        let trimmed = newTagInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        newTagInput = ""
        autocompleteSuggestions = []
        followTagQuery(trimmed)
    }

    func followTagQuery(_ query: String) {
        guard let sub = AppSettings.shared.followTag(query) else { return }
        selectedSubscriptionId = sub.id
        Task {
            isChecking = true
            checkingStatusText = "Loading upload history for \"\(sub.query)\"…"
            await checkSingleSubscription(sub)
            isChecking = false
            checkingStatusText = nil
            // If a newly followed tag has 0 "new since last open" yet, automatically show Recent Upload History
            // or keep New if there are new posts
            if (newPostsBySubscriptionId[sub.id] ?? []).isEmpty {
                feedFilter = .allRecent
            }
        }
    }

    func unfollowSubscription(_ sub: FollowedTagSubscription) {
        newPostsBySubscriptionId.removeValue(forKey: sub.id)
        recentPostsBySubscriptionId.removeValue(forKey: sub.id)
        if selectedSubscriptionId == sub.id {
            selectedSubscriptionId = nil
        }
        AppSettings.shared.removeFollowedSubscription(id: sub.id)
    }

    func markAsSeen(subscriptionId: UUID? = nil) {
        if let targetId = subscriptionId {
            guard var sub = AppSettings.shared.followedTags.first(where: { $0.id == targetId }) else { return }
            if let latest = sub.latestObservedPostId ?? recentPostsBySubscriptionId[targetId]?.first?.id {
                sub.baselinePostId = max(sub.baselinePostId ?? 0, latest)
                sub.latestObservedPostId = sub.baselinePostId
            }
            sub.clearedPostIds = []
            newPostsBySubscriptionId[targetId] = []
            AppSettings.shared.updateFollowedSubscription(sub)
        } else {
            for var sub in AppSettings.shared.followedTags {
                if let latest = sub.latestObservedPostId ?? recentPostsBySubscriptionId[sub.id]?.first?.id {
                    sub.baselinePostId = max(sub.baselinePostId ?? 0, latest)
                    sub.latestObservedPostId = sub.baselinePostId
                }
                sub.clearedPostIds = []
                newPostsBySubscriptionId[sub.id] = []
                AppSettings.shared.updateFollowedSubscription(sub)
            }
        }
    }

    func clearSinglePost(_ postId: Int, in subscriptionId: UUID? = nil) {
        if let subscriptionId,
           var sub = AppSettings.shared.followedTags.first(where: { $0.id == subscriptionId }) {
            if var list = newPostsBySubscriptionId[sub.id],
               list.contains(where: { $0.id == postId }) {
                list.removeAll { $0.id == postId }
                newPostsBySubscriptionId[sub.id] = list
                if !sub.clearedPostIds.contains(postId) {
                    sub.clearedPostIds.append(postId)
                }
                AppSettings.shared.updateFollowedSubscription(sub)
            }
            return
        }

        for var sub in AppSettings.shared.followedTags {
            if var list = newPostsBySubscriptionId[sub.id],
               list.contains(where: { $0.id == postId }) {
                list.removeAll { $0.id == postId }
                newPostsBySubscriptionId[sub.id] = list
                if !sub.clearedPostIds.contains(postId) {
                    sub.clearedPostIds.append(postId)
                }
                AppSettings.shared.updateFollowedSubscription(sub)
            }
        }
    }

    // MARK: - Quick Save Posts to Designated or Selected Folder

    private func ensureAssignedFolderURL(for subscriptionId: UUID) -> URL? {
        if let sub = AppSettings.shared.followedTags.first(where: { $0.id == subscriptionId }),
           let existingURL = sub.assignedFolderURL {
            return existingURL
        }
        return AppSettings.shared.promptAndAssignFolder(forTagSubscriptionId: subscriptionId)
    }

    func promptForFolder(title: String, message: String) -> URL? {
        let openPanel = NSOpenPanel()
        openPanel.title = title
        openPanel.message = message
        openPanel.prompt = "Save All Here"
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.allowsMultipleSelection = false
        openPanel.canCreateDirectories = true
        openPanel.directoryURL = AppSettings.shared.lastSaveAsDirectoryURL

        guard openPanel.runModal() == .OK, let folderURL = openPanel.url else {
            return nil
        }
        AppSettings.shared.lastSaveAsDirectoryPath = folderURL.path
        return folderURL
    }

    func quickSaveTagSection(
        subscription: FollowedTagSubscription,
        posts: [E621Post],
        browserVM: BrowserViewModel
    ) {
        guard !posts.isEmpty, !savingSubscriptionIds.contains(subscription.id) else { return }

        guard let folderURL = ensureAssignedFolderURL(for: subscription.id) else {
            return
        }

        startSectionDownload(subscription: subscription, posts: posts, toFolder: folderURL, browserVM: browserVM)
    }

    func quickSaveSectionToSelectedFolder(
        subscription: FollowedTagSubscription,
        posts: [E621Post],
        browserVM: BrowserViewModel
    ) {
        guard !posts.isEmpty, !savingSubscriptionIds.contains(subscription.id) else { return }

        guard let folderURL = promptForFolder(
            title: "Quick Save All Posts for \"\(subscription.query)\"",
            message: "Choose a destination folder to save \(posts.count) post\(posts.count == 1 ? "" : "s") from \"\(subscription.query)\"."
        ) else {
            return
        }

        startSectionDownload(subscription: subscription, posts: posts, toFolder: folderURL, browserVM: browserVM)
    }

    private func startSectionDownload(
        subscription: FollowedTagSubscription,
        posts: [E621Post],
        toFolder folderURL: URL,
        browserVM: BrowserViewModel
    ) {
        savingSubscriptionIds.insert(subscription.id)
        savingProgressBySubscriptionId[subscription.id] = "0/\(posts.count)"

        Task {
            defer {
                savingSubscriptionIds.remove(subscription.id)
                savingProgressBySubscriptionId.removeValue(forKey: subscription.id)
            }

            let savedCount = await batchDownloadPosts(posts, toFolder: folderURL) { completed, total in
                self.savingProgressBySubscriptionId[subscription.id] = "\(completed)/\(total)"
            }

            browserVM.showToast("Saved \(savedCount) of \(posts.count) post\(posts.count == 1 ? "" : "s") for \"\(subscription.query)\" to \(folderURL.lastPathComponent)")
        }
    }

    func quickSaveSingleTagPost(
        _ post: E621Post,
        in subscription: FollowedTagSubscription,
        browserVM: BrowserViewModel
    ) {
        guard let fileURL = post.resolvedFileURL else {
            browserVM.showToast("No downloadable file URL for post #\(post.id)")
            return
        }

        guard let folderURL = ensureAssignedFolderURL(for: subscription.id) else {
            return
        }

        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let filename = post.suggestedFilename
        let targetURL = folderURL.appendingPathComponent(filename)

        Task {
            do {
                let data = try await E621APIClient.shared.downloadMediaData(from: fileURL)
                try data.write(to: targetURL, options: .atomic)
                browserVM.showToast("Saved \(filename) to \(folderURL.lastPathComponent)")
            } catch {
                browserVM.showToast("Download failed: \(error.localizedDescription)")
            }
        }
    }

    func quickSaveAllDisplayed(browserVM: BrowserViewModel) {
        let sections = activeTagSections
        guard !sections.isEmpty else { return }

        if allActiveSectionsHaveAssignedFolders {
            guard !isSavingAllDisplayed else { return }
            let totalCount = sections.reduce(0) { $0 + $1.posts.count }
            guard totalCount > 0 else { return }

            isSavingAllDisplayed = true
            savingAllProgressText = "0/\(totalCount)"

            Task {
                defer {
                    isSavingAllDisplayed = false
                    savingAllProgressText = nil
                }

                var completedOverall = 0
                var savedOverall = 0

                for section in sections {
                    guard let folderURL = section.subscription.assignedFolderURL else { continue }
                    let priorCompleted = completedOverall
                    let savedInSection = await batchDownloadPosts(section.posts, toFolder: folderURL) { sectionCompleted, _ in
                        self.savingAllProgressText = "\(priorCompleted + sectionCompleted)/\(totalCount)"
                    }
                    completedOverall += section.posts.count
                    savedOverall += savedInSection
                }

                browserVM.showToast("Saved \(savedOverall) of \(totalCount) post\(totalCount == 1 ? "" : "s") to assigned tag folders")
            }
        } else {
            quickSaveAllDisplayedToSelectedFolder(browserVM: browserVM)
        }
    }

    func quickSaveAllDisplayedToSelectedFolder(browserVM: BrowserViewModel) {
        let posts = displayedPosts
        guard !posts.isEmpty, !isSavingAllDisplayed else { return }

        guard let folderURL = promptForFolder(
            title: "Quick Save All Displayed Posts (\(posts.count))",
            message: "Choose a destination folder to save \(posts.count) post\(posts.count == 1 ? "" : "s")."
        ) else {
            return
        }

        isSavingAllDisplayed = true
        savingAllProgressText = "0/\(posts.count)"

        Task {
            defer {
                isSavingAllDisplayed = false
                savingAllProgressText = nil
            }

            let savedCount = await batchDownloadPosts(posts, toFolder: folderURL) { completed, total in
                self.savingAllProgressText = "\(completed)/\(total)"
            }

            browserVM.showToast("Saved \(savedCount) of \(posts.count) post\(posts.count == 1 ? "" : "s") to \(folderURL.lastPathComponent)")
        }
    }

    private func batchDownloadPosts(
        _ posts: [E621Post],
        toFolder folderURL: URL,
        onProgress: @escaping @MainActor (Int, Int) -> Void
    ) async -> Int {
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let total = posts.count
        var completed = 0
        var savedSuccessCount = 0
        let maxConcurrency = max(1, min(AppSettings.shared.maxConcurrentDownloads, 8))

        await withTaskGroup(of: Bool.self) { group in
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < posts.count else { return }
                let post = posts[nextIndex]
                nextIndex += 1
                let filename = post.suggestedFilename
                let targetURL = folderURL.appendingPathComponent(filename)

                group.addTask {
                    guard let fileURL = post.resolvedFileURL else { return false }
                    do {
                        let data = try await E621APIClient.shared.downloadMediaData(from: fileURL)
                        try data.write(to: targetURL, options: .atomic)
                        return true
                    } catch {
                        return false
                    }
                }
            }

            for _ in 0..<min(maxConcurrency, posts.count) {
                enqueueNext()
            }

            while let didSave = await group.next() {
                completed += 1
                if didSave {
                    savedSuccessCount += 1
                }
                onProgress(completed, total)
                enqueueNext()
            }
        }

        return savedSuccessCount
    }

    /// Rewinds the baseline for a subscription so its latest `count` uploads appear in "New Posts".
    func rewindBaselineToShowRecentAsNew(for subscriptionId: UUID, count: Int = 5) {
        guard var sub = AppSettings.shared.followedTags.first(where: { $0.id == subscriptionId }) else { return }
        let recent = recentPostsBySubscriptionId[subscriptionId] ?? []
        guard !recent.isEmpty else { return }

        let targetIdx = min(count, recent.count - 1)
        let newBaselineId = (count < recent.count) ? recent[targetIdx].id : (recent.last!.id - 1)
        sub.baselinePostId = newBaselineId
        sub.latestObservedPostId = recent.first?.id
        sub.clearedPostIds = []
        newPostsBySubscriptionId[subscriptionId] = recent.filter { $0.id > newBaselineId }
        AppSettings.shared.updateFollowedSubscription(sub)
        feedFilter = .newOnly
    }

    // MARK: - Tag Autocomplete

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
                self.autocompleteSuggestions = Array(results.prefix(7))
            }
        }
    }

    func applyAutocompleteTag(_ tag: AutocompleteTag) {
        var tokens = newTagInput.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        if tokens.isEmpty {
            newTagInput = tag.name + " "
        } else {
            let last = tokens.removeLast()
            let prefixSymbol = last.hasPrefix("-") ? "-" : (last.hasPrefix("~") ? "~" : "")
            tokens.append(prefixSymbol + tag.name)
            newTagInput = tokens.joined(separator: " ") + " "
        }
        autocompleteSuggestions = []
    }
}
