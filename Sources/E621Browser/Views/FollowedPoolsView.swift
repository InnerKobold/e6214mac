import SwiftUI
import AppKit

struct FollowedPoolsView: View {
    @ObservedObject var followedPoolsVM: FollowedPoolsViewModel
    @ObservedObject var poolBrowserVM: PoolBrowserViewModel
    @ObservedObject var browserVM: BrowserViewModel
    @ObservedObject var massDownloaderVM: MassDownloaderViewModel
    @ObservedObject var settings = AppSettings.shared
    @Binding var showInspector: Bool
    @FocusState private var isPoolSearchFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LiquidGlassCanvasBackground()

            mainPoolUpdatesFeed
                .safeAreaInset(edge: .top, spacing: 0) {
                    followedPoolsHeader
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                }

            if !followedPoolsVM.poolSearchResults.isEmpty && (isPoolSearchFocused || !followedPoolsVM.poolSearchText.isEmpty) {
                poolSearchDropdownOverlay
                    .padding(.leading, 26)
                    .padding(.top, 56)
            }
        }
    }

    // MARK: - Top Header & Pool Subscription Strip

    private var followedPoolsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Row 1: Search Pool by Name + Refresh / Mark Seen Actions (responsive 1-row / 2-row)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    poolFollowInputGroup
                        .frame(minWidth: 220)
                    poolHeaderActionButtons
                }

                VStack(alignment: .leading, spacing: 8) {
                    poolFollowInputGroup
                    HStack(spacing: 8) {
                        poolHeaderActionButtons
                        Spacer(minLength: 0)
                    }
                }
            }

            // Row 2: Followed Pool Pills Strip
            if !settings.followedPools.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        let isAllSelected = (followedPoolsVM.selectedPoolId == nil)
                        Button {
                            followedPoolsVM.selectedPoolId = nil
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "books.vertical.fill")
                                    .font(.caption2)
                                Text("All Followed (\(settings.followedPools.count))")
                                    .font(.caption.weight(isAllSelected ? .bold : .medium))
                                if followedPoolsVM.totalNewPagesCount > 0 {
                                    Text("+\(followedPoolsVM.totalNewPagesCount) NEW")
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.purple, in: Capsule())
                                }
                            }
                            .foregroundStyle(isAllSelected ? .white : .primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .liquidGlassCapsule(isActive: isAllSelected, tint: .purple)
                        }
                        .buttonStyle(.plain)

                        ForEach(settings.followedPools) { sub in
                            let isSelected = (followedPoolsVM.selectedPoolId == sub.poolId)
                            let newCount = followedPoolsVM.newCount(for: sub.poolId)
                            Button {
                                followedPoolsVM.selectedPoolId = sub.poolId
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: newCount > 0 ? "bell.badge.fill" : "book.pages.fill")
                                        .font(.caption2)
                                        .foregroundStyle(newCount > 0 ? .pink : (isSelected ? .white : .purple))

                                    Text(sub.formattedName)
                                        .font(.caption.weight(isSelected ? .bold : .medium))
                                        .lineLimit(1)

                                    if newCount > 0 {
                                        Text("+\(newCount)")
                                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(Color.pink, in: Capsule())
                                    } else {
                                        Image(systemName: "checkmark.circle")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .liquidGlassCapsule(isActive: isSelected, tint: newCount > 0 ? .pink : .purple)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    Task { await followedPoolsVM.checkSinglePool(poolId: sub.poolId) }
                                } label: {
                                    Label("Check \"\(sub.formattedName)\" for New Pages", systemImage: "arrow.clockwise")
                                }

                                if newCount > 0 {
                                    Button {
                                        followedPoolsVM.markPoolAsSeen(poolId: sub.poolId)
                                    } label: {
                                        Label("Clear New Posts for \"\(sub.formattedName)\"", systemImage: "checkmark.circle")
                                    }
                                }

                                Button {
                                    followedPoolsVM.rewindPoolBaselineToShowLastPagesAsNew(for: sub.poolId, count: 4)
                                } label: {
                                    Label("Show Last 4 Pages as New", systemImage: "clock.arrow.circlepath")
                                }

                                Divider()

                                Button {
                                    if let chosen = settings.promptAndAssignFolder(forPoolId: sub.poolId) {
                                        browserVM.showToast("Assigned \"\(sub.formattedName)\" to \(chosen.lastPathComponent)")
                                    }
                                } label: {
                                    Label(
                                        sub.hasAssignedFolder ? "Reselect Designated Folder…" : "Assign Designated Folder…",
                                        systemImage: "folder.badge.gearshape"
                                    )
                                }

                                let poolPosts = (followedPoolsVM.feedFilter == .newOnly)
                                    ? (followedPoolsVM.newPostsByPoolId[sub.poolId] ?? [])
                                    : (followedPoolsVM.recentPostsByPoolId[sub.poolId] ?? [])
                                if !poolPosts.isEmpty {
                                    Button {
                                        followedPoolsVM.quickSavePoolSection(
                                            subscription: sub,
                                            posts: poolPosts,
                                            browserVM: browserVM
                                        )
                                    } label: {
                                        Label("Quick Save \(poolPosts.count) Page\(poolPosts.count == 1 ? "" : "s") (000 Format)", systemImage: "arrow.down.doc.fill")
                                    }
                                }

                                Divider()

                                Button {
                                    browserVM.openPoolInBrowser(sub.poolId)
                                } label: {
                                    Label("Open Full Pool Reader", systemImage: "book.pages")
                                }

                                Button {
                                    if let loaded = followedPoolsVM.latestPoolsById[sub.poolId] {
                                        browserVM.openPoolInDownloader(loaded)
                                    } else {
                                        browserVM.openPoolIdInDownloader(sub.poolId)
                                    }
                                } label: {
                                    Label("Download Pool in Sequential Order…", systemImage: "list.number")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    followedPoolsVM.unfollowPool(poolId: sub.poolId)
                                } label: {
                                    Label("Unfollow Pool", systemImage: "bell.slash")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            // Row 3: Feed Filter (New Since Last Open vs Recent Upload History)
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    ForEach(FollowedFeedFilter.allCases) { mode in
                        let isSelected = (followedPoolsVM.feedFilter == mode)
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                followedPoolsVM.feedFilter = mode
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode == .newOnly ? "sparkles" : "clock.arrow.circlepath")
                                    .font(.caption2)
                                Text(mode == .newOnly ? "New Posts" : "Recent Pool Pages")
                                    .font(.caption.weight(isSelected ? .semibold : .regular))
                                if mode == .newOnly {
                                    let count = followedPoolsVM.selectedPoolId.map { followedPoolsVM.newCount(for: $0) } ?? followedPoolsVM.totalNewPagesCount
                                    Text("(\(count))")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                }
                            }
                            .foregroundStyle(isSelected ? .white : .primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .liquidGlassCapsule(isActive: isSelected, tint: mode == .newOnly ? .pink : .purple)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                if let status = followedPoolsVM.checkingStatusText {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if let selectedId = followedPoolsVM.selectedPoolId,
                          let sub = settings.followedPools.first(where: { $0.poolId == selectedId }) {
                    HStack(spacing: 8) {
                        Button {
                            browserVM.openPoolInBrowser(sub.poolId)
                        } label: {
                            Label("Open Full Pool", systemImage: "book.pages")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tint: .purple))

                        Button(role: .destructive) {
                            followedPoolsVM.unfollowPool(poolId: sub.poolId)
                        } label: {
                            Label("Unfollow", systemImage: "bell.slash")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tint: .red))
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .liquidGlassPanel(cornerRadius: 16, tint: .purple, tintOpacity: 0.04)
    }

    private var poolFollowInputGroup: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "book.pages.fill")
                    .foregroundStyle(.purple)

                TextField(
                    "Search pool name to follow (e.g., comic, adventure, chapter)…",
                    text: $followedPoolsVM.poolSearchText
                )
                .textFieldStyle(.plain)
                .focused($isPoolSearchFocused)
                .onSubmit {
                    Task { await followedPoolsVM.performPoolNameSearch() }
                }
                .onChange(of: followedPoolsVM.poolSearchText) { _, newValue in
                    followedPoolsVM.updateLivePoolSearch(for: newValue)
                }

                if followedPoolsVM.isSearchingPools {
                    ProgressView()
                        .controlSize(.mini)
                } else if !followedPoolsVM.poolSearchText.isEmpty {
                    Button {
                        followedPoolsVM.poolSearchText = ""
                        followedPoolsVM.poolSearchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .liquidGlassCapsule(isActive: isPoolSearchFocused, tint: .purple)

            Button {
                Task { await followedPoolsVM.performPoolNameSearch() }
            } label: {
                Label("Find Pools", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))
            .fixedSize(horizontal: true, vertical: false)
            .disabled(followedPoolsVM.poolSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var poolHeaderActionButtons: some View {
        HStack(spacing: 8) {
            Button {
                Task { await followedPoolsVM.checkAllFollowedPools() }
            } label: {
                if followedPoolsVM.isChecking {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Label("Check Now", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
            .fixedSize(horizontal: true, vertical: false)
            .disabled(followedPoolsVM.isChecking || settings.followedPools.isEmpty)
            .help("Check all followed pools for newly added pages")

            if followedPoolsVM.totalNewPagesCount > 0 {
                Button {
                    followedPoolsVM.markPoolAsSeen(poolId: followedPoolsVM.selectedPoolId)
                } label: {
                    Label(
                        followedPoolsVM.selectedPoolId == nil ? "Clear All New" : "Clear New Posts",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .green))
                .fixedSize(horizontal: true, vertical: false)
                .help("Clear new pool pages from the New Posts page")
            }

            Button {
                settings.selectedSettingsTab = 2
                browserVM.showSettingsSheet = true
            } label: {
                Label("Pool Folders…", systemImage: "folder.fill.badge.gearshape")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .purple))
            .fixedSize(horizontal: true, vertical: false)
            .help("Configure designated folders and 000 filename options for followed pools")

            Menu {
                Button {
                    if case .success(let url) = settings.exportTagsAndPoolsInteractive() {
                        browserVM.showToast("Exported tags & pools to \(url.lastPathComponent)")
                    }
                } label: {
                    Label("Export Saved Tags & Pools (.json)…", systemImage: "square.and.arrow.up")
                }

                Divider()

                Button {
                    if case .success(let summary) = settings.importTagsAndPoolsInteractive(mode: .merge) {
                        browserVM.showToast(summary.statusDescription)
                    }
                } label: {
                    Label("Import & Merge from File (.json)…", systemImage: "square.and.arrow.down")
                }

                Button {
                    if case .success(let summary) = settings.importTagsAndPoolsInteractive(mode: .replace) {
                        browserVM.showToast(summary.statusDescription)
                    }
                } label: {
                    Label("Import & Replace from File (.json)…", systemImage: "arrow.triangle.2.circlepath")
                }
            } label: {
                Label("Export / Import", systemImage: "externaldrive.badge.checkmark")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .liquidGlassCapsule(isActive: false, tint: .purple)
            .help("Export or import saved tags and pools (.json)")
        }
    }

    // MARK: - Main Pool Updates Feed

    private var mainPoolUpdatesFeed: some View {
        Group {
            if settings.followedPools.isEmpty {
                ContentUnavailableView {
                    Label("No Followed Pools Yet", systemImage: "books.vertical")
                } description: {
                    Text("Search for a pool name above (or click \"Follow Pool\" on any pool in the Pool Browser). Newly added pages will stay here in the New Posts page across app launches until you clear them.")
                } actions: {
                    Button {
                        browserVM.sidebarSelection = .pools
                    } label: {
                        Label("Browse Pools Directory", systemImage: "books.vertical.fill")
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if followedPoolsVM.isChecking && followedPoolsVM.activePoolSections.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(followedPoolsVM.checkingStatusText ?? "Checking followed pools for newly added pages…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if followedPoolsVM.activePoolSections.isEmpty {
                if followedPoolsVM.feedFilter == .newOnly {
                    ContentUnavailableView {
                        Label("No Unread Pool Pages", systemImage: "checkmark.seal.fill")
                    } description: {
                        if let selectedId = followedPoolsVM.selectedPoolId,
                           let sub = settings.followedPools.first(where: { $0.poolId == selectedId }) {
                            Text("All new pages for \"\(sub.formattedName)\" have been cleared. Any newly added pages will stay here until you clear them.")
                        } else {
                            Text("All new pages across your \(settings.followedPools.count) followed pool\(settings.followedPools.count == 1 ? "" : "s") have been cleared. Any newly added pages will stay here until you clear them.")
                        }
                    } actions: {
                        HStack(spacing: 10) {
                            Button {
                                withAnimation(.snappy) {
                                    followedPoolsVM.feedFilter = .allRecent
                                }
                            } label: {
                                Label("View Recent Pool Pages", systemImage: "clock.arrow.circlepath")
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))

                            if let selectedId = followedPoolsVM.selectedPoolId {
                                Button {
                                    followedPoolsVM.rewindPoolBaselineToShowLastPagesAsNew(for: selectedId, count: 4)
                                } label: {
                                    Label("Show Last 4 Pages as New", systemImage: "sparkles")
                                }
                                .buttonStyle(LiquidGlassButtonStyle(tint: .pink))
                            }
                        }
                    }
                    .padding(28)
                    .liquidGlassPanel(cornerRadius: 20)
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView(
                        "No Pool Pages Found",
                        systemImage: "book.closed",
                        description: Text("No visible pages were found in the selected pool.")
                    )
                    .padding(28)
                    .liquidGlassPanel(cornerRadius: 20)
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(followedPoolsVM.activePoolSections, id: \.subscription.poolId) { section in
                            poolUpdateSectionCard(subscription: section.subscription, posts: section.posts)
                        }
                    }
                    .padding(22)
                }
            }
        }
    }

    private func poolUpdateSectionCard(subscription: FollowedPoolSubscription, posts: [E621Post]) -> some View {
        let newCount = followedPoolsVM.newCount(for: subscription.poolId)
        let totalPages = followedPoolsVM.latestPoolsById[subscription.poolId]?.postIds.count ?? subscription.latestObservedPostIds.count

        return VStack(alignment: .leading, spacing: 12) {
            // Responsive Section Header: single row when wide, clean 2-row bar when narrower
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    poolSectionTitleBlock(subscription: subscription, newCount: newCount, totalPages: totalPages)
                        .frame(minWidth: 220, alignment: .leading)
                    Spacer(minLength: 8)
                    poolSectionActionButtons(subscription: subscription, posts: posts, newCount: newCount)
                }

                VStack(alignment: .leading, spacing: 8) {
                    poolSectionTitleBlock(subscription: subscription, newCount: newCount, totalPages: totalPages)
                    HStack(spacing: 8) {
                        poolSectionActionButtons(subscription: subscription, posts: posts, newCount: newCount)
                        Spacer(minLength: 0)
                    }
                }
            }

            Divider().opacity(0.35)

            // Updated Posts Grid for this Pool
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: browserVM.thumbnailSize, maximum: browserVM.thumbnailSize + 50), spacing: 16)],
                spacing: 16
            ) {
                ForEach(posts) { post in
                    let isNewPage = followedPoolsVM.isPostNew(post.id, in: subscription.poolId)
                    let pageInfo = followedPoolsVM.pagePosition(for: post.id, in: subscription.poolId)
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
                                followedPoolsVM.quickSaveSinglePoolPage(
                                    post,
                                    in: subscription,
                                    browserVM: browserVM
                                )
                            },
                            onSaveAs: {
                                browserVM.downloadPost(post, promptForLocation: true)
                            }
                        )
                        .overlay(alignment: .topLeading) {
                            if isNewPage {
                                Button {
                                    withAnimation(.snappy(duration: 0.18)) {
                                        followedPoolsVM.clearSinglePoolPost(post.id, in: subscription.poolId)
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Text("NEW PAGE")
                                        Image(systemName: "xmark")
                                            .font(.system(size: 7.5, weight: .black))
                                    }
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.pink, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .padding(6)
                                .help("Clear this page from New Posts")
                            }
                        }

                        if let pageInfo {
                            let formattedName = followedPoolsVM.resolvedPageFilename(for: post, in: subscription.poolId, fallbackIndex: pageInfo.page)
                            Text("Page \(pageInfo.page) of \(pageInfo.total) (\(formattedName))")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(isNewPage ? .pink : .secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .padding(16)
        .liquidGlassPanel(cornerRadius: 18, tint: .purple, tintOpacity: 0.05)
    }

    private func poolSectionTitleBlock(subscription: FollowedPoolSubscription, newCount: Int, totalPages: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "books.vertical.fill")
                .font(.title3)
                .foregroundStyle(.purple)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(subscription.formattedName)
                        .font(.headline.bold())
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if newCount > 0 {
                        Text("+\(newCount) NEW PAGE\(newCount == 1 ? "" : "S")")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Color.pink, in: Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                HStack(spacing: 8) {
                    Text("Pool #\(subscription.poolId) • \(totalPages) total pages")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Menu {
                        if let folderURL = subscription.assignedFolderURL {
                            Button {
                                NSWorkspace.shared.open(folderURL)
                            } label: {
                                Label("Open \"\(folderURL.lastPathComponent)\" in Finder", systemImage: "folder")
                            }
                        }

                        Button {
                            if let chosen = settings.promptAndAssignFolder(forPoolId: subscription.poolId) {
                                browserVM.showToast("Assigned \"\(subscription.formattedName)\" to \(chosen.lastPathComponent)")
                            }
                        } label: {
                            Label(
                                subscription.hasAssignedFolder ? "Reselect Folder for This Pool…" : "Select Folder for This Pool…",
                                systemImage: "folder.badge.plus"
                            )
                        }

                        Button {
                            settings.selectedSettingsTab = 2
                            browserVM.showSettingsSheet = true
                        } label: {
                            Label("Manage All Pool Folders & Filename Options…", systemImage: "gearshape")
                        }

                        if subscription.hasAssignedFolder {
                            Divider()
                            Button(role: .destructive) {
                                settings.setAssignedFolder(path: nil, forPoolId: subscription.poolId)
                            } label: {
                                Label("Unassign Folder", systemImage: "trash")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: subscription.hasAssignedFolder ? "folder.fill" : "folder.badge.plus")
                                .font(.system(size: 10))
                                .foregroundStyle(subscription.hasAssignedFolder ? .cyan : .orange)
                            Text(
                                subscription.assignedFolderURL?.lastPathComponent ?? "Assign Folder…"
                            )
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(subscription.hasAssignedFolder ? .cyan : .orange)
                            .lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .liquidGlassCapsule(isActive: false, tint: subscription.hasAssignedFolder ? .cyan : .orange)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize(horizontal: true, vertical: false)
                    .help(subscription.assignedFolderPath ?? "Click to assign a designated folder on your Mac for this pool")
                }
            }
        }
    }

    @ViewBuilder
    private func poolSectionActionButtons(subscription: FollowedPoolSubscription, posts: [E621Post], newCount: Int) -> some View {
        let isSavingPool = followedPoolsVM.savingPoolIds.contains(subscription.poolId)
        let savingProgress = followedPoolsVM.savingProgressByPoolId[subscription.poolId]

        HStack(spacing: 8) {
            Button {
                followedPoolsVM.quickSavePoolSection(
                    subscription: subscription,
                    posts: posts,
                    browserVM: browserVM
                )
            } label: {
                if isSavingPool {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Saving \(savingProgress ?? "")")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .lineLimit(1)
                    }
                } else {
                    Label(
                        followedPoolsVM.feedFilter == .newOnly
                            ? "Quick Save New (\(posts.count))"
                            : "Quick Save (\(posts.count))",
                        systemImage: subscription.hasAssignedFolder ? "arrow.down.doc.fill" : "folder.badge.plus"
                    )
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                }
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .blue, isProminent: subscription.hasAssignedFolder))
            .fixedSize(horizontal: true, vertical: false)
            .disabled(isSavingPool)
            .help(
                subscription.hasAssignedFolder
                    ? "Quick save \(posts.count) page\(posts.count == 1 ? "" : "s") in 000 format to \(subscription.assignedFolderPath ?? "")"
                    : "Select a designated folder for this pool and quick save \(posts.count) page\(posts.count == 1 ? "" : "s") in 000 format"
            )

            if newCount > 0 {
                Button {
                    followedPoolsVM.markPoolAsSeen(poolId: subscription.poolId)
                } label: {
                    Label("Clear New Posts", systemImage: "checkmark.circle")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .green))
                .fixedSize(horizontal: true, vertical: false)
            } else {
                Button {
                    followedPoolsVM.rewindPoolBaselineToShowLastPagesAsNew(for: subscription.poolId, count: 4)
                } label: {
                    Label("Show Last 4 as New", systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .pink))
                .fixedSize(horizontal: true, vertical: false)
            }

            Button {
                if let loaded = followedPoolsVM.latestPoolsById[subscription.poolId] {
                    browserVM.openPoolInDownloader(loaded)
                } else {
                    browserVM.openPoolIdInDownloader(subscription.poolId)
                }
            } label: {
                Label("Download Pool", systemImage: "list.number")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
            .fixedSize(horizontal: true, vertical: false)
            .help("Download all pages in sequential numerical order into a folder named after this pool")

            Button {
                browserVM.openPoolInBrowser(subscription.poolId)
            } label: {
                Label("Open Pool Reader", systemImage: "book.pages")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: true))
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Pool Search Results Dropdown

    private var poolSearchDropdownOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Matching Pools on \(settings.host.rawValue)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    followedPoolsVM.poolSearchResults = []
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
                    ForEach(followedPoolsVM.poolSearchResults) { pool in
                        let isAlreadyFollowing = settings.isFollowingPool(pool.id)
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
                                if isAlreadyFollowing {
                                    followedPoolsVM.unfollowPool(poolId: pool.id)
                                } else {
                                    followedPoolsVM.followPool(pool)
                                }
                            } label: {
                                Label(
                                    isAlreadyFollowing ? "Following" : "Follow Pool",
                                    systemImage: isAlreadyFollowing ? "bell.badge.fill" : "plus.circle.fill"
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                            }
                            .buttonStyle(
                                LiquidGlassButtonStyle(
                                    tint: isAlreadyFollowing ? .pink : .purple,
                                    isProminent: true
                                )
                            )
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)

                        Divider().opacity(0.25)
                    }
                }
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 480)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .liquidGlassPanel(cornerRadius: 14, tint: .purple, tintOpacity: 0.06, shadowRadius: 20)
    }
}
