import Foundation
import AppKit
import Combine

enum BatchDownloadItemStatus: Equatable {
    case queued
    case downloading
    case saved(URL)
    case skippedExists(URL)
    case failed(String)

    var label: String {
        switch self {
        case .queued: return "Queued"
        case .downloading: return "Downloading…"
        case .saved: return "Saved"
        case .skippedExists: return "Skipped (Exists)"
        case .failed(let msg): return "Failed: \(msg)"
        }
    }

    var isFinished: Bool {
        switch self {
        case .saved, .skippedExists, .failed: return true
        case .queued, .downloading: return false
        }
    }
}

struct BatchDownloadItem: Identifiable {
    let id: Int
    let post: E621Post
    let targetFilename: String
    var status: BatchDownloadItemStatus = .queued
}

@MainActor
final class MassDownloaderViewModel: ObservableObject {
    @Published var tagQuery: String = ""
    @Published var ratingFilter: PostRatingFilter = .all
    @Published var sortOrder: PostSortOrder = .newest
    @Published var maxPostsLimit: Int = 100
    @Published var startPage: Int = 1

    @Published var autocompleteSuggestions: [AutocompleteTag] = []
    private var autocompleteTask: Task<Void, Never>?

    @Published var items: [BatchDownloadItem] = []
    @Published var isRunning: Bool = false
    @Published var statusHeadline: String = "Ready to download"
    @Published var activeTargetFolderURL: URL?

    @Published var downloadedCount: Int = 0
    @Published var skippedCount: Int = 0
    @Published var failedCount: Int = 0
    @Published var totalBytesDownloaded: Int64 = 0

    private var batchTask: Task<Void, Never>?

    var effectiveQuery: String {
        var parts: [String] = []
        let trimmed = tagQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            parts.append(trimmed)
        }
        if AppSettings.shared.host == .e926 {
            if !trimmed.contains("rating:") {
                parts.append("rating:s")
            }
        } else if let ratingTag = ratingFilter.tagQuery, !trimmed.contains("rating:") {
            parts.append(ratingTag)
        }
        if let sortTag = sortOrder.tagQuery, !trimmed.contains("order:") {
            parts.append(sortTag)
        }
        return parts.joined(separator: " ")
    }

    var progressFraction: Double {
        guard !items.isEmpty else { return 0 }
        let completed = downloadedCount + skippedCount + failedCount
        return min(1.0, Double(completed) / Double(items.count))
    }

    var formattedBytesDownloaded: String {
        ByteCountFormatter.string(fromByteCount: totalBytesDownloaded, countStyle: .file)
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
        var tokens = tagQuery.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        if tokens.isEmpty {
            tagQuery = tag.name + " "
        } else {
            let last = tokens.removeLast()
            let prefixSymbol = last.hasPrefix("-") ? "-" : (last.hasPrefix("~") ? "~" : "")
            tokens.append(prefixSymbol + tag.name)
            tagQuery = tokens.joined(separator: " ") + " "
        }
        autocompleteSuggestions = []
    }

    func startBatchDownload() {
        guard !isRunning else { return }
        autocompleteSuggestions = []

        isRunning = true
        items = []
        downloadedCount = 0
        skippedCount = 0
        failedCount = 0
        totalBytesDownloaded = 0

        let query = effectiveQuery
        let isUnlimited = (maxPostsLimit <= 0)
        let targetLimit = isUnlimited ? Int.max : maxPostsLimit
        let initialPage = max(1, startPage)
        let settings = AppSettings.shared

        // Resolve target directory (and optional subfolder)
        var targetFolder = settings.downloadDirectoryURL
        if settings.createSubfolderForBatch {
            let folderLabel = query.isEmpty ? "latest_uploads" : query
            let invalidChars = CharacterSet(charactersIn: "/:\\?%*|\"<> ")
            let safeFolder = folderLabel.components(separatedBy: invalidChars)
                .filter { !$0.isEmpty }
                .joined(separator: "_")
            if !safeFolder.isEmpty {
                targetFolder = targetFolder.appendingPathComponent(safeFolder, isDirectory: true)
            }
        }
        try? FileManager.default.createDirectory(at: targetFolder, withIntermediateDirectories: true)
        activeTargetFolderURL = targetFolder

        statusHeadline = "Fetching matching posts for \"\(query.isEmpty ? "latest uploads" : query)\"…"

        batchTask = Task {
            let preset = settings.filenamePreset
            let customTemplate = settings.customFilenameTemplate
            let skipExisting = settings.skipExistingFiles
            let concurrency = max(1, min(8, settings.maxConcurrentDownloads))

            var seenPostIds: Set<Int> = []
            var page = initialPage

            // Fetch and download page-by-page so even "No Limit" starts saving files immediately
            while self.items.count < targetLimit && page <= 750 && !Task.isCancelled {
                let remaining = targetLimit - self.items.count
                let perPage = isUnlimited ? 320 : min(320, max(remaining, 25))
                let limitLabel = isUnlimited ? "No Limit" : "limit \(targetLimit)"
                statusHeadline = "Fetching page \(page) (\(self.items.count) queued, \(limitLabel))…"

                let pagePosts: [E621Post]
                do {
                    pagePosts = try await E621APIClient.shared.fetchPosts(tags: query, page: page, limit: perPage)
                } catch {
                    statusHeadline = "Error fetching page \(page): \(error.localizedDescription)"
                    isRunning = false
                    return
                }

                guard !Task.isCancelled else { break }

                if pagePosts.isEmpty {
                    break
                }

                let usable = pagePosts.filter { $0.resolvedFileURL != nil }
                let newBatchStartIndex = self.items.count
                var addedInPage = 0

                for post in usable where self.items.count < targetLimit {
                    if seenPostIds.insert(post.id).inserted {
                        let newItem = BatchDownloadItem(
                            id: post.id,
                            post: post,
                            targetFilename: post.formattedFilename(preset: preset, customTemplate: customTemplate),
                            status: .queued
                        )
                        self.items.append(newItem)
                        addedInPage += 1
                    }
                }

                if addedInPage > 0 {
                    let batchEndIndex = self.items.count
                    statusHeadline = "Page \(page): Downloading files (\(downloadedCount + skippedCount)/\(self.items.count) processed)…"

                    await withTaskGroup(of: Void.self) { @MainActor group in
                        var nextIndex = newBatchStartIndex

                        @MainActor
                        func launchNext() {
                            guard nextIndex < batchEndIndex, !Task.isCancelled else { return }
                            let currentIdx = nextIndex
                            let item = self.items[currentIdx]
                            nextIndex += 1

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

                                guard let mediaURL = item.post.resolvedFileURL else {
                                    await MainActor.run {
                                        self.items[currentIdx].status = .failed("Missing URL")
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
                        }

                        for _ in 0..<min(concurrency, batchEndIndex - newBatchStartIndex) {
                            launchNext()
                        }

                        while await group.next() != nil {
                            if !Task.isCancelled {
                                launchNext()
                            }
                        }
                    }
                    _ = newBatchStartIndex
                }

                if pagePosts.count < perPage {
                    break
                }
                page += 1
            }

            if self.items.isEmpty && !Task.isCancelled {
                statusHeadline = "No matching downloadable posts found for \"\(query)\"."
                isRunning = false
                return
            }

            if Task.isCancelled {
                statusHeadline = "Stopped — \(downloadedCount) saved, \(skippedCount) skipped, \(failedCount) failed."
            } else {
                statusHeadline = "Completed! \(downloadedCount) saved (\(formattedBytesDownloaded)), \(skippedCount) skipped, \(failedCount) failed."
            }
            isRunning = false
        }
    }

    func cancelBatchDownload() {
        batchTask?.cancel()
        batchTask = nil
        isRunning = false
        statusHeadline = "Cancelled — \(downloadedCount) saved, \(skippedCount) skipped."
    }
}
