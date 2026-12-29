import SwiftUI
import AppKit

struct FollowedTagsView: View {
    @ObservedObject var followedVM: FollowedTagsViewModel
    @ObservedObject var browserVM: BrowserViewModel
    @ObservedObject var massDownloaderVM: MassDownloaderViewModel
    @ObservedObject var settings = AppSettings.shared
    @Binding var showInspector: Bool
    @FocusState private var isFollowInputFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LiquidGlassCanvasBackground()

            mainFeedContent
                .safeAreaInset(edge: .top, spacing: 0) {
                    followedHeaderPanel
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                }

            if !followedVM.autocompleteSuggestions.isEmpty && isFollowInputFocused {
                autocompleteOverlay
                    .padding(.leading, 26)
                    .padding(.top, 56)
            }
        }
    }

    // MARK: - Top Header & Subscription Selector

    private var followedHeaderPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Row 1: Follow Input + Refresh / Mark Seen Actions (responsive 1-row / 2-row)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    tagFollowInputGroup
                        .frame(minWidth: 220)
                    tagHeaderActionButtons
                }

                VStack(alignment: .leading, spacing: 8) {
                    tagFollowInputGroup
                    HStack(spacing: 8) {
                        tagHeaderActionButtons
                        Spacer(minLength: 0)
                    }
                }
            }

            // Row 2: Followed Tag Pills Strip
            if !settings.followedTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        // "All Followed" Pill
                        let isAllSelected = (followedVM.selectedSubscriptionId == nil)
                        Button {
                            followedVM.selectedSubscriptionId = nil
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.caption2)
                                Text("All Followed (\(settings.followedTags.count))")
                                    .font(.caption.weight(isAllSelected ? .bold : .medium))
                                if followedVM.totalNewPostsCount > 0 {
                                    Text("+\(followedVM.totalNewPostsCount) NEW")
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.pink, in: Capsule())
                                }
                            }
                            .foregroundStyle(isAllSelected ? .white : .primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .liquidGlassCapsule(isActive: isAllSelected, tint: .pink)
                        }
                        .buttonStyle(.plain)

                        ForEach(settings.followedTags) { sub in
                            let isSelected = (followedVM.selectedSubscriptionId == sub.id)
                            let newCount = followedVM.newCount(for: sub.id)
                            Button {
                                followedVM.selectedSubscriptionId = sub.id
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: newCount > 0 ? "bell.badge.fill" : "tag.fill")
                                        .font(.caption2)
                                        .foregroundStyle(newCount > 0 ? .pink : (isSelected ? .white : .cyan))

                                    Text(sub.query)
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
                                .liquidGlassCapsule(isActive: isSelected, tint: newCount > 0 ? .pink : .cyan)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    Task { await followedVM.checkSingleSubscription(sub) }
                                } label: {
                                    Label("Check \"\(sub.query)\" for New Uploads", systemImage: "arrow.clockwise")
                                }

                                if newCount > 0 {
                                    Button {
                                        followedVM.markAsSeen(subscriptionId: sub.id)
                                    } label: {
                                        Label("Clear New Posts for \"\(sub.query)\"", systemImage: "checkmark.circle")
                                    }
                                }

                                Button {
                                    followedVM.rewindBaselineToShowRecentAsNew(for: sub.id, count: 5)
                                } label: {
                                    Label("Show Last 5 Uploads as New", systemImage: "clock.arrow.circlepath")
                                }

                                Divider()

                                Button {
                                    if let chosen = settings.promptAndAssignFolder(forTagSubscriptionId: sub.id) {
                                        browserVM.showToast("Assigned \"\(sub.query)\" to \(chosen.lastPathComponent)")
                                    }
                                } label: {
                                    Label(
                                        sub.hasAssignedFolder ? "Reselect Designated Folder…" : "Assign Designated Folder…",
                                        systemImage: "folder.badge.gearshape"
                                    )
                                }

                                Button {
                                    browserVM.searchForTag(sub.query)
                                } label: {
                                    Label("Open \"\(sub.query)\" in Browse Uploads", systemImage: "magnifyingglass")
                                }

                                let sectionPosts = (followedVM.feedFilter == .newOnly)
                                    ? (followedVM.newPostsBySubscriptionId[sub.id] ?? [])
                                    : (followedVM.recentPostsBySubscriptionId[sub.id] ?? [])
                                if !sectionPosts.isEmpty {
                                    Button {
                                        followedVM.quickSaveTagSection(
                                            subscription: sub,
                                            posts: sectionPosts,
                                            browserVM: browserVM
                                        )
                                    } label: {
                                        Label(
                                            sub.hasAssignedFolder
                                                ? "Quick Save \(sectionPosts.count) Post\(sectionPosts.count == 1 ? "" : "s") to Assigned Folder"
                                                : "Quick Save \(sectionPosts.count) Post\(sectionPosts.count == 1 ? "" : "s")…",
                                            systemImage: sub.hasAssignedFolder ? "arrow.down.doc.fill" : "folder.badge.plus"
                                        )
                                    }

                                    if sub.hasAssignedFolder {
                                        Button {
                                            followedVM.quickSaveSectionToSelectedFolder(
                                                subscription: sub,
                                                posts: sectionPosts,
                                                browserVM: browserVM
                                            )
                                        } label: {
                                            Label("Quick Save to Another Folder…", systemImage: "folder.badge.plus")
                                        }
                                    }
                                }

                                Button {
                                    massDownloaderVM.tagQuery = sub.query
                                    browserVM.sidebarSelection = .massDownloader
                                } label: {
                                    Label("Send \"\(sub.query)\" to Mass Downloader", systemImage: "arrow.down.to.line")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    followedVM.unfollowSubscription(sub)
                                } label: {
                                    Label("Unfollow \"\(sub.query)\"", systemImage: "bell.slash")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            // Row 3: Feed Filter (New Since Last Open vs Recent Upload History) + Status Info
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    ForEach(FollowedFeedFilter.allCases) { mode in
                        let isSelected = (followedVM.feedFilter == mode)
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                followedVM.feedFilter = mode
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode == .newOnly ? "sparkles" : "clock.arrow.circlepath")
                                    .font(.caption2)
                                Text(mode.rawValue)
                                    .font(.caption.weight(isSelected ? .semibold : .regular))
                                if mode == .newOnly {
                                    let badgeCount = followedVM.selectedSubscriptionId.map { followedVM.newCount(for: $0) } ?? followedVM.totalNewPostsCount
                                    Text("(\(badgeCount))")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                }
                            }
                            .foregroundStyle(isSelected ? .white : .primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .liquidGlassCapsule(isActive: isSelected, tint: mode == .newOnly ? .pink : .cyan)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                if let status = followedVM.checkingStatusText {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if let selectedId = followedVM.selectedSubscriptionId,
                          let sub = settings.followedTags.first(where: { $0.id == selectedId }) {
                    HStack(spacing: 8) {
                        if let baseline = sub.baselinePostId {
                            Text("Baseline Post: #\(baseline)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Button(role: .destructive) {
                            followedVM.unfollowSubscription(sub)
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
        .liquidGlassPanel(cornerRadius: 16, tint: .pink, tintOpacity: 0.04)
    }

    private var tagFollowInputGroup: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(.pink)

                TextField(
                    "Follow an artist or tag set (e.g., artist_name or canine rating:s)…",
                    text: $followedVM.newTagInput
                )
                .textFieldStyle(.plain)
                .focused($isFollowInputFocused)
                .onSubmit {
                    followedVM.followInputTag()
                }
                .onChange(of: followedVM.newTagInput) { _, newValue in
                    followedVM.updateAutocomplete(for: newValue)
                }

                if !followedVM.newTagInput.isEmpty {
                    Button {
                        followedVM.newTagInput = ""
                        followedVM.autocompleteSuggestions = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .liquidGlassCapsule(isActive: isFollowInputFocused, tint: .pink)

            Button {
                followedVM.followInputTag()
            } label: {
                Label("Follow Tag", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .pink, isProminent: true))
            .fixedSize(horizontal: true, vertical: false)
            .disabled(followedVM.newTagInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var tagHeaderActionButtons: some View {
        HStack(spacing: 8) {
            Button {
                Task { await followedVM.checkAllFollowedTags() }
            } label: {
                if followedVM.isChecking {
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
            .disabled(followedVM.isChecking || settings.followedTags.isEmpty)
            .help("Check all followed tags for new uploads")

            if followedVM.totalNewPostsCount > 0 {
                Button {
                    followedVM.markAsSeen(subscriptionId: followedVM.selectedSubscriptionId)
                } label: {
                    Label(
                        followedVM.selectedSubscriptionId == nil ? "Clear All New" : "Clear New Posts",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .green))
                .fixedSize(horizontal: true, vertical: false)
                .help("Clear new posts from the New Posts page")
            }

            if !followedVM.displayedPosts.isEmpty {
                let allAssigned = followedVM.allActiveSectionsHaveAssignedFolders
                Button {
                    followedVM.quickSaveAllDisplayed(browserVM: browserVM)
                } label: {
                    if followedVM.isSavingAllDisplayed {
                        HStack(spacing: 5) {
                            ProgressView()
                                .controlSize(.mini)
                            Text("Saving \(followedVM.savingAllProgressText ?? "")")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .lineLimit(1)
                        }
                    } else {
                        Label(
                            allAssigned
                                ? "Quick Save All (\(followedVM.displayedPosts.count))"
                                : "Quick Save All (\(followedVM.displayedPosts.count))…",
                            systemImage: allAssigned ? "arrow.down.doc.fill" : "folder.badge.plus"
                        )
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    }
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .blue, isProminent: allAssigned))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(followedVM.isSavingAllDisplayed)
                .help(
                    allAssigned
                        ? "Quick save all displayed posts directly into each tag's designated folder"
                        : "Choose a folder to quick save all displayed posts at once"
                )
            }

            Button {
                settings.selectedSettingsTab = 3
                browserVM.showSettingsSheet = true
            } label: {
                Label("Tag Folders…", systemImage: "folder.fill.badge.plus")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .pink))
            .fixedSize(horizontal: true, vertical: false)
            .help("Configure designated folders for followed tags")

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
            .liquidGlassCapsule(isActive: false, tint: .cyan)
            .help("Export or import saved tags and pools (.json)")
        }
    }

    // MARK: - Main Feed Content

    private var mainFeedContent: some View {
        Group {
            if settings.followedTags.isEmpty {
                ContentUnavailableView {
                    Label("No Followed Tags Yet", systemImage: "bell.badge")
                } description: {
                    Text("Follow your favorite artists, characters, or tag combinations above (or from any tag menu in the inspector). New uploads will stay here in the New Posts page across app launches until you clear them.")
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 20)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if followedVM.isChecking && followedVM.activeTagSections.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(followedVM.checkingStatusText ?? "Checking followed tags for new uploads…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(28)
                .liquidGlassPanel(cornerRadius: 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if followedVM.activeTagSections.isEmpty {
                if followedVM.feedFilter == .newOnly {
                    ContentUnavailableView {
                        Label("No Unread New Posts", systemImage: "checkmark.seal.fill")
                    } description: {
                        if let selectedId = followedVM.selectedSubscriptionId,
                           let sub = settings.followedTags.first(where: { $0.id == selectedId }) {
                            Text("All new uploads for \"\(sub.query)\" have been cleared. Any future uploads will stay here until you clear them.")
                        } else {
                            Text("All new uploads across your \(settings.followedTags.count) followed tag\(settings.followedTags.count == 1 ? "" : "s") have been cleared. Any future uploads will stay here until you clear them.")
                        }
                    } actions: {
                        HStack(spacing: 10) {
                            Button {
                                withAnimation(.snappy) {
                                    followedVM.feedFilter = .allRecent
                                }
                            } label: {
                                Label("View Recent Upload History", systemImage: "clock.arrow.circlepath")
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))

                            if let selectedId = followedVM.selectedSubscriptionId {
                                Button {
                                    followedVM.rewindBaselineToShowRecentAsNew(for: selectedId, count: 5)
                                } label: {
                                    Label("Show Last 5 Uploads as New", systemImage: "sparkles")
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
                        "No Uploads Found",
                        systemImage: "magnifyingglass",
                        description: Text("No posts matched this followed tag query.")
                    )
                    .padding(28)
                    .liquidGlassPanel(cornerRadius: 20)
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(followedVM.activeTagSections, id: \.subscription.id) { section in
                            tagUpdateSectionCard(subscription: section.subscription, posts: section.posts)
                        }
                    }
                    .padding(22)
                }
            }
        }
    }

    private func tagUpdateSectionCard(subscription: FollowedTagSubscription, posts: [E621Post]) -> some View {
        let newCount = followedVM.newCount(for: subscription.id)

        return VStack(alignment: .leading, spacing: 12) {
            // Responsive Section Header: single row when wide, clean 2-row bar when narrower
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    tagSectionTitleBlock(subscription: subscription, posts: posts, newCount: newCount)
                        .frame(minWidth: 200, alignment: .leading)
                    Spacer(minLength: 8)
                    tagSectionActionButtons(subscription: subscription, posts: posts, newCount: newCount)
                }

                VStack(alignment: .leading, spacing: 8) {
                    tagSectionTitleBlock(subscription: subscription, posts: posts, newCount: newCount)
                    HStack(spacing: 8) {
                        tagSectionActionButtons(subscription: subscription, posts: posts, newCount: newCount)
                        Spacer(minLength: 0)
                    }
                }
            }

            Divider().opacity(0.35)

            // Posts Grid for this Tag Section
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: browserVM.thumbnailSize, maximum: browserVM.thumbnailSize + 50), spacing: 16)],
                spacing: 16
            ) {
                ForEach(posts) { post in
                    let isNewPost = followedVM.isPostNew(post.id, in: subscription.id)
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
                        },
                        assignedFolderSaveTitle: subscription.assignedFolderURL.map { "Quick Save to \($0.lastPathComponent)" },
                        onQuickSaveToAssignedFolder: subscription.assignedFolderURL != nil ? {
                            followedVM.quickSaveSingleTagPost(
                                post,
                                in: subscription,
                                browserVM: browserVM
                            )
                        } : nil
                    )
                    .overlay(alignment: .topLeading) {
                        if isNewPost {
                            Button {
                                withAnimation(.snappy(duration: 0.18)) {
                                    followedVM.clearSinglePost(post.id, in: subscription.id)
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Text("NEW")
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
                            .help("Clear this post from New Posts")
                        }
                    }
                }
            }
        }
        .padding(16)
        .liquidGlassPanel(cornerRadius: 18, tint: .pink, tintOpacity: 0.04)
    }

    private func tagSectionTitleBlock(subscription: FollowedTagSubscription, posts: [E621Post], newCount: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: newCount > 0 ? "bell.badge.fill" : "tag.fill")
                .font(.title3)
                .foregroundStyle(newCount > 0 ? .pink : .cyan)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(subscription.query)
                        .font(.headline.bold())
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if newCount > 0 {
                        Text("+\(newCount) NEW POST\(newCount == 1 ? "" : "S")")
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
                    Text("\(posts.count) post\(posts.count == 1 ? "" : "s") shown")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if let baseline = subscription.baselinePostId {
                        Text("• Baseline #\(baseline)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Menu {
                        if let folderURL = subscription.assignedFolderURL {
                            Button {
                                NSWorkspace.shared.open(folderURL)
                            } label: {
                                Label("Open \"\(folderURL.lastPathComponent)\" in Finder", systemImage: "folder")
                            }
                        }

                        Button {
                            if let chosen = settings.promptAndAssignFolder(forTagSubscriptionId: subscription.id) {
                                browserVM.showToast("Assigned \"\(subscription.query)\" to \(chosen.lastPathComponent)")
                            }
                        } label: {
                            Label(
                                subscription.hasAssignedFolder ? "Reselect Folder for This Tag…" : "Select Folder for This Tag…",
                                systemImage: "folder.badge.plus"
                            )
                        }

                        Button {
                            settings.selectedSettingsTab = 3
                            browserVM.showSettingsSheet = true
                        } label: {
                            Label("Manage All Tag Folders…", systemImage: "gearshape")
                        }

                        if subscription.hasAssignedFolder {
                            Divider()
                            Button(role: .destructive) {
                                settings.setAssignedFolder(path: nil, forTagSubscriptionId: subscription.id)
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
                    .help(subscription.assignedFolderPath ?? "Click to assign a designated folder on your Mac for this followed tag")
                }
            }
        }
    }

    @ViewBuilder
    private func tagSectionActionButtons(subscription: FollowedTagSubscription, posts: [E621Post], newCount: Int) -> some View {
        let isSavingSection = followedVM.savingSubscriptionIds.contains(subscription.id)
        let savingProgress = followedVM.savingProgressBySubscriptionId[subscription.id]

        HStack(spacing: 8) {
            Button {
                followedVM.quickSaveTagSection(
                    subscription: subscription,
                    posts: posts,
                    browserVM: browserVM
                )
            } label: {
                if isSavingSection {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Saving \(savingProgress ?? "")")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .lineLimit(1)
                    }
                } else {
                    Label(
                        followedVM.feedFilter == .newOnly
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
            .disabled(isSavingSection)
            .help(
                subscription.hasAssignedFolder
                    ? "Quick save \(posts.count) post\(posts.count == 1 ? "" : "s") for \"\(subscription.query)\" to \(subscription.assignedFolderPath ?? "")"
                    : "Select a designated folder for \"\(subscription.query)\" and quick save \(posts.count) post\(posts.count == 1 ? "" : "s")"
            )

            if newCount > 0 {
                Button {
                    followedVM.markAsSeen(subscriptionId: subscription.id)
                } label: {
                    Label("Clear New Posts", systemImage: "checkmark.circle")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .green))
                .fixedSize(horizontal: true, vertical: false)
            } else {
                Button {
                    followedVM.rewindBaselineToShowRecentAsNew(for: subscription.id, count: 5)
                } label: {
                    Label("Show Last 5 as New", systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .pink))
                .fixedSize(horizontal: true, vertical: false)
            }

            Button {
                browserVM.searchForTag(subscription.query)
            } label: {
                Label("Browse Tag", systemImage: "magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Tag Autocomplete Dropdown

    private var autocompleteOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(followedVM.autocompleteSuggestions) { suggestion in
                Button {
                    followedVM.applyAutocompleteTag(suggestion)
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
        .liquidGlassPanel(cornerRadius: 12, tint: .pink, tintOpacity: 0.05, shadowRadius: 18)
    }
}
