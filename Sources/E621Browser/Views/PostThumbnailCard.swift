import SwiftUI
import AppKit

struct PostThumbnailCard: View {
    let post: E621Post
    let isSelected: Bool
    let isFavoriting: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void
    let onQuickDownload: () -> Void
    let onSaveAs: () -> Void
    var assignedFolderSaveTitle: String? = nil
    var onQuickSaveToAssignedFolder: (() -> Void)? = nil

    @ObservedObject private var settings = AppSettings.shared
    @ViewState private var isHovered = false
    @ViewState private var loadHighResPreview = false
    @ViewState private var lastTapDate: Date = .distantPast
    @ViewState private var showDoubleClickHeart = false
    @ViewState private var doubleClickWasAddingFavorite = true

    var body: some View {
        VStack(spacing: 0) {
            // Strict 1:1 square container using Color.clear + .overlay + .clipped()
            Color.clear
                .aspectRatio(1.0, contentMode: .fit)
                .overlay {
                    if post.isAnimatedGif && settings.autoplayGifsInThumbnails {
                        ZStack {
                            if isHovered {
                                Color(red: 0.04, green: 0.07, blue: 0.14)
                            }
                            AnimatedGifThumbnailView(
                                gifURL: post.resolvedFileURL,
                                previewURL: post.resolvedPreviewURL,
                                contentMode: isHovered ? .fit : .fill
                            )
                        }
                    } else if isHovered {
                        ZStack {
                            Color(red: 0.04, green: 0.07, blue: 0.14)
                            RemoteImageView(
                                url: (!post.isVideo && loadHighResPreview) ? (post.resolvedSampleURL ?? post.resolvedPreviewURL) : post.resolvedPreviewURL,
                                contentMode: .fit
                            )
                            if post.isVideo && settings.playVideoOnThumbnailHover && loadHighResPreview,
                               let videoURL = post.thumbnailVideoPreviewURL {
                                ThumbnailVideoHoverView(
                                    videoURL: videoURL,
                                    muted: settings.muteHoverVideoPreview
                                )
                            }
                        }
                    } else {
                        RemoteImageView(url: post.resolvedPreviewURL, contentMode: .fill)
                    }
                }
                .overlay {
                    // Lightweight Liquid Glass badges & quick-favorite overlay
                    VStack {
                        HStack(spacing: 5) {
                            Text(post.ratingShort)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(post.ratingColor.opacity(0.85), in: Capsule())

                            if post.isVideo {
                                Label(post.fileExtension.uppercased(), systemImage: "play.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.cyan.opacity(0.85), in: Capsule())
                            } else if post.isAnimatedGif {
                                Text("GIF")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.purple.opacity(0.85), in: Capsule())
                            }

                            Spacer()

                            if isHovered || post.isFavorited {
                                Button(action: onToggleFavorite) {
                                    Image(systemName: post.isFavorited ? "heart.fill" : "heart")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(post.isFavorited ? Color.pink : Color.white)
                                        .padding(6.5)
                                        .background(Color.black.opacity(0.55), in: Circle())
                                        .overlay(
                                            Circle()
                                                .stroke(Color.white.opacity(0.35), lineWidth: 0.8)
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(post.isFavorited ? "Remove from Favorites" : "Add to Favorites")
                            }
                        }
                        .padding(7)

                        Spacer()

                        if isHovered {
                            HStack {
                                Text(post.artistSummary)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(post.dimensionsText)
                                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(0.28), lineWidth: 0.7)
                            )
                            .padding(6)
                        }
                    }
                    .overlay {
                        if showDoubleClickHeart {
                            Image(systemName: doubleClickWasAddingFavorite ? "heart.fill" : "heart.slash.fill")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundStyle(doubleClickWasAddingFavorite ? Color.pink : Color.white)
                                .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                                .transition(.scale(scale: 0.5).combined(with: .opacity))
                                .allowsHitTesting(false)
                        }
                    }
                }
                .clipped()

            // GPU-Fast Liquid Glass bottom stats bar (no CABackdropLayer per cell)
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Image(systemName: post.score.total >= 0 ? "arrow.up" : "arrow.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(post.score.total > 0 ? .green : (post.score.total < 0 ? .red : .secondary))
                    Text("\(post.score.total)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                }

                HStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(post.isFavorited ? .pink : .secondary)
                    Text("\(post.favCount)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                }

                Spacer()

                Text("#\(post.id)")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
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
                        colors: isSelected
                            ? [Color.cyan, Color.accentColor, Color.cyan.opacity(0.75)]
                            : (isHovered
                                ? [Color.white.opacity(0.80), Color.cyan.opacity(0.50), Color.white.opacity(0.35)]
                                : [Color.white.opacity(0.32), Color.white.opacity(0.08), Color.white.opacity(0.18)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isSelected ? 2.5 : (isHovered ? 1.8 : 1.0)
                )
        )
        .scaleEffect(isHovered ? 1.15 : 1.0)
        .zIndex(isHovered ? 100 : (isSelected ? 10 : 0))
        .background(ThumbnailHoverTrackerRepresentable(post: post))
        .contentShape(Rectangle())
        .onTapGesture {
            let now = Date()
            let isDoubleClick = settings.doubleClickThumbnailToFavorite &&
                now.timeIntervalSince(lastTapDate) <= NSEvent.doubleClickInterval

            if isDoubleClick {
                lastTapDate = .distantPast
                if !isFavoriting {
                    let willFavorite = !post.isFavorited
                    onToggleFavorite()
                    if settings.hasCredentials {
                        doubleClickWasAddingFavorite = willFavorite
                        triggerDoubleClickHeartFeedback()
                    }
                }
            } else {
                lastTapDate = now
                onSelect()
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
            if hovering {
                PostQuickLookManager.shared.setHoveredPost(post, sourceView: nil)
                Task {
                    try? await Task.sleep(for: .milliseconds(160))
                    if isHovered {
                        loadHighResPreview = true
                    }
                }
            } else {
                lastTapDate = .distantPast
                PostQuickLookManager.shared.clearHoveredPost(postId: post.id)
                loadHighResPreview = false
            }
        }
        .contextMenu {
            Button {
                PostQuickLookManager.shared.presentQuickLook(for: post)
            } label: {
                Label("Quick Look Post (Space)", systemImage: "eye")
            }

            Divider()

            Button {
                onToggleFavorite()
            } label: {
                Label(
                    post.isFavorited ? "Remove from Favorites" : "Add to Favorites",
                    systemImage: post.isFavorited ? "heart.slash" : "heart.fill"
                )
            }

            Divider()

            Button {
                onQuickDownload()
            } label: {
                Label("Quick Save to Downloads", systemImage: "arrow.down.circle")
            }

            if let assignedFolderSaveTitle, let onQuickSaveToAssignedFolder {
                Button {
                    onQuickSaveToAssignedFolder()
                } label: {
                    Label(assignedFolderSaveTitle, systemImage: "folder.badge.plus")
                }
            }

            Button {
                onSaveAs()
            } label: {
                Label("Save Media As...", systemImage: "square.and.arrow.down")
            }

            Divider()

            if let webURL = URL(string: "https://\(AppSettings.shared.host.rawValue)/posts/\(post.id)") {
                Link(destination: webURL) {
                    Label("Open Post #\(post.id) in Browser", systemImage: "safari")
                }

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(webURL.absoluteString, forType: .string)
                } label: {
                    Label("Copy Post Link", systemImage: "link")
                }
            }
        }
    }

    private func triggerDoubleClickHeartFeedback() {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.65)) {
            showDoubleClickHeart = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeOut(duration: 0.22)) {
                showDoubleClickHeart = false
            }
        }
    }
}
