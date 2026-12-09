import SwiftUI
import AppKit

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX)
        }
        return CGSize(width: min(totalWidth, maxWidth), height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
    }
}

private final class VerticalResizeCursorNSView: NSView {
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeUpDown)
    }
}

private struct VerticalResizeCursorView: NSViewRepresentable {
    func makeNSView(context: Context) -> VerticalResizeCursorNSView {
        VerticalResizeCursorNSView()
    }

    func updateNSView(_ nsView: VerticalResizeCursorNSView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}

struct PostDetailInspectorView: View {
    let post: E621Post
    @ObservedObject var viewModel: BrowserViewModel
    var showMediaPreview: Bool = true
    @ViewState private var useOriginalResolution: Bool = !AppSettings.shared.useSampleForViewing
    @ViewState private var mediaPaneHeight: Double = AppSettings.shared.savedInspectorMediaHeight
    @ViewState private var dragStartMediaHeight: Double? = nil
    @ViewState private var isHoveringVerticalDivider: Bool = false

    var body: some View {
        ZStack {
            LiquidGlassCanvasBackground()

            if showMediaPreview {
                GeometryReader { splitGeo in
                    let dividerHeight: CGFloat = 7
                    let totalHeight = max(Double(splitGeo.size.height), 1)
                    let minMediaHeight = min(220.0, totalHeight * 0.45)
                    let minMetadataHeight = min(180.0, totalHeight * 0.35)
                    let maxMediaHeight = max(minMediaHeight, totalHeight - Double(dividerHeight) - minMetadataHeight)
                    let clampedMediaHeight = min(max(mediaPaneHeight, minMediaHeight), maxMediaHeight)

                    VStack(spacing: 0) {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: clampedMediaHeight)
                            .overlay {
                                PostMediaViewer(post: post, useOriginalResolution: $useOriginalResolution)
                            }
                            .clipped()

                        ZStack {
                            Color.clear
                            Rectangle()
                                .fill(
                                    (isHoveringVerticalDivider || dragStartMediaHeight != nil)
                                        ? Color.cyan.opacity(0.75)
                                        : Color.white.opacity(0.16)
                                )
                                .frame(height: 1)
                            VerticalResizeCursorView()
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: dividerHeight)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            isHoveringVerticalDivider = hovering
                        }
                        .onTapGesture(count: 2) {
                            let defaultHeight = min(max(440.0, minMediaHeight), maxMediaHeight)
                            withAnimation(.snappy(duration: 0.18)) {
                                mediaPaneHeight = defaultHeight
                            }
                            AppSettings.shared.savedInspectorMediaHeight = defaultHeight
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                .onChanged { value in
                                    let start = dragStartMediaHeight ?? clampedMediaHeight
                                    if dragStartMediaHeight == nil {
                                        dragStartMediaHeight = start
                                    }
                                    let proposed = start + value.translation.height
                                    mediaPaneHeight = min(max(proposed, minMediaHeight), maxMediaHeight)
                                }
                                .onEnded { _ in
                                    dragStartMediaHeight = nil
                                    AppSettings.shared.savedInspectorMediaHeight = mediaPaneHeight
                                }
                        )
                        .help("Drag to resize media preview (double-click to reset)")

                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .overlay {
                                inspectorMetadataPane
                            }
                            .clipped()
                    }
                }
            } else {
                inspectorMetadataPane
            }
        }
        .task(id: post.id) {
            useOriginalResolution = !AppSettings.shared.useSampleForViewing
            for poolId in post.pools {
                await viewModel.fetchPoolIfNeeded(poolId: poolId)
            }
        }
    }

    private var inspectorMetadataPane: some View {
        ZStack {
            LiquidGlassCanvasBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    actionToolbar
                        .padding(12)
                        .liquidGlassPanel(cornerRadius: 14, tint: .cyan, tintOpacity: 0.04)

                    metadataGrid

                    if post.relationships.parentId != nil || !post.relationships.children.isEmpty || !post.pools.isEmpty {
                        relationshipsAndPoolsSection
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .liquidGlassPanel(cornerRadius: 14, tint: .purple, tintOpacity: 0.05)
                    }

                    categorizedTagsSection
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .liquidGlassPanel(cornerRadius: 14)

                    if !post.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        descriptionSection
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .liquidGlassPanel(cornerRadius: 14)
                    }

                    if !post.sources.isEmpty {
                        sourcesSection
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .liquidGlassPanel(cornerRadius: 14)
                    }
                }
                .padding(14)
            }
        }
    }

    // MARK: - Subviews

    private var actionToolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Post #\(post.id)")
                        .font(.title3.bold())
                    HStack(spacing: 6) {
                        Text("by \(post.artistSummary)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        let cleanArtists = post.tags.artist.filter { $0 != "conditional_dnp" && $0 != "sound_warning" }
                        if let primaryArtist = cleanArtists.first {
                            let isFollowingArtist = AppSettings.shared.isFollowingTag(primaryArtist)
                            Button {
                                viewModel.toggleFollowTag(primaryArtist)
                            } label: {
                                Label(
                                    isFollowingArtist ? "Following" : "Follow Artist",
                                    systemImage: isFollowingArtist ? "bell.badge.fill" : "bell"
                                )
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isFollowingArtist ? .pink : .cyan)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .liquidGlassCapsule(isActive: false, tint: isFollowingArtist ? .pink : .cyan)
                            }
                            .buttonStyle(.plain)
                            .help(isFollowingArtist ? "Unfollow \(primaryArtist)'s upload history" : "Follow \(primaryArtist) to see new uploads when opening the app")
                        }
                    }
                }

                Spacer()

                // Primary Liquid Glass Favorite Toggle Button
                Button {
                    viewModel.toggleFavorite(for: post)
                } label: {
                    Label(
                        post.isFavorited ? "Favorited" : "Add to Favorites",
                        systemImage: post.isFavorited ? "heart.fill" : "heart"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                }
                .buttonStyle(
                    LiquidGlassButtonStyle(
                        tint: post.isFavorited ? .pink : .cyan,
                        isProminent: true
                    )
                )
                .disabled(viewModel.favoritingPostIds.contains(post.id))
                .keyboardShortcut("f", modifiers: [])
                .help("Toggle Favorite (Shortcut: F)")
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.downloadPost(post, promptForLocation: false)
                } label: {
                    Label("Quick Save", systemImage: "arrow.down.circle.fill")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .blue))
                .disabled(viewModel.isDownloading)
                .help("Save to \(AppSettings.shared.downloadDirectoryPath)")

                Button {
                    viewModel.downloadPost(post, promptForLocation: true)
                } label: {
                    Label("Save As…", systemImage: "folder")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .secondary))
                .disabled(viewModel.isDownloading)

                Spacer()

                Menu {
                    if let webURL = URL(string: "https://\(AppSettings.shared.host.rawValue)/posts/\(post.id)") {
                        Link(destination: webURL) {
                            Label("Open Post on \(AppSettings.shared.host.rawValue)", systemImage: "safari")
                        }
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(webURL.absoluteString, forType: .string)
                            viewModel.showToast("Copied post URL to clipboard")
                        } label: {
                            Label("Copy Post Link", systemImage: "link")
                        }
                    }
                    if let fileURL = post.resolvedFileURL {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(fileURL.absoluteString, forType: .string)
                            viewModel.showToast("Copied direct media URL")
                        } label: {
                            Label("Copy Direct Media URL", systemImage: "photo.on.rectangle")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)
            }
        }
    }

    private var metadataGrid: some View {
        HStack(spacing: 10) {
            statBadge(
                title: "Rating",
                value: post.ratingDisplay,
                color: post.ratingColor
            )
            statBadge(
                title: "Score",
                value: "\(post.score.total) (↑\(post.score.up) ↓\(abs(post.score.down)))",
                color: post.score.total >= 0 ? .green : .red
            )
            statBadge(
                title: "Favorites",
                value: "\(post.favCount)",
                color: .pink
            )
            statBadge(
                title: "File",
                value: "\(post.dimensionsText) • \(post.fileExtension.uppercased()) (\(post.formattedFileSize))",
                color: .cyan
            )
        }
    }

    private func statBadge(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassPanel(cornerRadius: 10, tint: color, tintOpacity: 0.06, shadowRadius: 6)
    }

    private var relationshipsAndPoolsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let parentId = post.relationships.parentId {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.left.up")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text("Parent Post:")
                        .font(.caption.weight(.semibold))
                    Button("#\(parentId)") {
                        viewModel.loadPostById(parentId)
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    Button("Search Family") {
                        viewModel.searchForTag("parent:\(parentId)")
                    }
                    .controlSize(.mini)
                }
            }

            if !post.relationships.children.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.caption)
                        .foregroundStyle(.blue)
                    Text("Child Posts:")
                        .font(.caption.weight(.semibold))
                    ForEach(post.relationships.children.prefix(5), id: \.self) { childId in
                        Button("#\(childId)") {
                            viewModel.loadPostById(childId)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }
            }

            if !post.pools.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(post.pools, id: \.self) { poolId in
                        HStack(spacing: 6) {
                            Image(systemName: "books.vertical.fill")
                                .font(.caption)
                                .foregroundStyle(.purple)
                            if let pool = viewModel.loadedPools[poolId] {
                                Button("Pool: \(pool.formattedName) (\(pool.postCount) pages)") {
                                    viewModel.openPoolInBrowser(poolId)
                                }
                                .buttonStyle(.link)
                                .font(.caption.weight(.medium))
                            } else {
                                Button("Open Pool #\(poolId)") {
                                    viewModel.openPoolInBrowser(poolId)
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }

                            Spacer()

                            let isFollowingPool = AppSettings.shared.isFollowingPool(poolId)
                            Button {
                                viewModel.toggleFollowPoolById(poolId)
                            } label: {
                                Label(
                                    isFollowingPool ? "Following" : "Follow Pool",
                                    systemImage: isFollowingPool ? "bell.badge.fill" : "bell"
                                )
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isFollowingPool ? .pink : .purple)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .liquidGlassCapsule(isActive: false, tint: isFollowingPool ? .pink : .purple)
                            }
                            .buttonStyle(.plain)

                            Button {
                                viewModel.openPoolIdInDownloader(poolId)
                            } label: {
                                Label("Download Pool", systemImage: "list.number")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.cyan)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .liquidGlassCapsule(isActive: false, tint: .cyan)
                            }
                            .buttonStyle(.plain)
                            .help("Open in Sequential Pool Downloader")
                        }
                    }
                }
            }
        }
    }

    private var categorizedTagsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(post.tags.categorizedList, id: \.category) { section in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(section.category.color)
                            .frame(width: 7, height: 7)
                        Text("\(section.category.rawValue) (\(section.tags.count))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }

                    FlowLayout(spacing: 6) {
                        ForEach(section.tags, id: \.self) { tag in
                            Menu {
                                Button {
                                    viewModel.searchForTag(tag)
                                } label: {
                                    Label("Search \"\(tag)\"", systemImage: "magnifyingglass")
                                }
                                Button {
                                    viewModel.appendTagToSearch(tag, negated: false)
                                } label: {
                                    Label("Add +\(tag) to Current Search", systemImage: "plus.circle")
                                }
                                Button {
                                    viewModel.appendTagToSearch(tag, negated: true)
                                } label: {
                                    Label("Exclude -\(tag) from Search", systemImage: "minus.circle")
                                }
                                Divider()
                                Button {
                                    viewModel.toggleFollowTag(tag)
                                } label: {
                                    Label(
                                        AppSettings.shared.isFollowingTag(tag) ? "Unfollow Tag Upload History" : "Follow Tag Upload History",
                                        systemImage: AppSettings.shared.isFollowingTag(tag) ? "bell.slash" : "bell.badge"
                                    )
                                }
                                Button {
                                    AppSettings.shared.toggleSavedSearch(tag)
                                    viewModel.showToast(
                                        AppSettings.shared.isSavedSearch(tag)
                                            ? "Pinned \"\(tag)\" to Sidebar"
                                            : "Unpinned \"\(tag)\""
                                    )
                                } label: {
                                    Label(
                                        AppSettings.shared.isSavedSearch(tag) ? "Remove from Saved Searches" : "Save Tag to Sidebar",
                                        systemImage: "bookmark"
                                    )
                                }
                                Button {
                                    let wasBlacklisted = AppSettings.shared.isTagBlacklisted(tag)
                                    AppSettings.shared.toggleBlacklistedTag(tag)
                                    viewModel.showToast(
                                        wasBlacklisted
                                            ? "Removed \"\(tag)\" from Blacklist"
                                            : "Added \"\(tag)\" to Blacklist"
                                    )
                                } label: {
                                    Label(
                                        AppSettings.shared.isTagBlacklisted(tag) ? "Remove \"\(tag)\" from Blacklist" : "Add \"\(tag)\" to Blacklist",
                                        systemImage: AppSettings.shared.isTagBlacklisted(tag) ? "eye" : "eye.slash"
                                    )
                                }
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(tag, forType: .string)
                                } label: {
                                    Label("Copy Tag Name", systemImage: "doc.on.doc")
                                }
                            } label: {
                                Text(tag)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(section.category.color)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .liquidGlassCapsule(isActive: false, tint: section.category.color)
                            } primaryAction: {
                                viewModel.searchForTag(tag)
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Description")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Text(post.description)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sources")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            ForEach(post.sources, id: \.self) { src in
                if let url = URL(string: src), url.scheme != nil {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.right.square")
                                .font(.caption2)
                            Text(src)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                } else {
                    Text(src)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }
}
