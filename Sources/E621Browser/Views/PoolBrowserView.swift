import SwiftUI
import AppKit

struct PoolCardView: View {
    let pool: E621Pool
    let coverPost: E621Post?
    let isFollowed: Bool
    let onOpenPool: () -> Void
    let onToggleFollowPool: () -> Void
    let onMassDownloadPool: () -> Void
    let onSearchPoolInGrid: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var loadHighResCover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(1.0, contentMode: .fit)
                .overlay {
                    if let cover = coverPost {
                        if isHovered {
                            ZStack {
                                Color(red: 0.04, green: 0.07, blue: 0.14)
                                RemoteImageView(
                                    url: loadHighResCover ? (cover.resolvedSampleURL ?? cover.resolvedPreviewURL) : cover.resolvedPreviewURL,
                                    contentMode: .fit
                                )
                            }
                        } else {
                            RemoteImageView(url: cover.resolvedPreviewURL, contentMode: .fill)
                        }
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.08)
                            VStack(spacing: 6) {
                                Image(systemName: "books.vertical.fill")
                                    .font(.title)
                                    .foregroundStyle(.secondary)
                                Text("\(pool.postCount) pages")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .overlay {
                    VStack {
                        HStack(spacing: 6) {
                            Text(pool.categoryDisplay)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(
                                    (pool.isSeries ? Color.purple : Color.cyan).opacity(0.86),
                                    in: Capsule()
                                )

                            Spacer()

                            Label("\(pool.postCount)", systemImage: "book.pages.fill")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.65), in: Capsule())
                        }
                        .padding(7)

                        Spacer()

                        HStack {
                            Spacer()
                            Button {
                                onToggleFollowPool()
                            } label: {
                                Image(systemName: isFollowed ? "bell.badge.fill" : "bell")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(isFollowed ? .pink : .white)
                                    .padding(6)
                                    .background(Color.black.opacity(0.68), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help(isFollowed ? "Unfollow Pool Updates" : "Follow Pool for New Pages")
                        }
                        .padding(7)
                    }
                }
                .clipped()

            VStack(alignment: .leading, spacing: 4) {
                Text(pool.formattedName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(height: 32, alignment: .topLeading)

                HStack {
                    if let creator = pool.creatorName, !creator.isEmpty {
                        Text("by \(creator)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Pool #\(pool.id)")
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("#\(pool.id)")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.11, green: 0.16, blue: 0.26).opacity(0.92),
                        Color(red: 0.07, green: 0.11, blue: 0.19).opacity(0.95)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.white.opacity(0.20))
                    .frame(height: 0.7)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isHovered
                            ? [Color.white.opacity(0.80), Color.purple.opacity(0.55), Color.cyan.opacity(0.45)]
                            : [Color.white.opacity(0.32), Color.white.opacity(0.08), Color.white.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isHovered ? 1.8 : 1.0
                )
        )
        .scaleEffect(isHovered ? 1.08 : 1.0)
        .zIndex(isHovered ? 50 : 0)
        .contentShape(Rectangle())
        .onTapGesture {
            isHovered = false
            loadHighResCover = false
            onOpenPool()
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
            if hovering {
                Task {
                    try? await Task.sleep(for: .milliseconds(160))
                    if isHovered {
                        loadHighResCover = true
                    }
                }
            } else {
                loadHighResCover = false
            }
        }
        .contextMenu {
            Button {
                isHovered = false
                loadHighResCover = false
                onOpenPool()
            } label: {
                Label("Open Pool Reader (\(pool.postCount) pages)", systemImage: "book.pages")
            }

            Button {
                onToggleFollowPool()
            } label: {
                Label(
                    isFollowed ? "Unfollow Pool Updates" : "Follow Pool for New Pages",
                    systemImage: isFollowed ? "bell.slash" : "bell.badge"
                )
            }

            Button {
                onMassDownloadPool()
            } label: {
                Label("Download Pool in Sequential Order…", systemImage: "list.number")
            }

            Button {
                onSearchPoolInGrid()
            } label: {
                Label("Search pool:\(pool.id) in Browse Uploads", systemImage: "magnifyingglass")
            }

            Divider()

            if let webURL = URL(string: "https://\(AppSettings.shared.host.rawValue)/pools/\(pool.id)") {
                Link(destination: webURL) {
                    Label("Open Pool #\(pool.id) in Browser", systemImage: "safari")
                }
            }
        }
    }
}

struct PoolBrowserView: View {
    @ObservedObject var poolVM: PoolBrowserViewModel
    @ObservedObject var browserVM: BrowserViewModel
    @ObservedObject var massDownloaderVM: MassDownloaderViewModel
    @ObservedObject var settings = AppSettings.shared
    @Binding var showInspector: Bool
    @ViewState private var needsFallbackScrollRestore = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            LiquidGlassCanvasBackground()

            poolDirectoryContent
                .opacity(poolVM.activePool == nil ? 1 : 0)
                .allowsHitTesting(poolVM.activePool == nil)
                .disabled(poolVM.activePool != nil)
                .accessibilityHidden(poolVM.activePool != nil)

            if let activePool = poolVM.activePool {
                activePoolReaderContent(for: activePool)
                    .zIndex(1)
            }
        }
        .task {
            await poolVM.ensureInitialLoad()
        }
    }

    // MARK: - Pool Directory Grid

    private var poolDirectoryContent: some View {
        Group {
            if poolVM.isLoadingPools && poolVM.pools.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Loading pools from \(AppSettings.shared.host.rawValue)…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = poolVM.errorMessage, poolVM.pools.isEmpty {
                ContentUnavailableView {
                    Label("Unable to Load Pools", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button("Retry") {
                        Task { await poolVM.loadPools(resetPage: false) }
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                }
                .padding(24)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if poolVM.pools.isEmpty {
                ContentUnavailableView(
                    "No Pools Found",
                    systemImage: "books.vertical",
                    description: Text("No pools matched \"\(poolVM.searchText)\".")
                )
                .padding(24)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: browserVM.thumbnailSize, maximum: browserVM.thumbnailSize + 55), spacing: 16)],
                                spacing: 16
                            ) {
                                ForEach(poolVM.pools) { pool in
                                    PoolCardView(
                                        pool: pool,
                                        coverPost: poolVM.coverPostsByPoolId[pool.id].flatMap { settings.isPostBlacklisted($0) ? nil : $0 },
                                        isFollowed: AppSettings.shared.isFollowingPool(pool.id),
                                        onOpenPool: {
                                            poolVM.openPool(pool)
                                        },
                                        onToggleFollowPool: {
                                            browserVM.toggleFollowPool(pool)
                                        },
                                        onMassDownloadPool: {
                                            sendPoolToMassDownloader(pool)
                                        },
                                        onSearchPoolInGrid: {
                                            browserVM.searchForTag("pool:\(pool.id)")
                                        }
                                    )
                                    .id(pool.id)
                                }
                            }
                            .padding(24)
                        }
                    }
                    .id(poolVM.poolsScrollResetToken)
                    .onAppear {
                        if let targetPoolId = poolVM.lastOpenedPoolId,
                           poolVM.pools.contains(where: { $0.id == targetPoolId }) {
                            if poolVM.activePool == nil {
                                DispatchQueue.main.async {
                                    scrollProxy.scrollTo(targetPoolId, anchor: .center)
                                }
                                poolVM.clearLastOpenedPoolId()
                            } else {
                                needsFallbackScrollRestore = true
                                DispatchQueue.main.async {
                                    scrollProxy.scrollTo(targetPoolId, anchor: .center)
                                }
                            }
                        }
                    }
                    .onChange(of: poolVM.activePool == nil) { _, isDirectoryVisible in
                        guard isDirectoryVisible else { return }
                        if needsFallbackScrollRestore {
                            needsFallbackScrollRestore = false
                            if let targetPoolId = poolVM.lastOpenedPoolId,
                               poolVM.pools.contains(where: { $0.id == targetPoolId }) {
                                DispatchQueue.main.async {
                                    scrollProxy.scrollTo(targetPoolId, anchor: .center)
                                }
                            }
                        }
                        poolVM.clearLastOpenedPoolId()
                    }
                    .onChange(of: poolVM.poolsScrollResetToken) { _, _ in
                        needsFallbackScrollRestore = false
                    }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            poolSearchHeader
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            poolDirectoryFooter
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
        }
    }

    private var poolSearchHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "books.vertical.fill")
                        .foregroundStyle(.purple)

                    TextField("Search pool names (e.g., comic, adventure, chapter)…", text: $poolVM.searchText)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            poolVM.performSearch()
                        }

                    if !poolVM.searchText.isEmpty {
                        Button {
                            poolVM.searchText = ""
                            poolVM.performSearch()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .liquidGlassCapsule(isActive: false, tint: .purple)

                Button {
                    poolVM.performSearch()
                } label: {
                    Text("Search Pools")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))
            }

            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Text("Category:")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    ForEach(PoolCategoryFilter.allCases) { filter in
                        let isSelected = poolVM.categoryFilter == filter
                        Button {
                            poolVM.categoryFilter = filter
                            poolVM.performSearch()
                        } label: {
                            Text(filter.rawValue)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .liquidGlassCapsule(isActive: isSelected, tint: .purple)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                Picker("Sort", selection: $poolVM.sortOrder) {
                    ForEach(PoolSortOrder.allCases) { order in
                        Text(order.displayName).tag(order)
                    }
                }
                .controlSize(.small)
                .frame(width: 185)
                .onChange(of: poolVM.sortOrder) { _, _ in
                    poolVM.performSearch()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .liquidGlassPanel(cornerRadius: 16, tint: .purple, tintOpacity: 0.04)
    }

    private var poolDirectoryFooter: some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "books.vertical")
                    .font(.caption)
                    .foregroundStyle(.purple)
                Text(poolVM.searchText.isEmpty ? "Browsing All Pools (\(poolVM.sortOrder.displayName))" : "Pool Query: \(poolVM.searchText)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if poolVM.isLoadingPools {
                ProgressView()
                    .controlSize(.small)
                    .padding(.trailing, 6)
            }

            HStack(spacing: 8) {
                Button {
                    poolVM.previousPage()
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple))
                .disabled(poolVM.currentPage <= 1 || poolVM.isLoadingPools)

                Text("Page \(poolVM.currentPage)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)

                Button {
                    poolVM.nextPage()
                } label: {
                    Label("Next", systemImage: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple))
                .disabled(poolVM.pools.isEmpty || poolVM.isLoadingPools)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .liquidGlassCapsule(isActive: false)
    }

    // MARK: - Active Pool Reader View

    private func activePoolReaderContent(for pool: E621Pool) -> some View {
        Group {
            if poolVM.isLoadingPoolPosts && poolVM.activePoolPosts.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Loading \(pool.postCount) pages for \"\(pool.formattedName)\"…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if poolVM.visibleActivePoolPosts.isEmpty {
                ContentUnavailableView {
                    Label(
                        poolVM.hiddenActivePoolPostsCount > 0 ? "All Pages Hidden by Blacklist" : "No Pages Available",
                        systemImage: poolVM.hiddenActivePoolPostsCount > 0 ? "eye.slash" : "book.closed"
                    )
                } description: {
                    Text(
                        poolVM.hiddenActivePoolPostsCount > 0
                            ? "\(poolVM.hiddenActivePoolPostsCount) page\(poolVM.hiddenActivePoolPostsCount == 1 ? "" : "s") on this pool page matched your Tag Blacklist."
                            : "This pool does not contain any visible posts."
                    )
                } actions: {
                    if poolVM.hiddenActivePoolPostsCount > 0 {
                        HStack(spacing: 10) {
                            Button("Disable Blacklist") {
                                settings.blacklistEnabled = false
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .orange))

                            Button("Manage Blacklist…") {
                                settings.selectedSettingsTab = 4
                                browserVM.showSettingsSheet = true
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                        }
                    }
                }
                .padding(24)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: browserVM.thumbnailSize, maximum: browserVM.thumbnailSize + 50), spacing: 16)],
                            spacing: 16
                        ) {
                            ForEach(Array(poolVM.visibleActivePoolPosts.enumerated()), id: \.element.id) { index, post in
                                let pageNumber = pool.postIds.firstIndex(of: post.id).map { $0 + 1 }
                                    ?? ((poolVM.activePoolPage - 1) * 75 + index + 1)
                                VStack(spacing: 4) {
                                    PostThumbnailCard(
                                        post: post,
                                        isSelected: browserVM.selectedPost?.id == post.id,
                                        isFavoriting: browserVM.favoritingPostIds.contains(post.id),
                                        onSelect: {
                                            browserVM.selectedPost = post
                                            if !showInspector {
                                                showInspector = true
                                            }
                                        },
                                        onToggleFavorite: {
                                            browserVM.toggleFavorite(for: post)
                                        },
                                        onQuickDownload: {
                                            browserVM.downloadPost(post, promptForLocation: false)
                                        },
                                        onSaveAs: {
                                            browserVM.downloadPost(post, promptForLocation: true)
                                        }
                                    )

                                    Text("Page \(pageNumber) of \(pool.postIds.count)")
                                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(24)
                    }
                }
                .id(poolVM.activePoolScrollResetToken)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            activePoolHeader(for: pool)
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if poolVM.totalActivePoolPages > 1 {
                activePoolFooter(for: pool)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
            }
        }
    }

    private func activePoolHeader(for pool: E621Pool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    poolVM.closeActivePool()
                } label: {
                    Label("All Pools", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(pool.formattedName)
                            .font(.headline.bold())
                            .lineLimit(1)

                        Text(pool.categoryDisplay)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .liquidGlassCapsule(isActive: true, tint: pool.isSeries ? .purple : .cyan)
                            .fixedSize(horizontal: true, vertical: false)

                        Text("\(pool.postCount) pages")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    if let desc = pool.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(desc.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                let isFollowingPool = AppSettings.shared.isFollowingPool(pool.id)
                Button {
                    browserVM.toggleFollowPool(pool)
                } label: {
                    Label(
                        isFollowingPool ? "Following Pool" : "Follow Pool",
                        systemImage: isFollowingPool ? "bell.badge.fill" : "bell"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isFollowingPool ? .white : .primary)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .pink, isProminent: isFollowingPool))
                .help("Follow this pool to see newly added pages on launch")

                Button {
                    sendPoolToMassDownloader(pool)
                } label: {
                    Label("Download Pool", systemImage: "list.number")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                .help("Download all pages in sequential numerical order into a folder named after this pool")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .liquidGlassPanel(cornerRadius: 16, tint: .purple, tintOpacity: 0.05)
    }

    private func activePoolFooter(for pool: E621Pool) -> some View {
        HStack {
            Text("\(pool.formattedName) • \(pool.postIds.count) total pages")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            HStack(spacing: 8) {
                Button {
                    poolVM.previousActivePoolPage()
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple))
                .disabled(poolVM.activePoolPage <= 1 || poolVM.isLoadingPoolPosts)

                Text("Batch \(poolVM.activePoolPage) of \(poolVM.totalActivePoolPages)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)

                Button {
                    poolVM.nextActivePoolPage()
                } label: {
                    Label("Next", systemImage: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple))
                .disabled(poolVM.activePoolPage >= poolVM.totalActivePoolPages || poolVM.isLoadingPoolPosts)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .liquidGlassCapsule(isActive: false)
    }

    private func sendPoolToMassDownloader(_ pool: E621Pool) {
        browserVM.openPoolInDownloader(pool)
    }
}
