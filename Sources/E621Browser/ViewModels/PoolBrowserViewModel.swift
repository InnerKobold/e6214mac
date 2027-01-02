import Foundation
import SwiftUI
import Combine

@MainActor
final class PoolBrowserViewModel: ObservableObject {
    @Published var searchText: String = ""
    @Published var categoryFilter: PoolCategoryFilter = .all
    @Published var sortOrder: PoolSortOrder = .updatedAt
    @Published var currentPage: Int = 1

    @Published var pools: [E621Pool] = []
    @Published var poolsScrollResetToken: Int = 0
    @Published var coverPostsByPoolId: [Int: E621Post] = [:]
    @Published var isLoadingPools: Bool = false
    @Published var errorMessage: String?

    // Active Pool Reader State
    @Published var activePool: E621Pool?
    @Published var activePoolPosts: [E621Post] = []
    @Published var activePoolScrollResetToken: Int = 0
    @Published var activePoolPage: Int = 1
    @Published var isLoadingPoolPosts: Bool = false

    private(set) var lastOpenedPoolId: Int? = nil

    private let postsPerPoolPage: Int = 75
    private var hasLoadedInitially: Bool = false
    private var fetchPoolsTask: Task<Void, Never>?
    private var fetchPoolPostsTask: Task<Void, Never>?

    var totalActivePoolPages: Int {
        guard let pool = activePool else { return 1 }
        return max(1, Int(ceil(Double(pool.postIds.count) / Double(postsPerPoolPage))))
    }

    var visibleActivePoolPosts: [E621Post] {
        activePoolPosts.filter { !AppSettings.shared.isPostBlacklisted($0) }
    }

    var hiddenActivePoolPostsCount: Int {
        max(0, activePoolPosts.count - visibleActivePoolPosts.count)
    }

    func ensureInitialLoad() async {
        guard !hasLoadedInitially else { return }
        hasLoadedInitially = true
        await loadPools(resetPage: true)
    }

    func performSearch() {
        activePool = nil
        Task {
            await loadPools(resetPage: true)
        }
    }

    func loadPools(resetPage: Bool = false) async {
        fetchPoolsTask?.cancel()
        if resetPage {
            currentPage = 1
        }

        isLoadingPools = true
        errorMessage = nil
        let query = searchText
        let category = categoryFilter
        let order = sortOrder
        let page = currentPage

        let task = Task {
            do {
                let fetchedPools = try await E621APIClient.shared.fetchPools(
                    nameQuery: query,
                    category: category,
                    order: order,
                    page: page,
                    limit: 36
                )
                guard !Task.isCancelled else { return }
                self.lastOpenedPoolId = nil
                self.pools = fetchedPools
                self.poolsScrollResetToken &+= 1
                self.isLoadingPools = false

                // Batch-fetch cover thumbnails for pools on this page in a single request
                await self.loadCoverThumbnails(for: fetchedPools)
            } catch {
                guard !Task.isCancelled else { return }
                self.errorMessage = error.localizedDescription
                self.isLoadingPools = false
            }
        }
        fetchPoolsTask = task
        await task.value
    }

    private func loadCoverThumbnails(for poolList: [E621Pool]) async {
        var postIdToPoolIds: [Int: [Int]] = [:]
        for pool in poolList {
            if coverPostsByPoolId[pool.id] == nil, let firstPostId = pool.postIds.first {
                postIdToPoolIds[firstPostId, default: []].append(pool.id)
            }
        }

        let neededPostIds = Array(postIdToPoolIds.keys)
        guard !neededPostIds.isEmpty else { return }

        let idTagQuery = "id:" + neededPostIds.map(String.init).joined(separator: ",")
        do {
            let fetchedPosts = try await E621APIClient.shared.fetchPosts(
                tags: idTagQuery,
                page: 1,
                limit: neededPostIds.count
            )
            guard !Task.isCancelled else { return }
            for post in fetchedPosts {
                if let matchingPoolIds = postIdToPoolIds[post.id] {
                    for poolId in matchingPoolIds {
                        coverPostsByPoolId[poolId] = post
                    }
                }
            }
        } catch {
            // Cover thumbnails are best-effort
        }
    }

    func nextPage() {
        guard !isLoadingPools && !pools.isEmpty else { return }
        currentPage += 1
        Task { await loadPools(resetPage: false) }
    }

    func previousPage() {
        guard !isLoadingPools && currentPage > 1 else { return }
        currentPage -= 1
        Task { await loadPools(resetPage: false) }
    }

    // MARK: - Pool Reader (Ordered Pages inside a Pool)

    func openPool(_ pool: E621Pool) {
        if pools.contains(where: { $0.id == pool.id }) {
            lastOpenedPoolId = pool.id
        }
        activePool = pool
        activePoolPage = 1
        Task {
            await loadActivePoolPosts()
        }
    }

    func clearLastOpenedPoolId() {
        lastOpenedPoolId = nil
    }

    func openPoolById(_ poolId: Int) {
        if let existing = pools.first(where: { $0.id == poolId }) {
            openPool(existing)
            return
        }
        isLoadingPoolPosts = true
        Task {
            do {
                let pool = try await E621APIClient.shared.fetchPool(id: poolId)
                openPool(pool)
            } catch {
                errorMessage = "Failed to load pool #\(poolId): \(error.localizedDescription)"
                isLoadingPoolPosts = false
            }
        }
    }

    func closeActivePool() {
        fetchPoolPostsTask?.cancel()
        activePool = nil
        activePoolPosts = []
    }

    func loadActivePoolPosts() async {
        guard let pool = activePool else { return }
        fetchPoolPostsTask?.cancel()

        let allIds = pool.postIds
        guard !allIds.isEmpty else {
            activePoolPosts = []
            isLoadingPoolPosts = false
            return
        }

        let startIndex = max(0, (activePoolPage - 1) * postsPerPoolPage)
        guard startIndex < allIds.count else { return }
        let endIndex = min(allIds.count, startIndex + postsPerPoolPage)
        let pagePostIds = Array(allIds[startIndex..<endIndex])

        isLoadingPoolPosts = true
        errorMessage = nil

        let task = Task {
            do {
                let idQuery = "id:" + pagePostIds.map(String.init).joined(separator: ",")
                let fetched = try await E621APIClient.shared.fetchPosts(
                    tags: idQuery,
                    page: 1,
                    limit: pagePostIds.count
                )
                guard !Task.isCancelled else { return }

                // Sort posts strictly in the pool's reading order
                let orderMap = Dictionary(uniqueKeysWithValues: pagePostIds.enumerated().map { ($0.element, $0.offset) })
                let sortedPosts = fetched.sorted {
                    (orderMap[$0.id] ?? Int.max) < (orderMap[$1.id] ?? Int.max)
                }

                self.activePoolPosts = sortedPosts
                self.activePoolScrollResetToken &+= 1
                self.isLoadingPoolPosts = false
            } catch {
                guard !Task.isCancelled else { return }
                self.errorMessage = error.localizedDescription
                self.isLoadingPoolPosts = false
            }
        }
        fetchPoolPostsTask = task
        await task.value
    }

    func nextActivePoolPage() {
        guard !isLoadingPoolPosts && activePoolPage < totalActivePoolPages else { return }
        activePoolPage += 1
        Task { await loadActivePoolPosts() }
    }

    func previousActivePoolPage() {
        guard !isLoadingPoolPosts && activePoolPage > 1 else { return }
        activePoolPage -= 1
        Task { await loadActivePoolPosts() }
    }
}
