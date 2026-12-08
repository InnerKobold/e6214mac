import SwiftUI
import AppKit

private final class HorizontalResizeCursorNSView: NSView {
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }
}

private struct HorizontalResizeCursorView: NSViewRepresentable {
    func makeNSView(context: Context) -> HorizontalResizeCursorNSView {
        HorizontalResizeCursorNSView()
    }

    func updateNSView(_ nsView: HorizontalResizeCursorNSView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}

struct MainBrowserView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var settings = AppSettings.shared
    @StateObject private var massDownloaderVM = MassDownloaderViewModel()
    @StateObject private var poolDownloaderVM = PoolDownloaderViewModel()
    @StateObject private var poolBrowserVM = PoolBrowserViewModel()
    @ObservedObject private var followedTagsVM = FollowedTagsViewModel.shared
    @ObservedObject private var followedPoolsVM = FollowedPoolsViewModel.shared
    @ObservedObject private var monitor = BackgroundMonitorManager.shared
    @ViewState private var columnVisibility: NavigationSplitViewVisibility = AppSettings.shared.isSidebarVisible ? .all : .detailOnly
    @ViewState private var inspectorWidth: Double = AppSettings.shared.savedInspectorWidth
    @ViewState private var dragStartInspectorWidth: Double? = nil
    @ViewState private var isHoveringInspectorDivider: Bool = false
    @FocusState private var isSearchFieldFocused: Bool

    private let initialSidebarWidth: Double = AppSettings.shared.savedSidebarWidth

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 180, ideal: initialSidebarWidth, max: 340)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onChange(of: geo.size.width) { _, newWidth in
                                if newWidth >= 180 && newWidth <= 340 {
                                    AppSettings.shared.savedSidebarWidth = newWidth
                                }
                            }
                    }
                )
        } detail: {
            GeometryReader { detailGeo in
                let dividerWidth: CGFloat = 7
                let maxAllowed = max(320.0, min(760.0, Double(detailGeo.size.width) - 380.0 - Double(dividerWidth)))
                let clampedWidth = min(max(inspectorWidth, 320.0), maxAllowed)

                HStack(spacing: 0) {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay {
                            activeTabContent
                        }
                        .clipped()

                    if settings.showInspector {
                        ZStack {
                            Color.clear
                            Rectangle()
                                .fill(
                                    (isHoveringInspectorDivider || dragStartInspectorWidth != nil)
                                        ? Color.cyan.opacity(0.75)
                                        : Color.white.opacity(0.16)
                                )
                                .frame(width: 1)
                            HorizontalResizeCursorView()
                        }
                        .frame(width: dividerWidth)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            isHoveringInspectorDivider = hovering
                        }
                        .onTapGesture(count: 2) {
                            withAnimation(.snappy(duration: 0.18)) {
                                inspectorWidth = 430.0
                            }
                            AppSettings.shared.savedInspectorWidth = 430.0
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                .onChanged { value in
                                    let start = dragStartInspectorWidth ?? clampedWidth
                                    if dragStartInspectorWidth == nil {
                                        dragStartInspectorWidth = start
                                    }
                                    let proposed = start - value.translation.width
                                    inspectorWidth = min(max(proposed, 320.0), maxAllowed)
                                }
                                .onEnded { _ in
                                    dragStartInspectorWidth = nil
                                    AppSettings.shared.savedInspectorWidth = inspectorWidth
                                }
                        )
                        .help("Drag to resize Inspector (double-click to reset)")

                        Color.clear
                            .frame(width: clampedWidth)
                            .frame(maxHeight: .infinity)
                            .overlay {
                                inspectorPaneContent
                            }
                            .clipped()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: columnVisibility) { _, newVisibility in
            AppSettings.shared.isSidebarVisible = (newVisibility != .detailOnly)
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
                        settings.showInspector.toggle()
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

    @ViewBuilder
    private var activeTabContent: some View {
        switch viewModel.sidebarSelection {
        case .followedTags:
            FollowedTagsView(
                followedVM: followedTagsVM,
                browserVM: viewModel,
                massDownloaderVM: massDownloaderVM,
                showInspector: $settings.showInspector
            )
        case .massDownloader:
            MassDownloaderView(downloaderVM: massDownloaderVM, browserVM: viewModel)
        case .pools:
            PoolBrowserView(
                poolVM: poolBrowserVM,
                browserVM: viewModel,
                massDownloaderVM: massDownloaderVM,
                showInspector: $settings.showInspector
            )
        case .followedPools:
            FollowedPoolsView(
                followedPoolsVM: followedPoolsVM,
                poolBrowserVM: poolBrowserVM,
                browserVM: viewModel,
                massDownloaderVM: massDownloaderVM,
                showInspector: $settings.showInspector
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

    @ViewBuilder
    private var inspectorPaneContent: some View {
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

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    ratingFilterBar
                    Spacer(minLength: 8)
                    rightFilterControls
                }

                VStack(alignment: .leading, spacing: 8) {
                    ratingFilterBar
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        rightFilterControls
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .liquidGlassPanel(cornerRadius: 16, tint: .cyan, tintOpacity: 0.03)
    }

    @ViewBuilder
    private var ratingFilterBar: some View {
        if settings.host == .e621 {
            HStack(spacing: 5) {
                Text("Rating:")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                ForEach(PostRatingFilter.allCases) { filter in
                    ratingFilterButton(for: filter)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        } else {
            Label("e926 Safe Mode Active", systemImage: "checkmark.shield.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .liquidGlassCapsule(isActive: true, tint: .green)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var rightFilterControls: some View {
        HStack(spacing: 8) {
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
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .liquidGlassCapsule(isActive: isSelected, tint: .cyan)
                    }
                    .buttonStyle(.plain)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            if viewModel.sidebarSelection == .favorites {
                if viewModel.isUsingRecentlyFavoritedOrder {
                    Label("Recently Favorited", systemImage: "heart.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .liquidGlassCapsule(isActive: true, tint: .pink)
                        .fixedSize(horizontal: true, vertical: false)
                        .help("Favorites are sorted by most recently favorited")
                } else {
                    Label("Filtered Favorites", systemImage: "line.3.horizontal.decrease.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .liquidGlassCapsule(isActive: true, tint: .cyan)
                        .fixedSize(horizontal: true, vertical: false)
                        .help("Showing filtered favorites — clear search and set Rating to All for Recently Favorited order")
                }
            } else {
                Picker("Sort", selection: $viewModel.sortOrder) {
                    ForEach(PostSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .controlSize(.small)
                .frame(width: 145)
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
                .lineLimit(1)
                .foregroundStyle(isActive ? .white : (settings.blacklistEnabled ? .primary : .secondary))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .liquidGlassCapsule(isActive: isActive, tint: tint)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)
            .help("Configure tag blacklist or temporarily toggle filtering")
        }
    }

    @ViewBuilder
    private func ratingFilterButton(for filter: PostRatingFilter) -> some View {
        let isSelected = (viewModel.ratingFilter == filter)
        let safeGreen = Color(red: 0.16, green: 0.76, blue: 0.36)
        let questionableYellow = Color(red: 0.96, green: 0.78, blue: 0.14)
        let explicitRed = Color(red: 0.90, green: 0.24, blue: 0.24)

        Button {
            viewModel.ratingFilter = filter
            viewModel.performSearch()
        } label: {
            Group {
                switch filter {
                case .all:
                    Text("All")
                        .font(.caption.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .liquidGlassCapsule(isActive: isSelected, tint: .cyan)

                case .safe:
                    singleColorRatingBadge(
                        letter: "S",
                        color: safeGreen,
                        textColorWhenSelected: .white,
                        textColorWhenUnselected: Color(red: 0.45, green: 0.94, blue: 0.58),
                        isSelected: isSelected
                    )

                case .questionable:
                    singleColorRatingBadge(
                        letter: "Q",
                        color: questionableYellow,
                        textColorWhenSelected: .black.opacity(0.88),
                        textColorWhenUnselected: Color(red: 1.0, green: 0.88, blue: 0.38),
                        isSelected: isSelected
                    )

                case .explicit:
                    singleColorRatingBadge(
                        letter: "E",
                        color: explicitRed,
                        textColorWhenSelected: .white,
                        textColorWhenUnselected: Color(red: 1.0, green: 0.50, blue: 0.48),
                        isSelected: isSelected
                    )

                case .safeQuestionable:
                    HStack(spacing: 0) {
                        Text("S")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(isSelected ? Color.white : Color(red: 0.45, green: 0.94, blue: 0.58))
                            .frame(width: 22, height: 22)
                            .background(safeGreen.opacity(isSelected ? 0.92 : 0.30))

                        Rectangle()
                            .fill(Color.white.opacity(isSelected ? 0.45 : 0.25))
                            .frame(width: 0.8, height: 22)

                        Text("Q")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(isSelected ? Color.black.opacity(0.88) : Color(red: 1.0, green: 0.88, blue: 0.38))
                            .frame(width: 22, height: 22)
                            .background(questionableYellow.opacity(isSelected ? 0.94 : 0.30))
                    }
                    .clipShape(Capsule())
                    .overlay {
                        Capsule()
                            .stroke(
                                LinearGradient(
                                    colors: isSelected
                                        ? [Color.white.opacity(0.95), Color.white.opacity(0.70)]
                                        : [safeGreen.opacity(0.75), questionableYellow.opacity(0.75)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                lineWidth: isSelected ? 1.5 : 1.0
                            )
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .help(ratingFilterTooltip(for: filter))
    }

    private func singleColorRatingBadge(
        letter: String,
        color: Color,
        textColorWhenSelected: Color,
        textColorWhenUnselected: Color,
        isSelected: Bool
    ) -> some View {
        Text(letter)
            .font(.caption.weight(.heavy))
            .foregroundStyle(isSelected ? textColorWhenSelected : textColorWhenUnselected)
            .frame(width: 28, height: 22)
            .background(
                Capsule()
                    .fill(color.opacity(isSelected ? 0.92 : 0.28))
            )
            .overlay {
                Capsule()
                    .stroke(
                        isSelected ? Color.white.opacity(0.92) : color.opacity(0.70),
                        lineWidth: isSelected ? 1.5 : 1.0
                    )
            }
    }

    private func ratingFilterTooltip(for filter: PostRatingFilter) -> String {
        switch filter {
        case .all: return "All Ratings (Safe, Questionable, Explicit)"
        case .safe: return "Safe Only (rating:s)"
        case .questionable: return "Questionable Only (rating:q)"
        case .explicit: return "Explicit Only (rating:e)"
        case .safeQuestionable: return "Safe + Questionable (-rating:e)"
        }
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
                PostGalleryView(viewModel: viewModel, showInspector: $settings.showInspector)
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
                                        if !settings.showInspector {
                                            settings.showInspector = true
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
