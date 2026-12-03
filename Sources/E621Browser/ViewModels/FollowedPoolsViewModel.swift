import Foundation
import SwiftUI
import AppKit
import Combine

@MainActor
final class FollowedPoolsViewModel: ObservableObject {
    static let shared = FollowedPoolsViewModel()

    @Published var poolSearchText: String = ""
    @Published var poolSearchResults: [E621Pool] = []
    @Published var isSearchingPools: Bool = false

    @Published var selectedPoolId: Int? = nil // nil = All Followed Pools
    @Published var feedFilter: FollowedFeedFilter = .newOnly

    @Published var isChecking: Bool = false
    @Published var checkingStatusText: String? = nil
    @Published var errorMessage: String? = nil

    @Published var latestPoolsById: [Int: E621Pool] = [:]
    @Published var newPostsByPoolId: [Int: [E621Post]] = [:]
    @Published var recentPostsByPoolId: [Int: [E621Post]] = [:]

    // Track in-flight Quick Save operations per pool
    @Published var savingPoolIds: Set<Int> = []
    @Published var savingProgressByPoolId: [Int: String] = [:]

    private var searchTask: Task<Void, Never>?
    private var hasPerformedLaunchCheck: Bool = false

    var subscriptions: [FollowedPoolSubscription] {
        AppSettings.shared.followedPools
    }

    var totalNewPagesCount: Int {
        var total = 0
        for sub in subscriptions {
            total += newCount(for: sub.poolId)
        }
        return total
    }

    func newCount(for poolId: Int) -> Int {
        (newPostsByPoolId[poolId] ?? [])
            .filter { !AppSettings.shared.isPostBlacklisted($0) }
            .count
    }

    func isPostNew(_ postId: Int, in poolId: Int) -> Bool {
        newPostsByPoolId[poolId]?.contains(where: { $0.id == postId }) == true
    }

    func pagePosition(for postId: Int, in poolId: Int) -> (page: Int, total: Int)? {
        if let pool = latestPoolsById[poolId],
           let idx = pool.postIds.firstIndex(of: postId) {
            return (idx + 1, pool.postIds.count)
        }
        if let sub = subscriptions.first(where: { $0.poolId == poolId }) {
            let ids = !sub.latestObservedPostIds.isEmpty ? sub.latestObservedPostIds : sub.baselinePostIds
            if let idx = ids.firstIndex(of: postId) {
                return (idx + 1, ids.count)
            }
        }
        return nil
    }

    /// Subscriptions that should be displayed as sections in the current view
    var activePoolSections: [(subscription: FollowedPoolSubscription, posts: [E621Post])] {
        let sourceMap = (feedFilter == .newOnly) ? newPostsByPoolId : recentPostsByPoolId
        let targetSubs: [FollowedPoolSubscription]
        if let selectedId = selectedPoolId {
            targetSubs = subscriptions.filter { $0.poolId == selectedId }
        } else {
            targetSubs = subscriptions
        }

        return targetSubs.compactMap { sub in
            let posts = (sourceMap[sub.poolId] ?? []).filter { !AppSettings.shared.isPostBlacklisted($0) }
            guard !posts.isEmpty else { return nil }
            return (sub, posts)
        }
    }

    // MARK: - Pool Name Search for Following

    func updateLivePoolSearch(for input: String) {
        searchTask?.cancel()
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            poolSearchResults = []
            isSearchingPools = false
            return
        }

        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await performPoolNameSearch()
        }
    }

    func performPoolNameSearch() async {
        let trimmed = poolSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            poolSearchResults = []
            isSearchingPools = false
            return
        }

        isSearchingPools = true
        do {
            let results = try await E621APIClient.shared.fetchPools(
                nameQuery: trimmed,
                category: .all,
                order: .updatedAt,
                page: 1,
                limit: 12
            )
            if !Task.isCancelled {
                poolSearchResults = results
            }
        } catch {
            if !Task.isCancelled {
                poolSearchResults = []
            }
        }
        if !Task.isCancelled {
            isSearchingPools = false
        }
    }

    // MARK: - Startup & Refresh Checks

    func performStartupCheckIfNeeded(browserVM: BrowserViewModel) async {
        guard !hasPerformedLaunchCheck else { return }
        hasPerformedLaunchCheck = true

        // Keep baselinePostIds untouched across launches so new pool pages stay in the New Posts page until manually cleared
        guard !AppSettings.shared.followedPools.isEmpty else { return }
        await checkAllFollowedPools()

        let newPages = totalNewPagesCount
        if newPages > 0 {
            browserVM.showToast("\(newPages) new pool page\(newPages == 1 ? "" : "s") waiting in Followed Pools!")
        }
    }

    func checkAllFollowedPools() async {
        let currentSubs = AppSettings.shared.followedPools
        guard !currentSubs.isEmpty else {
            isChecking = false
            checkingStatusText = nil
            return
        }

        isChecking = true
        errorMessage = nil
        checkingStatusText = "Checking \(currentSubs.count) followed pool\(currentSubs.count == 1 ? "" : "s")…"

        let poolIds = currentSubs.map(\.poolId)
        do {
            let fetchedPools = try await E621APIClient.shared.fetchPoolsByIds(poolIds)
            for pool in fetchedPools {
                latestPoolsById[pool.id] = pool
            }

            var postIdsToFetch = Set<Int>()
            var newPostIdsByPool: [Int: [Int]] = [:]
            var recentPostIdsByPool: [Int: [Int]] = [:]

            for sub in currentSubs {
                guard let pool = latestPoolsById[sub.poolId] else { continue }
                var updatedSub = sub
                updatedSub.poolName = pool.name
                updatedSub.category = pool.category
                updatedSub.lastCheckedAt = Date()

                if updatedSub.baselinePostIds.isEmpty {
                    updatedSub.baselinePostIds = pool.postIds
                    updatedSub.latestObservedPostIds = pool.postIds
                    newPostIdsByPool[pool.id] = []
                } else {
                    let baselineSet = Set(updatedSub.baselinePostIds)
                    let newlyAddedIds = pool.postIds.filter { !baselineSet.contains($0) }
                    newPostIdsByPool[pool.id] = newlyAddedIds
                    updatedSub.latestObservedPostIds = pool.postIds
                    for id in newlyAddedIds {
                        postIdsToFetch.insert(id)
                    }
                }

                let recentIds = Array(pool.postIds.suffix(10))
                recentPostIdsByPool[pool.id] = recentIds
                for id in recentIds {
                    postIdsToFetch.insert(id)
                }

                AppSettings.shared.updateFollowedPoolSubscription(updatedSub)
            }

            // Fetch all needed posts in chunks of up to 75 IDs
            var postsById: [Int: E621Post] = [:]
            let allIds = Array(postIdsToFetch)
            let chunkSize = 75
            for start in stride(from: 0, to: allIds.count, by: chunkSize) {
                let chunk = Array(allIds[start..<min(start + chunkSize, allIds.count)])
                var query = "id:\(chunk.map(String.init).joined(separator: ","))"
                if AppSettings.shared.host == .e926 {
                    query += " rating:s"
                }
                let fetchedPosts = try await E621APIClient.shared.fetchPosts(tags: query, page: 1, limit: chunk.count)
                for post in fetchedPosts {
                    postsById[post.id] = post
                }
            }

            for sub in AppSettings.shared.followedPools {
                let newIds = newPostIdsByPool[sub.poolId] ?? []
                newPostsByPoolId[sub.poolId] = newIds.compactMap { postsById[$0] }

                let recIds = recentPostIdsByPool[sub.poolId] ?? []
                recentPostsByPoolId[sub.poolId] = recIds.compactMap { postsById[$0] }
            }
        } catch {
            errorMessage = "Failed checking followed pools: \(error.localizedDescription)"
        }

        isChecking = false
        checkingStatusText = nil
    }

    func checkSinglePool(poolId: Int) async {
        guard let sub = AppSettings.shared.followedPools.first(where: { $0.poolId == poolId }) else { return }
        isChecking = true
        checkingStatusText = "Checking \"\(sub.formattedName)\"…"
        do {
            let pool = try await E621APIClient.shared.fetchPool(id: poolId)
            latestPoolsById[pool.id] = pool

            var updatedSub = sub
            updatedSub.poolName = pool.name
            updatedSub.category = pool.category
            updatedSub.lastCheckedAt = Date()

            let newlyAddedIds: [Int]
            if updatedSub.baselinePostIds.isEmpty {
                updatedSub.baselinePostIds = pool.postIds
                updatedSub.latestObservedPostIds = pool.postIds
                newlyAddedIds = []
            } else {
                let baselineSet = Set(updatedSub.baselinePostIds)
                newlyAddedIds = pool.postIds.filter { !baselineSet.contains($0) }
                updatedSub.latestObservedPostIds = pool.postIds
            }
            AppSettings.shared.updateFollowedPoolSubscription(updatedSub)

            let recentIds = Array(pool.postIds.suffix(12))
            let combinedIds = Array(Set(newlyAddedIds).union(recentIds))
            if !combinedIds.isEmpty {
                var query = "id:\(combinedIds.prefix(75).map(String.init).joined(separator: ","))"
                if AppSettings.shared.host == .e926 {
                    query += " rating:s"
                }
                let fetchedPosts = try await E621APIClient.shared.fetchPosts(tags: query, page: 1, limit: 75)
                let map = Dictionary(uniqueKeysWithValues: fetchedPosts.map { ($0.id, $0) })
                newPostsByPoolId[pool.id] = newlyAddedIds.compactMap { map[$0] }
                recentPostsByPoolId[pool.id] = recentIds.compactMap { map[$0] }
            } else {
                newPostsByPoolId[pool.id] = []
                recentPostsByPoolId[pool.id] = []
            }
        } catch {
            errorMessage = "Failed checking \"\(sub.formattedName)\": \(error.localizedDescription)"
        }
        isChecking = false
        checkingStatusText = nil
    }

    // MARK: - Follow / Unfollow / Baseline Actions

    func followPool(_ pool: E621Pool) {
        let sub = AppSettings.shared.followPool(pool)
        latestPoolsById[pool.id] = pool
        selectedPoolId = sub.poolId
        poolSearchText = ""
        poolSearchResults = []

        Task {
            await checkSinglePool(poolId: pool.id)
            if (newPostsByPoolId[pool.id] ?? []).isEmpty {
                feedFilter = .allRecent
            }
        }
    }

    func followPoolById(_ poolId: Int) {
        Task {
            do {
                let pool = try await E621APIClient.shared.fetchPool(id: poolId)
                followPool(pool)
            } catch {
                errorMessage = "Could not follow pool #\(poolId): \(error.localizedDescription)"
            }
        }
    }

    func unfollowPool(poolId: Int) {
        newPostsByPoolId.removeValue(forKey: poolId)
        recentPostsByPoolId.removeValue(forKey: poolId)
        if selectedPoolId == poolId {
            selectedPoolId = nil
        }
        AppSettings.shared.unfollowPool(poolId)
    }

    func markPoolAsSeen(poolId: Int? = nil) {
        if let targetId = poolId {
            guard var sub = AppSettings.shared.followedPools.first(where: { $0.poolId == targetId }) else { return }
            let latestIds = latestPoolsById[targetId]?.postIds ?? sub.latestObservedPostIds
            if !latestIds.isEmpty {
                sub.baselinePostIds = latestIds
                sub.latestObservedPostIds = latestIds
            }
            newPostsByPoolId[targetId] = []
            AppSettings.shared.updateFollowedPoolSubscription(sub)
        } else {
            for var sub in AppSettings.shared.followedPools {
                let latestIds = latestPoolsById[sub.poolId]?.postIds ?? sub.latestObservedPostIds
                if !latestIds.isEmpty {
                    sub.baselinePostIds = latestIds
                    sub.latestObservedPostIds = latestIds
                }
                newPostsByPoolId[sub.poolId] = []
                AppSettings.shared.updateFollowedPoolSubscription(sub)
            }
        }
    }

    func clearSinglePoolPost(_ postId: Int, in poolId: Int) {
        guard var sub = AppSettings.shared.followedPools.first(where: { $0.poolId == poolId }) else { return }
        if !sub.baselinePostIds.contains(postId) {
            sub.baselinePostIds.append(postId)
        }
        newPostsByPoolId[poolId]?.removeAll { $0.id == postId }
        AppSettings.shared.updateFollowedPoolSubscription(sub)
    }

    /// Rewinds the baseline for a followed pool so its last `count` pages appear in "New Posts".
    func rewindPoolBaselineToShowLastPagesAsNew(for poolId: Int, count: Int = 4) {
        guard var sub = AppSettings.shared.followedPools.first(where: { $0.poolId == poolId }) else { return }
        let fullIds = latestPoolsById[poolId]?.postIds ?? sub.latestObservedPostIds
        guard !fullIds.isEmpty else { return }

        let keepCount = max(0, fullIds.count - count)
        sub.baselinePostIds = Array(fullIds.prefix(keepCount))
        sub.latestObservedPostIds = fullIds
        AppSettings.shared.updateFollowedPoolSubscription(sub)

        let newIdsSet = Set(fullIds.suffix(fullIds.count - keepCount))
        let recentPosts = recentPostsByPoolId[poolId] ?? []
        newPostsByPoolId[poolId] = recentPosts.filter { newIdsSet.contains($0.id) }
        feedFilter = .newOnly
    }

    // MARK: - Quick Save Pool Pages to Assigned Folder with 000 Page Numbering

    func resolvedPageFilename(for post: E621Post, in poolId: Int, fallbackIndex: Int = 1) -> String {
        let info = pagePosition(for: post.id, in: poolId)
        let pageNumber = info?.page ?? fallbackIndex
        let totalPages = info?.total ?? max(pageNumber, 1)
        return AppSettings.shared.followedPoolFilenameStyle.formatFilename(
            pageNumber: pageNumber,
            totalPages: totalPages,
            postId: post.id,
            fileExtension: post.fileExtension
        )
    }

    private func ensureAssignedFolderURL(for poolId: Int) -> URL? {
        if let sub = AppSettings.shared.followedPools.first(where: { $0.poolId == poolId }),
           let existingURL = sub.assignedFolderURL {
            return existingURL
        }
        return AppSettings.shared.promptAndAssignFolder(forPoolId: poolId)
    }

    func quickSavePoolSection(
        subscription: FollowedPoolSubscription,
        posts: [E621Post],
        browserVM: BrowserViewModel
    ) {
        guard !posts.isEmpty, !savingPoolIds.contains(subscription.poolId) else { return }

        guard let folderURL = ensureAssignedFolderURL(for: subscription.poolId) else {
            return
        }

        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        savingPoolIds.insert(subscription.poolId)
        savingProgressByPoolId[subscription.poolId] = "0/\(posts.count)"

        // Precompute exact 000-formatted page filenames on MainActor before downloading concurrently
        let itemsToDownload: [(post: E621Post, targetURL: URL)] = posts.enumerated().map { idx, post in
            let filename = resolvedPageFilename(for: post, in: subscription.poolId, fallbackIndex: idx + 1)
            return (post, folderURL.appendingPathComponent(filename))
        }

        Task {
            defer {
                savingPoolIds.remove(subscription.poolId)
                savingProgressByPoolId.removeValue(forKey: subscription.poolId)
            }

            let total = itemsToDownload.count
            var completed = 0
            var savedCount = 0
            let maxConcurrency = max(1, min(AppSettings.shared.maxConcurrentDownloads, 8))

            await withTaskGroup(of: Bool.self) { group in
                var nextIndex = 0

                func enqueueNext() {
                    guard nextIndex < itemsToDownload.count else { return }
                    let item = itemsToDownload[nextIndex]
                    nextIndex += 1

                    group.addTask {
                        guard let fileURL = item.post.resolvedFileURL else { return false }
                        do {
                            let data = try await E621APIClient.shared.downloadMediaData(from: fileURL)
                            try data.write(to: item.targetURL, options: .atomic)
                            return true
                        } catch {
                            return false
                        }
                    }
                }

                for _ in 0..<min(maxConcurrency, itemsToDownload.count) {
                    enqueueNext()
                }

                while let didSave = await group.next() {
                    completed += 1
                    if didSave {
                        savedCount += 1
                    }
                    self.savingProgressByPoolId[subscription.poolId] = "\(completed)/\(total)"
                    enqueueNext()
                }
            }

            let firstFile = itemsToDownload.first?.targetURL.lastPathComponent ?? ""
            browserVM.showToast("Saved \(savedCount) page\(savedCount == 1 ? "" : "s") (\(firstFile)…) to \(folderURL.lastPathComponent)")
        }
    }

    func quickSaveSinglePoolPage(
        _ post: E621Post,
        in subscription: FollowedPoolSubscription,
        browserVM: BrowserViewModel
    ) {
        guard let fileURL = post.resolvedFileURL else {
            browserVM.showToast("No downloadable file URL for post #\(post.id)")
            return
        }

        guard let folderURL = ensureAssignedFolderURL(for: subscription.poolId) else {
            return
        }

        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let filename = resolvedPageFilename(for: post, in: subscription.poolId)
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
}
