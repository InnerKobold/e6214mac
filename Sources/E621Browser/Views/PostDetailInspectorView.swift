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

struct PostDetailInspectorView: View {
    let post: E621Post
    @ObservedObject var viewModel: BrowserViewModel
    @ViewState private var useOriginalResolution: Bool = !AppSettings.shared.useSampleForViewing

    var body: some View {
        VSplitView {
            // Top Pane: Interactive Media Viewer
            PostMediaViewer(post: post, useOriginalResolution: $useOriginalResolution)
                .frame(minHeight: 280, idealHeight: 440)

            // Bottom Pane: Actions, Metadata, Categorized Tags, Description
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    actionToolbar
                    Divider()
                    metadataGrid

                    if post.relationships.parentId != nil || !post.relationships.children.isEmpty || !post.pools.isEmpty {
                        relationshipsAndPoolsSection
                        Divider()
                    }

                    categorizedTagsSection

                    if !post.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Divider()
                        descriptionSection
                    }

                    if !post.sources.isEmpty {
                        Divider()
                        sourcesSection
                    }
                }
                .padding(14)
            }
            .frame(minHeight: 220)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .task(id: post.id) {
            useOriginalResolution = !AppSettings.shared.useSampleForViewing
            for poolId in post.pools {
                await viewModel.fetchPoolIfNeeded(poolId: poolId)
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
                    Text("by \(post.artistSummary)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                // Primary Favorite Toggle Button
                Button {
                    viewModel.toggleFavorite(for: post)
                } label: {
                    Label(
                        post.isFavorited ? "Favorited" : "Add to Favorites",
                        systemImage: post.isFavorited ? "heart.fill" : "heart"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(post.isFavorited ? .pink : .accentColor)
                .disabled(viewModel.favoritingPostIds.contains(post.id))
                .keyboardShortcut("f", modifiers: [])
                .help("Toggle Favorite (Shortcut: F)")
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.downloadPost(post, promptForLocation: false)
                } label: {
                    Label("Quick Save", systemImage: "arrow.down.circle.fill")
                }
                .disabled(viewModel.isDownloading)
                .help("Save to \(AppSettings.shared.downloadDirectoryPath)")

                Button {
                    viewModel.downloadPost(post, promptForLocation: true)
                } label: {
                    Label("Save As…", systemImage: "folder")
                }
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
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)
            }
        }
    }

    private var metadataGrid: some View {
        HStack(spacing: 14) {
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
                color: .secondary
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
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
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
                                Button("Pool: \(pool.formattedName) (\(pool.postCount) posts)") {
                                    viewModel.searchForTag("pool:\(poolId)")
                                }
                                .buttonStyle(.link)
                                .font(.caption.weight(.medium))
                            } else {
                                Button("Browse Pool #\(poolId)") {
                                    viewModel.searchForTag("pool:\(poolId)")
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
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

                    FlowLayout(spacing: 5) {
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
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(tag, forType: .string)
                                } label: {
                                    Label("Copy Tag Name", systemImage: "doc.on.doc")
                                }
                            } label: {
                                Text(tag)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(section.category.color)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(section.category.color.opacity(0.13), in: Capsule())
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
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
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
