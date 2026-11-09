import SwiftUI
import AppKit

struct PostThumbnailCard: View {
    let post: E621Post
    let isSelected: Bool
    let isHovered: Bool
    let isFavoriting: Bool
    let onHoverChanged: (Bool) -> Void
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void
    let onQuickDownload: () -> Void
    let onSaveAs: () -> Void

    @ViewState private var loadHighResPreview = false

    var body: some View {
        VStack(spacing: 0) {
            // Strict 1:1 square container using Color.clear + .overlay + .clipped()
            Color.clear
                .aspectRatio(1.0, contentMode: .fit)
                .overlay {
                    ZStack {
                        if isHovered {
                            RemoteImageView(url: post.resolvedPreviewURL, contentMode: .fill)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .blur(radius: 16)
                                .overlay(Color.black.opacity(0.35))

                            RemoteImageView(
                                url: loadHighResPreview ? (post.resolvedSampleURL ?? post.resolvedPreviewURL) : post.resolvedPreviewURL,
                                contentMode: .fit
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            RemoteImageView(url: post.resolvedPreviewURL, contentMode: .fill)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .overlay {
                    // Liquid Glass badges & quick-favorite overlay
                    VStack {
                        HStack(spacing: 5) {
                            Text(post.ratingShort)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .liquidGlassCapsule(isActive: true, tint: post.ratingColor)

                            if post.isVideo {
                                Label(post.fileExtension.uppercased(), systemImage: "play.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .liquidGlassCapsule(isActive: true, tint: .cyan)
                            } else if post.isAnimatedGif {
                                Text("GIF")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .liquidGlassCapsule(isActive: true, tint: .purple)
                            }

                            Spacer()

                            Button(action: onToggleFavorite) {
                                Image(systemName: post.isFavorited ? "heart.fill" : "heart")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(post.isFavorited ? Color.pink : Color.white)
                                    .padding(6.5)
                                    .liquidGlassCapsule(isActive: post.isFavorited, tint: .pink)
                                    .scaleEffect(isFavoriting ? 0.85 : 1.0)
                            }
                            .buttonStyle(.plain)
                            .opacity((isHovered || post.isFavorited) ? 1.0 : 0.0)
                            .help(post.isFavorited ? "Remove from Favorites" : "Add to Favorites")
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
                            .liquidGlassCapsule(isActive: false)
                            .padding(6)
                        }
                    }
                }
                .clipped()

            // Translucent Liquid Glass bottom stats bar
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
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: 0.6)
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
                                ? [Color.white.opacity(0.75), Color.cyan.opacity(0.45), Color.white.opacity(0.35)]
                                : [Color.white.opacity(0.36), Color.white.opacity(0.08), Color.white.opacity(0.20)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isSelected ? 2.6 : (isHovered ? 1.8 : 1.0)
                )
        )
        .scaleEffect(isHovered ? 1.18 : 1.0)
        .shadow(
            color: isSelected
                ? Color.cyan.opacity(0.32)
                : (isHovered ? Color.black.opacity(0.50) : Color.black.opacity(0.22)),
            radius: isHovered ? 18 : 6,
            y: isHovered ? 8 : 3
        )
        .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovered)
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { hovering in
            onHoverChanged(hovering)
        }
        .onChange(of: isHovered) { _, nowHovered in
            if nowHovered {
                Task {
                    try? await Task.sleep(for: .milliseconds(150))
                    if isHovered {
                        loadHighResPreview = true
                    }
                }
            } else {
                loadHighResPreview = false
            }
        }
        .contextMenu {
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
}
