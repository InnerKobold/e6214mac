import SwiftUI
import AppKit

struct PostGalleryView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @Binding var showInspector: Bool
    @ViewState private var useOriginalResolution: Bool = !AppSettings.shared.useSampleForViewing
    @ViewState private var isSlideshowPlaying: Bool = false

    private var activePost: E621Post? {
        viewModel.selectedPost ?? viewModel.posts.first
    }

    private var currentIndex: Int {
        viewModel.selectedPostIndex ?? 0
    }

    var body: some View {
        VStack(spacing: 10) {
            if let post = activePost {
                galleryTopInfoBar(for: post)
                    .padding(.horizontal, 14)

                // Main Gallery Media Stage with Left/Right Navigation Overlays
                ZStack {
                    PostMediaViewer(post: post, useOriginalResolution: $useOriginalResolution)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.32),
                                            Color.cyan.opacity(0.20),
                                            Color.white.opacity(0.14)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.1
                                )
                        )

                    // Left / Right Stage Navigation Controls
                    HStack {
                        Button {
                            viewModel.selectPreviousPost()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 68)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color(red: 0.06, green: 0.10, blue: 0.18).opacity(0.78))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.white.opacity(0.35), lineWidth: 1.0)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.posts.count <= 1)
                        .keyboardShortcut(.leftArrow, modifiers: [])
                        .help("Previous Post (←)")

                        Spacer()

                        if currentIndex + 1 >= viewModel.posts.count {
                            Button {
                                viewModel.nextPage()
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: "forward.end.fill")
                                        .font(.system(size: 15, weight: .bold))
                                    Text("Next Page")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundStyle(.white)
                                .frame(width: 60, height: 68)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.cyan.opacity(0.75))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.white.opacity(0.55), lineWidth: 1.1)
                                )
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut(.rightArrow, modifiers: [])
                            .help("Load Next Page (→)")
                        } else {
                            Button {
                                viewModel.selectNextPost()
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 42, height: 68)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(Color(red: 0.06, green: 0.10, blue: 0.18).opacity(0.78))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(Color.white.opacity(0.35), lineWidth: 1.0)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.posts.count <= 1)
                            .keyboardShortcut(.rightArrow, modifiers: [])
                            .help("Next Post (→)")
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Horizontal Filmstrip Scrubber
                galleryFilmstrip(activePost: post)
                    .padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 6)
        .onChange(of: activePost?.id) { _, _ in
            useOriginalResolution = !AppSettings.shared.useSampleForViewing
        }
        .task(id: isSlideshowPlaying) {
            guard isSlideshowPlaying else { return }
            while !Task.isCancelled && isSlideshowPlaying {
                try? await Task.sleep(for: .seconds(4.5))
                guard !Task.isCancelled && isSlideshowPlaying else { break }
                if currentIndex + 1 < viewModel.posts.count {
                    viewModel.selectNextPost()
                } else {
                    isSlideshowPlaying = false
                }
            }
        }
    }

    // MARK: - Top Gallery Info & Quick Actions Bar

    private func galleryTopInfoBar(for post: E621Post) -> some View {
        HStack(spacing: 10) {
            // Position Counter
            Text("\(currentIndex + 1) / \(viewModel.posts.count)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .liquidGlassCapsule(isActive: true, tint: .cyan)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Post #\(post.id)")
                        .font(.subheadline.weight(.bold))
                    Text("by \(post.artistSummary)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    Text(post.ratingDisplay)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(post.ratingColor)

                    Text("•")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Label("\(post.score.total)", systemImage: post.score.total >= 0 ? "arrow.up" : "arrow.down")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(post.score.total >= 0 ? .green : .red)

                    Label("\(post.favCount)", systemImage: "heart.fill")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.pink)

                    Text("•")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Text("\(post.dimensionsText) • \(post.fileExtension.uppercased()) (\(post.formattedFileSize))")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Sample vs Original Resolution Toggle
            Button {
                useOriginalResolution.toggle()
            } label: {
                Label(
                    useOriginalResolution ? "Original" : "Sample",
                    systemImage: useOriginalResolution ? "sparkles" : "bolt.fill"
                )
                .font(.caption.weight(.semibold))
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .purple, isProminent: useOriginalResolution))
            .help("Switch between Sample and Original resolution")

            // Slideshow Auto-Advance Toggle
            Button {
                isSlideshowPlaying.toggle()
            } label: {
                Label(
                    isSlideshowPlaying ? "Pause" : "Slideshow",
                    systemImage: isSlideshowPlaying ? "pause.fill" : "play.fill"
                )
                .font(.caption.weight(.semibold))
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .orange, isProminent: isSlideshowPlaying))
            .help("Automatically advance through posts every 4.5 seconds")

            // Quick Save Button
            Button {
                viewModel.downloadPost(post, promptForLocation: false)
            } label: {
                Label("Save", systemImage: "arrow.down.circle.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .blue))
            .disabled(viewModel.isDownloading)
            .help("Quick Save post to \(AppSettings.shared.downloadDirectoryPath)")

            // Favorite Button
            Button {
                viewModel.toggleFavorite(for: post)
            } label: {
                Label(
                    post.isFavorited ? "Favorited" : "Favorite",
                    systemImage: post.isFavorited ? "heart.fill" : "heart"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
            }
            .buttonStyle(
                LiquidGlassButtonStyle(
                    tint: post.isFavorited ? .pink : .cyan,
                    isProminent: true
                )
            )
            .disabled(viewModel.favoritingPostIds.contains(post.id))
            .help("Toggle Favorite")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .liquidGlassPanel(cornerRadius: 14, tint: .cyan, tintOpacity: 0.04)
    }

    // MARK: - Horizontal Filmstrip Scrubber

    private func galleryFilmstrip(activePost: E621Post) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(viewModel.posts) { item in
                        let isSelected = item.id == activePost.id
                        GalleryFilmstripItemView(
                            post: item,
                            isSelected: isSelected,
                            onSelect: {
                                withAnimation(.snappy(duration: 0.18)) {
                                    viewModel.selectedPost = item
                                }
                            }
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .frame(height: 92)
            .liquidGlassPanel(cornerRadius: 16, tint: .cyan, tintOpacity: 0.03)
            .onChange(of: activePost.id) { _, newId in
                withAnimation(.easeInOut(duration: 0.22)) {
                    proxy.scrollTo(newId, anchor: .center)
                }
            }
            .onAppear {
                proxy.scrollTo(activePost.id, anchor: .center)
            }
        }
    }
}

private struct GalleryFilmstripItemView: View {
    let post: E621Post
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RemoteImageView(url: post.resolvedPreviewURL, contentMode: .fill)
                .frame(width: 74, height: 74)
                .clipped()

            if post.isVideo || post.isAnimatedGif || post.isFlash {
                Text(post.fileExtension.uppercased())
                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(
                        (post.isVideo ? Color.purple : Color.orange).opacity(0.88),
                        in: Capsule()
                    )
                    .padding(4)
            } else if post.isFavorited {
                Image(systemName: "heart.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.pink)
                    .padding(4)
                    .background(Color.black.opacity(0.55), in: Circle())
                    .padding(3)
            }
        }
        .frame(width: 74, height: 74)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isSelected ? Color.cyan : Color.white.opacity(0.24),
                    lineWidth: isSelected ? 2.5 : 1.0
                )
        )
        .scaleEffect(isSelected ? 1.06 : 0.96)
        .opacity(isSelected ? 1.0 : 0.72)
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
    }
}
