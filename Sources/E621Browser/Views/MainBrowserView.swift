import SwiftUI

struct MainBrowserView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var settings = AppSettings.shared
    @StateObject private var massDownloaderVM = MassDownloaderViewModel()
    @StateObject private var poolDownloaderVM = PoolDownloaderViewModel()
    @StateObject private var poolBrowserVM = PoolBrowserViewModel()
    @ObservedObject private var followedTagsVM = FollowedTagsViewModel.shared
    @ObservedObject private var followedPoolsVM = FollowedPoolsViewModel.shared
    @ObservedObject private var monitor = BackgroundMonitorManager.shared
    @ViewState private var showInspector: Bool = true
    @FocusState private var isSearchFieldFocused: Bool

    var body: some View {
        NavigationSplitView {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 195, ideal: 220, max: 265)
        } detail: {
            HSplitView {
                Group {
                    switch viewModel.sidebarSelection {
                    case .followedTags:
                        FollowedTagsView(
                            followedVM: followedTagsVM,
                            browserVM: viewModel,
                            massDownloaderVM: massDownloaderVM,
                            showInspector: $showInspector
                        )
                    case .massDownloader:
                        MassDownloaderView(downloaderVM: massDownloaderVM, browserVM: viewModel)
                    case .pools:
                        PoolBrowserView(
                            poolVM: poolBrowserVM,
                            browserVM: viewModel,
                            massDownloaderVM: massDownloaderVM,
                            showInspector: $showInspector
                        )
                    case .followedPools:
                        FollowedPoolsView(
                            followedPoolsVM: followedPoolsVM,
                            poolBrowserVM: poolBrowserVM,
                            browserVM: viewModel,
                            massDownloaderVM: massDownloaderVM,
                            showInspector: $showInspector
                        )
                    case .poolDownloader:
                        PoolDownloaderView(
                            poolDownloaderVM: poolDownloaderVM,
                            browserVM: viewModel
                        )
                    default:
                        centerFeedColumn
                    }
                }
                .frame(minWidth: 440, maxWidth: .infinity, maxHeight: .infinity)

                if showInspector {
                    if let selected = viewModel.selectedPost {
                        let isGalleryActiveOnFeed = (
                            viewModel.layoutMode == .gallery &&
                            viewModel.sidebarSelection != .pools &&
                            viewModel.sidebarSelection != .followedPools &&
                            viewModel.sidebarSelection != .followedTags &&
                            viewModel.sidebarSelection != .poolDownloader &&
                            viewModel.sidebarSelection != .massDownloader
                        )
                        PostDetailInspectorView(
                            post: selected,
                            viewModel: viewModel,
                            showMediaPreview: !isGalleryActiveOnFeed
                        )
                        .frame(minWidth: 340, idealWidth: 430, maxWidth: 640)
                    } else {
                        ZStack {
                            LiquidGlassCanvasBackground()
                            ContentUnavailableView(
                                "No Post Selected",
                                systemImage: "photo.on.rectangle.angled",
                                description: Text("Click any upload in the grid to inspect full media, tags, and favorite options.")
                            )
                            .padding(24)
                            .liquidGlassPanel(cornerRadius: 20)
                            .padding(24)
                        }
                        .frame(minWidth: 320, idealWidth: 380, maxWidth: 500)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("Host", selection: $settings.host) {
                    Text("e621").tag(E621Host.e621)
                    Text("e926 (Safe)").tag(E621Host.e926)
                }
                .pickerStyle(.segmented)
                .frame(width: 145)
                .onChange(of: settings.host) { _, _ in
                    viewModel.performSearch()
                }
                .help("Switch between e621.net and e926.net")

                Picker("View Mode", selection: $viewModel.layoutMode) {
                    ForEach(BrowseLayoutMode.allCases) { mode in
                        Label(mode.rawValue, systemImage: mode.iconName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 135)
                .help("Switch between Grid View and Gallery View")

                if viewModel.layoutMode == .grid {
                    HStack(spacing: 4) {
                        Image(systemName: "square.grid.3x3")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Slider(value: $viewModel.thumbnailSize, in: 130...300)
                            .frame(width: 85)
                    }
                    .help("Adjust thumbnail grid size")
                }

                Button {
                    Task { await viewModel.loadPosts(resetPage: false) }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: [.command])
                .help("Refresh current page (⌘R)")

                Menu {
                    Button {
                        monitor.openFollowedTagsFromMenuBar()
                    } label: {
                        Label(
                            monitor.newTagPostsBadgeCount == 1
                                ? "Followed Tags: 1 New Post Available"
                                : "Followed Tags: \(monitor.newTagPostsBadgeCount) New Posts Available",
                            systemImage: monitor.newTagPostsBadgeCount > 0 ? "bell.badge.fill" : "bell"
                        )
                    }

                    Button {
                        monitor.openFollowedPoolsFromMenuBar()
                    } label: {
                        Label(
                            monitor.newPoolPagesBadgeCount == 1
                                ? "Followed Pools: 1 New Pool Page Available"
                                : "Followed Pools: \(monitor.newPoolPagesBadgeCount) New Pool Pages Available",
                            systemImage: monitor.newPoolPagesBadgeCount > 0 ? "book.pages.fill" : "books.vertical"
                        )
                    }

                    Divider()

                    Button {
                        monitor.checkNowFromMenuBar()
                    } label: {
                        Label(
                            monitor.isBackgroundChecking ? "Checking Now…" : "Check Followed Tags & Pools Now",
                            systemImage: "arrow.clockwise"
                        )
                    }
                    .disabled(monitor.isBackgroundChecking)

                    if monitor.totalBadgeCount > 0 {
                        Button {
                            monitor.clearAllNewFromMenuBar()
                        } label: {
                            Label("Clear All New Posts & Pool Pages (\(monitor.totalBadgeCount))", systemImage: "checkmark.circle")
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: monitor.totalBadgeCount > 0 ? "pawprint.circle.fill" : "pawprint.fill")
                            .foregroundStyle(monitor.totalBadgeCount > 0 ? .pink : .primary)
                        if monitor.totalBadgeCount > 0 {
                            Text("\(monitor.totalBadgeCount)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.pink)
                        }
                    }
                }
                .help("Followed Tags & Pools Updates (\(monitor.newTagPostsBadgeCount) tag posts, \(monitor.newPoolPagesBadgeCount) pool pages)")

                Button {
                    viewModel.showSettingsSheet = true
                } label: {
                    Label("Account & Settings", systemImage: settings.hasCredentials ? "person.crop.circle.badge.checkmark" : "person.crop.circle.badge.exclamationmark")
                }
                .help("Configure e621 Username & API Key")

                Button {
                    withAnimation(.snappy) {
                        showInspector.toggle()
                    }
                } label: {
                    Label("Toggle Inspector", systemImage: "sidebar.right")
                }
                .help("Show or hide Post Inspector")
            }
        }
        .sheet(isPresented: $viewModel.showSettingsSheet) {
            SettingsView(onDismiss: {
                viewModel.showSettingsSheet = false
                if case .favorites = viewModel.sidebarSelection {
                    Task { await viewModel.loadPosts(resetPage: true) }
                }
            })
        }
        .background(MainWindowAccessor())
        .task {
            PostQuickLookManager.shared.browserViewModel = viewModel
            BackgroundMonitorManager.shared.configure(browserVM: viewModel)
            await viewModel.ensureInitialLoad()
            await followedTagsVM.performStartupCheckIfNeeded(browserVM: viewModel)
            await followedPoolsVM.performStartupCheckIfNeeded(browserVM: viewModel)
            BackgroundMonitorManager.shared.updateBadgeAndMenu()
        }
        .onChange(of: viewModel.requestedPoolIdToOpen) { _, poolId in
            if let poolId {
                poolBrowserVM.openPoolById(poolId)
                viewModel.requestedPoolIdToOpen = nil
            }
        }
        .onChange(of: viewModel.requestedTagToFollow) { _, tagQuery in
            if let tagQuery {
                followedTagsVM.followTagQuery(tagQuery)
                viewModel.requestedTagToFollow = nil
            }
        }
        .onChange(of: viewModel.requestedPoolToFollow) { _, pool in
            if let pool {
                followedPoolsVM.followPool(pool)
                viewModel.requestedPoolToFollow = nil
            }
        }
        .onChange(of: viewModel.requestedPoolIdToFollow) { _, poolId in
            if let poolId {
                followedPoolsVM.followPoolById(poolId)
                viewModel.requestedPoolIdToFollow = nil
            }
        }
        .onChange(of: viewModel.requestedPoolForDownloader) { _, pool in
            if let pool {
                poolDownloaderVM.selectPool(pool, startImmediately: true)
                viewModel.requestedPoolForDownloader = nil
            }
        }
        .onChange(of: viewModel.requestedPoolIdForDownloader) { _, poolId in
            if let poolId {
                poolDownloaderVM.selectPoolById(poolId, startImmediately: true)
                viewModel.requestedPoolIdForDownloader = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .didImportTagsAndPoolsData)) { _ in
            Task {
                await followedTagsVM.checkAllFollowedTags()
                await followedPoolsVM.checkAllFollowedPools()
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = viewModel.statusToast {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.cyan)
                    Text(toast)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .liquidGlassCapsule(isActive: true, tint: .cyan)
                .padding(.bottom, 58)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Sidebar

    private var sidebarContent: some View {
        List(selection: $viewModel.sidebarSelection) {
            Section("Explore") {
                NavigationLink(value: SidebarDestination.browse) {
                    Label("Browse Uploads", systemImage: "square.grid.2x2")
                }

                NavigationLink(value: SidebarDestination.favorites) {
                    HStack {
                        Label("My Favorites", systemImage: "heart.fill")
                        Spacer()
                        if !settings.hasCredentials {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink(value: SidebarDestination.followedTags) {
                    HStack {
                        Label("Followed Tags", systemImage: "bell.badge.fill")
                        Spacer()
                        if followedTagsVM.isChecking {
                            ProgressView()
                                .controlSize(.mini)
                        } else if followedTagsVM.totalNewPostsCount > 0 {
                            Text("\(followedTagsVM.totalNewPostsCount) NEW")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.pink, in: Capsule())
                        }
                    }
                }

                NavigationLink(value: SidebarDestination.pools) {
                    Label("Pool Browser", systemImage: "books.vertical.fill")
                }

                NavigationLink(value: SidebarDestination.followedPools) {
                    HStack {
                        Label("Followed Pools", systemImage: "book.pages.fill")
                        Spacer()
                        if followedPoolsVM.isChecking {
                            ProgressView()
                                .controlSize(.mini)
                        } else if followedPoolsVM.totalNewPagesCount > 0 {
                            Text("\(followedPoolsVM.totalNewPagesCount) NEW")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.purple, in: Capsule())
                        }
                    }
                }

                NavigationLink(value: SidebarDestination.poolDownloader) {
                    HStack {
                        Label("Pool Downloader", systemImage: "list.number")
                        Spacer()
                        if poolDownloaderVM.isRunning {
                            ProgressView()
                                .controlSize(.mini)
                        }
                    }
                }

                NavigationLink(value: SidebarDestination.massDownloader) {
                    HStack {
                        Label("Mass Downloader", systemImage: "arrow.down.to.line.circle.fill")
                        Spacer()
                        if massDownloaderVM.isRunning {
                            ProgressView()
                                .controlSize(.mini)
                        }
                    }
                }
            }

            Section("Saved Tag Searches") {
                ForEach(settings.savedSearches, id: \.self) { query in
                    NavigationLink(value: SidebarDestination.savedSearch(query)) {
                        Label(query, systemImage: "tag")
                            .lineLimit(1)
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            settings.toggleSavedSearch(query)
                        } label: {
                            Label("Remove Saved Search", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                settings.selectedSettingsTab = 0
                viewModel.showSettingsSheet = true
            } label: {
                HStack(spacing: 9) {
                    Circle()
                        .fill(settings.hasCredentials ? Color.green : Color.orange)
                        .frame(width: 9, height: 9)
                        .shadow(color: (settings.hasCredentials ? Color.green : Color.orange).opacity(0.6), radius: 4)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(settings.hasCredentials ? settings.username : "Not Signed In")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(settings.hasCredentials ? "API Key Active" : "Click to set API Key")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "gearshape.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .liquidGlassPanel(cornerRadius: 12, shadowRadius: 6)
                .padding(8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Center Feed Column

    private var centerFeedColumn: some View {
        ZStack(alignment: .topLeading) {
            LiquidGlassCanvasBackground()

            mainGridArea
                .safeAreaInset(edge: .top, spacing: 0) {
                    searchAndFilterHeader
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    paginationFooter
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                }

            // Autocomplete Floating Liquid Glass Dropdown
            if !viewModel.autocompleteSuggestions.isEmpty && isSearchFieldFocused {
                autocompleteOverlay
                    .padding(.leading, 26)
                    .padding(.top, 56)
            }
        }
    }

    private var searchAndFilterHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.cyan)

                    TextField(
                        viewModel.sidebarSelection == .favorites
                            ? "Filter within your favorites (e.g., wolf rating:s)…"
                            : "Search e621 tags (e.g., canine solo order:score)…",
                        text: $viewModel.searchText
                    )
                    .textFieldStyle(.plain)
                    .focused($isSearchFieldFocused)
                    .onSubmit {
                        viewModel.performSearch()
                    }
                    .onChange(of: viewModel.searchText) { _, newValue in
                        viewModel.updateAutocomplete(for: newValue)
                    }

                    if !viewModel.searchText.isEmpty {
                        Button {
                            viewModel.searchText = ""
                            viewModel.autocompleteSuggestions = []
                            viewModel.performSearch()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .liquidGlassCapsule(isActive: isSearchFieldFocused, tint: .cyan)

                Button {
                    viewModel.performSearch()
                } label: {
                    Text("Search")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))

                Button {
                    massDownloaderVM.tagQuery = viewModel.effectiveQuery
                    massDownloaderVM.ratingFilter = viewModel.ratingFilter
                    massDownloaderVM.sortOrder = viewModel.sortOrder
                    viewModel.sidebarSelection = .massDownloader
                } label: {
                    Image(systemName: "arrow.down.to.line")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .blue))
                .help("Open Mass Downloader with current search tags")

                if !viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let isFollowing = settings.isFollowingTag(viewModel.searchText)
                    Button {
                        viewModel.toggleFollowTag(viewModel.searchText)
                    } label: {
                        Image(systemName: isFollowing ? "bell.badge.fill" : "bell")
                            .font(.subheadline)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .pink, isProminent: isFollowing))
                    .help(isFollowing ? "Unfollow this tag's upload history" : "Follow this tag or tag set for new uploads since last open")

                    let isSaved = settings.isSavedSearch(viewModel.searchText)
                    Button {
                        settings.toggleSavedSearch(viewModel.searchText)
                    } label: {
                        Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                            .font(.subheadline)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .orange, isProminent: isSaved))
                    .help(isSaved ? "Remove from Saved Searches" : "Save current tag query to Sidebar")
                }
            }

            HStack(spacing: 10) {
                if settings.host == .e621 {
                    HStack(spacing: 5) {
                        Text("Rating:")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        ForEach(PostRatingFilter.allCases) { filter in
                            let isSelected = viewModel.ratingFilter == filter
                            Button {
                                viewModel.ratingFilter = filter
                                viewModel.performSearch()
                            } label: {
                                Text(filter.rawValue)
                                    .font(.caption.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .liquidGlassCapsule(isActive: isSelected, tint: .cyan)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    Label("e926 Safe Mode Active", systemImage: "checkmark.shield.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .liquidGlassCapsule(isActive: true, tint: .green)
                }

                Spacer()

                HStack(spacing: 4) {
                    ForEach(BrowseLayoutMode.allCases) { mode in
                        let isSelected = viewModel.layoutMode == mode
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                viewModel.layoutMode = mode
                            }
                        } label: {
                            Label(mode.rawValue, systemImage: mode.iconName)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .liquidGlassCapsule(isActive: isSelected, tint: .cyan)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if viewModel.sidebarSelection == .favorites {
                    if viewModel.isUsingRecentlyFavoritedOrder {
                        Label("Recently Favorited", systemImage: "heart.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .liquidGlassCapsule(isActive: true, tint: .pink)
                            .help("Favorites are sorted by most recently favorited")
                    } else {
                        Label("Filtered Favorites", systemImage: "line.3.horizontal.decrease.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .liquidGlassCapsule(isActive: true, tint: .cyan)
                            .help("Showing filtered favorites — clear search and set Rating to All for Recently Favorited order")
                    }
                } else {
                    Picker("Sort", selection: $viewModel.sortOrder) {
                        ForEach(PostSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    .controlSize(.small)
                    .frame(width: 165)
                    .onChange(of: viewModel.sortOrder) { _, _ in
                        viewModel.performSearch()
                    }
                }

                Menu {
                    Button {
                        settings.blacklistEnabled.toggle()
                    } label: {
                        Label(
                            settings.blacklistEnabled ? "Disable Blacklist" : "Enable Blacklist",
                            systemImage: settings.blacklistEnabled ? "eye" : "eye.slash"
                        )
                    }

                    Button {
                        settings.selectedSettingsTab = 4
                        viewModel.showSettingsSheet = true
                    } label: {
                        Label("Manage Blacklist…", systemImage: "slider.horizontal.3")
                    }

                    if !settings.blacklistedTags.isEmpty {
                        Divider()
                        Menu("Quick Remove Tag") {
                            ForEach(settings.blacklistedTags.prefix(12), id: \.self) { rule in
                                Button(role: .destructive) {
                                    settings.removeBlacklistedTag(rule)
                                } label: {
                                    Label("Remove \"\(rule)\"", systemImage: "xmark.circle")
                                }
                            }
                        }
                    }
                } label: {
                    let isActive = settings.blacklistEnabled && viewModel.hiddenByBlacklistCount > 0
                    let tint: Color = !settings.blacklistEnabled
                        ? .secondary
                        : (viewModel.hiddenByBlacklistCount > 0 ? .orange : .cyan)
                    HStack(spacing: 4) {
                        Image(systemName: settings.blacklistEnabled ? "eye.slash.fill" : "eye")
                            .font(.caption2)
                        if !settings.blacklistEnabled {
                            Text("Blacklist Off")
                                .font(.caption.weight(.medium))
                        } else if viewModel.hiddenByBlacklistCount > 0 {
                            Text("\(viewModel.hiddenByBlacklistCount) Hidden")
                                .font(.caption.weight(.semibold).monospacedDigit())
                        } else {
                            Text(settings.blacklistedTags.isEmpty ? "Blacklist" : "Blacklist (\(settings.blacklistedTags.count))")
                                .font(.caption.weight(.medium).monospacedDigit())
                        }
                    }
                    .foregroundStyle(isActive ? .white : (settings.blacklistEnabled ? .primary : .secondary))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .liquidGlassCapsule(isActive: isActive, tint: tint)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Configure tag blacklist or temporarily toggle filtering")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .liquidGlassPanel(cornerRadius: 16, tint: .cyan, tintOpacity: 0.03)
    }

    private var autocompleteOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(viewModel.autocompleteSuggestions) { suggestion in
                Button {
                    viewModel.applyAutocompleteTag(suggestion)
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(suggestion.categoryColor)
                            .frame(width: 7, height: 7)
                        Text(suggestion.name)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.primary)
                        if let antecedent = suggestion.antecedentName {
                            Text("← \(antecedent)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(suggestion.postCount)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().opacity(0.3)
            }
        }
        .frame(width: 350)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .liquidGlassPanel(cornerRadius: 12, tint: .cyan, tintOpacity: 0.05, shadowRadius: 18)
    }

    private var mainGridArea: some View {
        Group {
            if viewModel.isLoading && viewModel.posts.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Loading posts from \(settings.host.rawValue)…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.errorMessage, viewModel.posts.isEmpty {
                ContentUnavailableView {
                    Label("Unable to Load Posts", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    HStack(spacing: 10) {
                        Button("Retry") {
                            Task { await viewModel.loadPosts(resetPage: false) }
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))

                        if !settings.hasCredentials {
                            Button("Open Settings (⌘,)") {
                                viewModel.showSettingsSheet = true
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                        }
                    }
                }
                .padding(24)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
            } else if viewModel.posts.isEmpty {
                if viewModel.hiddenByBlacklistCount > 0 {
                    ContentUnavailableView {
                        Label("All \(viewModel.hiddenByBlacklistCount) Posts Hidden by Blacklist", systemImage: "eye.slash.fill")
                    } description: {
                        Text("Every post on Page \(viewModel.currentPage) matched your Tag Blacklist.")
                    } actions: {
                        HStack(spacing: 10) {
                            Button("Disable Blacklist") {
                                settings.blacklistEnabled = false
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .orange))

                            Button("Manage Blacklist…") {
                                settings.selectedSettingsTab = 4
                                viewModel.showSettingsSheet = true
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))

                            Button("Next Page") {
                                viewModel.nextPage()
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                        }
                    }
                    .padding(24)
                    .liquidGlassPanel(cornerRadius: 20)
                    .padding(32)
                } else {
                    ContentUnavailableView(
                        "No Posts Found",
                        systemImage: "magnifyingglass",
                        description: Text("No uploads matched \"\(viewModel.effectiveQuery)\".")
                    )
                    .padding(24)
                    .liquidGlassPanel(cornerRadius: 20)
                    .padding(32)
                }
            } else if viewModel.layoutMode == .gallery {
                PostGalleryView(viewModel: viewModel, showInspector: $showInspector)
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        Color.clear
                            .frame(height: 0)
                            .id("postsGridTop")

                        if let error = viewModel.errorMessage {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                Text(error)
                                    .font(.caption)
                                Spacer()
                                Button("Dismiss") {
                                    viewModel.errorMessage = nil
                                }
                                .font(.caption)
                            }
                            .padding(10)
                            .liquidGlassPanel(cornerRadius: 10, tint: .orange, tintOpacity: 0.12)
                            .padding(.horizontal, 24)
                            .padding(.top, 10)
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: viewModel.thumbnailSize, maximum: viewModel.thumbnailSize + 50), spacing: 16)],
                            spacing: 16
                        ) {
                            ForEach(viewModel.posts) { post in
                                PostThumbnailCard(
                                    post: post,
                                    isSelected: viewModel.selectedPost?.id == post.id,
                                    isFavoriting: viewModel.favoritingPostIds.contains(post.id),
                                    onSelect: {
                                        viewModel.selectedPost = post
                                        if !showInspector {
                                            showInspector = true
                                        }
                                    },
                                    onToggleFavorite: {
                                        viewModel.toggleFavorite(for: post)
                                    },
                                    onQuickDownload: {
                                        viewModel.downloadPost(post, promptForLocation: false)
                                    },
                                    onSaveAs: {
                                        viewModel.downloadPost(post, promptForLocation: true)
                                    }
                                )
                            }
                        }
                        .padding(26)
                    }
                    .onChange(of: viewModel.currentPage) { _, _ in
                        scrollProxy.scrollTo("postsGridTop", anchor: .top)
                    }
                    .onChange(of: viewModel.posts.first?.id) { _, _ in
                        scrollProxy.scrollTo("postsGridTop", anchor: .top)
                    }
                }
            }
        }
    }

    private var paginationFooter: some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.cyan)
                Text("Query: \(viewModel.effectiveQuery.isEmpty ? "(latest uploads)" : viewModel.effectiveQuery)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if viewModel.hiddenByBlacklistCount > 0 {
                    Text("• \(viewModel.hiddenByBlacklistCount) hidden")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }

            Spacer()

            if viewModel.isLoading {
                ProgressView()
                    .controlSize(.small)
                    .padding(.trailing, 6)
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.previousPage()
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
                .disabled(viewModel.currentPage <= 1 || viewModel.isLoading)
                .keyboardShortcut("[", modifiers: [.command])

                Text("Page \(viewModel.currentPage)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)

                Button {
                    viewModel.nextPage()
                } label: {
                    Label("Next", systemImage: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
                .disabled(viewModel.rawPosts.isEmpty || viewModel.isLoading)
                .keyboardShortcut("]", modifiers: [.command])
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .liquidGlassCapsule(isActive: false)
    }
}
