import Foundation
import AppKit
import Combine

enum PoolPageNamingStyle: String, CaseIterable, Identifiable {
    case numberOnly = "001.ext (Page Number Only)"
    case numberAndPostId = "001_postID.ext (Page + Post ID)"
    case numberAndMd5 = "001_md5.ext (Page + MD5)"

    var id: String { rawValue }

    func formatFilename(pageNumber: Int, totalPages: Int, post: E621Post) -> String {
        let digits = max(3, String(max(totalPages, 1)).count)
        let paddedPage = String(format: "%0*d", digits, pageNumber)
        let ext = post.fileExtension

        switch self {
        case .numberOnly:
            return "\(paddedPage).\(ext)"
        case .numberAndPostId:
            return "\(paddedPage)_\(post.id).\(ext)"
        case .numberAndMd5:
            let md5 = (post.file.md5?.isEmpty == false) ? post.file.md5! : String(post.id)
            return "\(paddedPage)_\(md5).\(ext)"
        }
    }

    var samplePreview: String {
        switch self {
        case .numberOnly:
            return "001.png, 002.png, 003.png"
        case .numberAndPostId:
            return "001_4829104.png, 002_4829150.png"
        case .numberAndMd5:
            return "001_9e107d9d372bb6826bd81d3542a419d6.png"
        }
    }
}

struct PoolDownloadItem: Identifiable {
    let id: Int // 1-based page number
    let pageNumber: Int
    let totalPages: Int
    let postId: Int
    var post: E621Post?
    var targetFilename: String
    var status: BatchDownloadItemStatus = .queued
}

@MainActor
final class PoolDownloaderViewModel: ObservableObject {
    @Published var poolSearchText: String = ""
    @Published var poolSearchResults: [E621Pool] = []
    @Published var isSearchingPools: Bool = false

    @Published var selectedPool: E621Pool? = nil
    @Published var namingStyle: PoolPageNamingStyle = .numberOnly
    @Published var customFolderNameOverride: String = ""

    @Published var items: [PoolDownloadItem] = []
    @Published var isRunning: Bool = false
    @Published var statusHeadline: String = "Select or search a pool above to download its pages in numerical order"
    @Published var activeTargetFolderURL: URL? = nil

    @Published var downloadedCount: Int = 0
    @Published var skippedCount: Int = 0
    @Published var failedCount: Int = 0
    @Published var totalBytesDownloaded: Int64 = 0

    private var searchTask: Task<Void, Never>?
    private var downloadTask: Task<Void, Never>?

    var sanitizedPoolFolderName: String {
        let rawName: String
        let trimmedOverride = customFolderNameOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOverride.isEmpty {
            rawName = trimmedOverride
        } else if let pool = selectedPool {
            rawName = pool.formattedName
        } else {
            rawName = "Pool Download"
        }

        let invalidChars = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = rawName
            .components(separatedBy: invalidChars)
            .joined(separator: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return cleaned.isEmpty ? "Pool_\(selectedPool?.id ?? 0)" : cleaned
    }

    var resolvedPoolFolderURL: URL {
        AppSettings.shared.downloadDirectoryURL.appendingPathComponent(sanitizedPoolFolderName, isDirectory: true)
    }

    var progressFraction: Double {
        guard !items.isEmpty else { return 0 }
        let completed = downloadedCount + skippedCount + failedCount
        return min(1.0, Double(completed) / Double(items.count))
    }

    var formattedBytesDownloaded: String {
        ByteCountFormatter.string(fromByteCount: totalBytesDownloaded, countStyle: .file)
    }

    // MARK: - Pool Search & Selection

    func updateLivePoolSearch(for input: String) {
        searchTask?.cancel()
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            poolSearchResults = []
            isSearchingPools = false
            return
        }

        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            await performPoolSearch()
        }
    }

    func performPoolSearch() async {
        let trimmed = poolSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            poolSearchResults = []
            isSearchingPools = false
            return
        }

        // If user entered a numeric pool ID (e.g. "12345" or "#12345"), fetch that pool directly too
        let numericCandidate = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        isSearchingPools = true

        if let poolId = Int(numericCandidate), poolId > 0 {
            if let pool = try? await E621APIClient.shared.fetchPool(id: poolId), !Task.isCancelled {
                poolSearchResults = [pool]
                isSearchingPools = false
                return
            }
        }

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

    func selectPool(_ pool: E621Pool, startImmediately: Bool = false) {
        if isRunning {
            cancelPoolDownload()
        }
        selectedPool = pool
        customFolderNameOverride = ""
        poolSearchText = ""
        poolSearchResults = []
        statusHeadline = "Ready to download \"\(pool.formattedName)\" (\(pool.postIds.count) pages) into folder \"\(sanitizedPoolFolderName)\""

        if startImmediately {
            startPoolDownload()
        }
    }

    func selectPoolById(_ poolId: Int, startImmediately: Bool = false) {
        Task {
            statusHeadline = "Loading pool #\(poolId)…"
            do {
                let pool = try await E621APIClient.shared.fetchPool(id: poolId)
                selectPool(pool, startImmediately: startImmediately)
            } catch {
                statusHeadline = "Failed to load pool #\(poolId): \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Sequential Pool Download Execution

    func startPoolDownload() {
        guard !isRunning, let initialPool = selectedPool else { return }
        poolSearchResults = []

        isRunning = true
        items = []
        downloadedCount = 0
        skippedCount = 0
        failedCount = 0
        totalBytesDownloaded = 0

        let style = namingStyle
        let skipExisting = AppSettings.shared.skipExistingFiles
        let concurrency = max(1, min(8, AppSettings.shared.maxConcurrentDownloads))

        downloadTask = Task {
            // Refresh pool metadata first so we have the latest ordered postIds
            statusHeadline = "Fetching latest page list for \"\(initialPool.formattedName)\"…"
            let pool: E621Pool
            if let refreshed = try? await E621APIClient.shared.fetchPool(id: initialPool.id) {
                pool = refreshed
                self.selectedPool = refreshed
            } else {
                pool = initialPool
            }

            guard !Task.isCancelled else {
                isRunning = false
                return
            }

            let orderedPostIds = pool.postIds
            let totalPages = orderedPostIds.count
            guard totalPages > 0 else {
                statusHeadline = "Pool \"\(pool.formattedName)\" has no pages to download."
                isRunning = false
                return
            }

            let targetFolder = self.resolvedPoolFolderURL
            do {
                try FileManager.default.createDirectory(at: targetFolder, withIntermediateDirectories: true)
            } catch {
                statusHeadline = "Failed to create folder \"\(targetFolder.lastPathComponent)\": \(error.localizedDescription)"
                isRunning = false
                return
            }
            self.activeTargetFolderURL = targetFolder

            let digits = max(3, String(totalPages).count)
            self.items = orderedPostIds.enumerated().map { idx, postId in
                let pageNum = idx + 1
                let padded = String(format: "%0*d", digits, pageNum)
                return PoolDownloadItem(
                    id: pageNum,
                    pageNumber: pageNum,
                    totalPages: totalPages,
                    postId: postId,
                    post: nil,
                    targetFilename: "\(padded).jpg",
                    status: .queued
                )
            }

            // Process in chunks of 75 post IDs in exact pool order
            let chunkSize = 75
            for chunkStart in stride(from: 0, to: totalPages, by: chunkSize) {
                guard !Task.isCancelled else { break }
                let chunkEnd = min(chunkStart + chunkSize, totalPages)
                let sliceIds = Array(orderedPostIds[chunkStart..<chunkEnd])

                statusHeadline = "Fetching metadata for pages \(chunkStart + 1)–\(chunkEnd) of \(totalPages)…"
                let query = "id:\(sliceIds.map(String.init).joined(separator: ","))"
                let fetchedPosts: [E621Post]
                do {
                    fetchedPosts = try await E621APIClient.shared.fetchPosts(tags: query, page: 1, limit: sliceIds.count)
                } catch {
                    statusHeadline = "Error fetching pages \(chunkStart + 1)–\(chunkEnd): \(error.localizedDescription)"
                    isRunning = false
                    return
                }

                guard !Task.isCancelled else { break }

                let postsById = Dictionary(uniqueKeysWithValues: fetchedPosts.map { ($0.id, $0) })
                for itemIdx in chunkStart..<chunkEnd {
                    let postId = self.items[itemIdx].postId
                    let pageNum = self.items[itemIdx].pageNumber
                    if let post = postsById[postId] {
                        self.items[itemIdx].post = post
                        self.items[itemIdx].targetFilename = style.formatFilename(
                            pageNumber: pageNum,
                            totalPages: totalPages,
                            post: post
                        )
                    } else {
                        self.items[itemIdx].status = .failed("Post #\(postId) unavailable or deleted")
                        self.failedCount += 1
                    }
                }

                statusHeadline = "Downloading pages \(chunkStart + 1)–\(chunkEnd) of \(totalPages) into \"\(targetFolder.lastPathComponent)\"…"

                await withTaskGroup(of: Void.self) { @MainActor group in
                    var nextIndex = chunkStart

                    @MainActor
                    func launchNext() {
                        while nextIndex < chunkEnd && !Task.isCancelled {
                            let currentIdx = nextIndex
                            nextIndex += 1
                            // Skip items that were already marked failed due to missing post
                            if case .failed = self.items[currentIdx].status {
                                continue
                            }
                            let item = self.items[currentIdx]
                            self.items[currentIdx].status = .downloading

                            group.addTask { [targetFolder, skipExisting] in
                                let destinationURL = targetFolder.appendingPathComponent(item.targetFilename)

                                if skipExisting && FileManager.default.fileExists(atPath: destinationURL.path) {
                                    await MainActor.run {
                                        self.items[currentIdx].status = .skippedExists(destinationURL)
                                        self.skippedCount += 1
                                    }
                                    return
                                }

                                guard let mediaURL = item.post?.resolvedFileURL else {
                                    await MainActor.run {
                                        self.items[currentIdx].status = .failed("Missing file URL")
                                        self.failedCount += 1
                                    }
                                    return
                                }

                                do {
                                    let data = try await E621APIClient.shared.downloadMediaData(from: mediaURL)
                                    try data.write(to: destinationURL, options: .atomic)
                                    await MainActor.run {
                                        self.items[currentIdx].status = .saved(destinationURL)
                                        self.downloadedCount += 1
                                        self.totalBytesDownloaded += Int64(data.count)
                                    }
                                } catch {
                                    await MainActor.run {
                                        self.items[currentIdx].status = .failed(error.localizedDescription)
                                        self.failedCount += 1
                                    }
                                }
                            }
                            return
                        }
                    }

                    for _ in 0..<min(concurrency, chunkEnd - chunkStart) {
                        launchNext()
                    }

                    while await group.next() != nil {
                        if !Task.isCancelled {
                            launchNext()
                        }
                    }
                }
            }

            if Task.isCancelled {
                statusHeadline = "Stopped — \(downloadedCount) of \(totalPages) pages saved to \"\(targetFolder.lastPathComponent)\"."
            } else {
                statusHeadline = "Completed! Saved \(downloadedCount) pages (\(formattedBytesDownloaded)) in numerical order to \"\(targetFolder.lastPathComponent)\" (\(skippedCount) skipped, \(failedCount) failed)."
            }
            isRunning = false
        }
    }

    func cancelPoolDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        isRunning = false
        statusHeadline = "Cancelled — \(downloadedCount) pages saved, \(skippedCount) skipped."
    }
}
