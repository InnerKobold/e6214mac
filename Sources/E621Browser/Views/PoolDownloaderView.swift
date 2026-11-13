import SwiftUI
import AppKit

struct PoolDownloaderView: View {
    @ObservedObject var poolDownloaderVM: PoolDownloaderViewModel
    @ObservedObject var browserVM: BrowserViewModel
    @ObservedObject var settings = AppSettings.shared
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LiquidGlassCanvasBackground()

            VStack(spacing: 0) {
                configurationHeader
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 8)

                progressAndStatsBar
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)

                queueListArea
            }

            if !poolDownloaderVM.poolSearchResults.isEmpty && (isSearchFocused || !poolDownloaderVM.poolSearchText.isEmpty) {
                poolSearchDropdownOverlay
                    .padding(.leading, 26)
                    .padding(.top, 56)
            }
        }
    }

    // MARK: - Top Configuration Header

    private var configurationHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Row 1: Search Pool by Name or ID
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "books.vertical.fill")
                        .foregroundStyle(.purple)

                    TextField(
                        "Search pool name or enter Pool ID (e.g., comic, adventure, #12345)…",
                        text: $poolDownloaderVM.poolSearchText
                    )
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .onSubmit {
                        Task { await poolDownloaderVM.performPoolSearch() }
                    }
                    .onChange(of: poolDownloaderVM.poolSearchText) { _, newValue in
                        poolDownloaderVM.updateLivePoolSearch(for: newValue)
                    }

                    if poolDownloaderVM.isSearchingPools {
                        ProgressView()
                            .controlSize(.mini)
                    } else if !poolDownloaderVM.poolSearchText.isEmpty {
                        Button {
                            poolDownloaderVM.poolSearchText = ""
                            poolDownloaderVM.poolSearchResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .liquidGlassCapsule(isActive: isSearchFocused, tint: .purple)

                Button {
                    Task { await poolDownloaderVM.performPoolSearch() }
                } label: {
                    Label("Find Pool", systemImage: "magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))
                .disabled(poolDownloaderVM.poolSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    settings.selectedSettingsTab = 1
                    browserVM.showSettingsSheet = true
                } label: {
                    Label("Base Folder", systemImage: "folder.badge.gearshape")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
                .help("Configure base download directory in Settings")
            }

            // Quick-Select from Followed Pools if available
            if !settings.followedPools.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("Followed Pools:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ForEach(settings.followedPools) { sub in
                            let isSelected = (poolDownloaderVM.selectedPool?.id == sub.poolId)
                            Button {
                                poolDownloaderVM.selectPoolById(sub.poolId, startImmediately: false)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "book.pages.fill")
                                        .font(.system(size: 9))
                                    Text(sub.formattedName)
                                        .font(.caption2.weight(isSelected ? .bold : .medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .liquidGlassCapsule(isActive: isSelected, tint: .purple)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Selected Pool & Sequential Naming Controls
            if let pool = poolDownloaderVM.selectedPool {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(pool.formattedName)
                                    .font(.headline.bold())
                                    .lineLimit(1)

                                Text("Pool #\(pool.id)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)

                                Text("\(pool.postIds.count) pages")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .liquidGlassCapsule(isActive: true, tint: .purple)
                            }

                            HStack(spacing: 6) {
                                Image(systemName: "folder.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.cyan)
                                Text("Target Folder:")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(poolDownloaderVM.resolvedPoolFolderURL.path)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }

                        Spacer()

                        Button {
                            browserVM.openPoolInBrowser(pool.id)
                        } label: {
                            Label("Open in Reader", systemImage: "book.pages")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tint: .purple))

                        if poolDownloaderVM.isRunning {
                            Button {
                                poolDownloaderVM.cancelPoolDownload()
                            } label: {
                                Label("Stop Download", systemImage: "stop.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .red, isProminent: true))
                        } else {
                            Button {
                                poolDownloaderVM.startPoolDownload()
                            } label: {
                                Label("Download \(pool.postIds.count) Pages in Order", systemImage: "arrow.down.to.line.circle.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                        }
                    }

                    HStack(spacing: 12) {
                        Picker("File Numbering", selection: $poolDownloaderVM.namingStyle) {
                            ForEach(PoolPageNamingStyle.allCases) { style in
                                Text(style.rawValue).tag(style)
                            }
                        }
                        .controlSize(.small)
                        .frame(width: 310)
                        .disabled(poolDownloaderVM.isRunning)

                        HStack(spacing: 6) {
                            Text("Folder Name:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField(pool.formattedName, text: $poolDownloaderVM.customFolderNameOverride)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                                .frame(width: 200)
                                .disabled(poolDownloaderVM.isRunning)
                        }

                        Spacer()

                        Text("Example: \(poolDownloaderVM.namingStyle.samplePreview)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .liquidGlassPanel(cornerRadius: 14, tint: .cyan, tintOpacity: 0.05)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .liquidGlassPanel(cornerRadius: 16, tint: .purple, tintOpacity: 0.04)
    }

    // MARK: - Progress & Status Bar

    private var progressAndStatsBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: poolDownloaderVM.isRunning ? "arrow.down.circle.dotted" : "checkmark.circle")
                    .foregroundStyle(poolDownloaderVM.isRunning ? .cyan : .secondary)
                Text(poolDownloaderVM.statusHeadline)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                HStack(spacing: 12) {
                    Label("\(poolDownloaderVM.downloadedCount) saved", systemImage: "checkmark.circle.fill")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.green)

                    Label("\(poolDownloaderVM.skippedCount) skipped", systemImage: "arrow.uturn.right.circle.fill")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.orange)

                    if poolDownloaderVM.failedCount > 0 {
                        Label("\(poolDownloaderVM.failedCount) failed", systemImage: "xmark.octagon.fill")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.red)
                    }

                    Text(poolDownloaderVM.formattedBytesDownloaded)
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.cyan)

                    let folderToOpen = poolDownloaderVM.activeTargetFolderURL ?? (poolDownloaderVM.selectedPool != nil ? poolDownloaderVM.resolvedPoolFolderURL : settings.downloadDirectoryURL)
                    Button {
                        try? FileManager.default.createDirectory(at: folderToOpen, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(folderToOpen)
                    } label: {
                        Label("Open Pool Folder", systemImage: "folder.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .blue))
                }
            }

            ProgressView(value: poolDownloaderVM.progressFraction)
                .tint(.cyan)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlassPanel(cornerRadius: 14)
    }

    // MARK: - Sequential Queue List

    private var queueListArea: some View {
        Group {
            if poolDownloaderVM.items.isEmpty {
                ContentUnavailableView {
                    Label(
                        poolDownloaderVM.selectedPool != nil
                            ? "Ready to Download \"\(poolDownloaderVM.selectedPool!.formattedName)\""
                            : "Dedicated Sequential Pool Downloader",
                        systemImage: "list.number"
                    )
                } description: {
                    if let pool = poolDownloaderVM.selectedPool {
                        Text("Click \"Download \(pool.postIds.count) Pages in Order\" above to create folder \"\(poolDownloaderVM.sanitizedPoolFolderName)\" and save all pages in numerical order (\(poolDownloaderVM.namingStyle.samplePreview)).")
                    } else {
                        Text("Search for a pool above (or click \"Download Pool\" on any pool in the Pool Browser) to automatically create a folder named after the pool and download its pages in numerical reading order (001, 002, 003…).")
                    }
                } actions: {
                    if let pool = poolDownloaderVM.selectedPool {
                        Button {
                            poolDownloaderVM.startPoolDownload()
                        } label: {
                            Label("Start Downloading \(pool.postIds.count) Pages", systemImage: "arrow.down.to.line.circle.fill")
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                    } else {
                        Button {
                            browserVM.sidebarSelection = .pools
                        } label: {
                            Label("Browse Pools Directory", systemImage: "books.vertical.fill")
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))
                    }
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(poolDownloaderVM.items) { item in
                            poolDownloadRow(item: item)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private func poolDownloadRow(item: PoolDownloadItem) -> some View {
        HStack(spacing: 12) {
            // Page Number Badge
            Text("#\(item.pageNumber)")
                .font(.system(size: 12, weight: .heavy).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 44, height: 32)
                .background(Color.purple.opacity(0.75), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            // Thumbnail Preview
            RemoteImageView(url: item.post?.resolvedPreviewURL, contentMode: .fill)
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.targetFilename)
                        .font(.callout.monospaced().weight(.semibold))
                        .lineLimit(1)

                    Text("Page \(item.pageNumber) of \(item.totalPages)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.purple)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.16), in: Capsule())
                }

                HStack(spacing: 8) {
                    Text("Post #\(item.postId)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)

                    if let post = item.post {
                        Text("• \(post.dimensionsText) • \(post.formattedFileSize)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            statusBadge(for: item.status)

            if case .saved(let fileURL) = item.status {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                } label: {
                    Image(systemName: "magnifyingglass.circle")
                }
                .buttonStyle(.borderless)
                .help("Reveal in Finder")
            } else if case .skippedExists(let fileURL) = item.status {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                } label: {
                    Image(systemName: "magnifyingglass.circle")
                }
                .buttonStyle(.borderless)
                .help("Reveal in Finder")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .liquidGlassPanel(cornerRadius: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            if let post = item.post {
                browserVM.selectedPost = post
            }
        }
    }

    @ViewBuilder
    private func statusBadge(for status: BatchDownloadItemStatus) -> some View {
        switch status {
        case .queued:
            Text("Queued")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.secondary.opacity(0.14), in: Capsule())
        case .downloading:
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                Text("Downloading…")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.cyan)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.cyan.opacity(0.15), in: Capsule())
        case .saved:
            Label("Saved", systemImage: "checkmark.circle.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.green)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.green.opacity(0.15), in: Capsule())
        case .skippedExists:
            Label("Skipped (Exists)", systemImage: "arrow.uturn.right.circle.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.orange.opacity(0.15), in: Capsule())
        case .failed(let msg):
            Label(msg, systemImage: "exclamationmark.triangle.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.red)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.red.opacity(0.15), in: Capsule())
        }
    }

    // MARK: - Pool Search Results Dropdown

    private var poolSearchDropdownOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Select a Pool to Download")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    poolDownloaderVM.poolSearchResults = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)

            Divider().opacity(0.35)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(poolDownloaderVM.poolSearchResults) { pool in
                        HStack(spacing: 10) {
                            Image(systemName: "books.vertical.fill")
                                .font(.caption)
                                .foregroundStyle(pool.isSeries ? .purple : .cyan)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(pool.formattedName)
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text("Pool #\(pool.id) • \(pool.categoryDisplay) • \(pool.postCount) pages")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button {
                                poolDownloaderVM.selectPool(pool, startImmediately: false)
                            } label: {
                                Text("Select")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .purple))

                            Button {
                                poolDownloaderVM.selectPool(pool, startImmediately: true)
                            } label: {
                                Label("Download Now", systemImage: "arrow.down.to.line")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)

                        Divider().opacity(0.25)
                    }
                }
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 500)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .liquidGlassPanel(cornerRadius: 14, tint: .purple, tintOpacity: 0.06, shadowRadius: 20)
    }
}
