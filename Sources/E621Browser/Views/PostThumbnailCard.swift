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
            // so .fill images never overflow layout bounds or overlap adjacent grid rows
            Color.clear
                .aspectRatio(1.0, contentMode: .fit)
                .overlay {
                    ZStack {
                        if isHovered {
                            RemoteImageView(url: post.resolvedPreviewURL, contentMode: .fill)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .blur(radius: 14)
                                .overlay(Color.black.opacity(0.38))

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
                    // Badges & quick-favorite overlay
                    VStack {
                        HStack(spacing: 5) {
                            Text(post.ratingShort)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(post.ratingColor.opacity(0.9), in: Capsule())

                            if post.isVideo {
                                Label(post.fileExtension.uppercased(), systemImage: "play.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.blue.opacity(0.88), in: Capsule())
                            } else if post.isAnimatedGif {
                                Text("GIF")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.purple.opacity(0.88), in: Capsule())
                            }

                            Spacer()

                            Button(action: onToggleFavorite) {
                                Image(systemName: post.isFavorited ? "heart.fill" : "heart")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(post.isFavorited ? Color.pink : Color.white)
                                    .padding(6)
                                    .background(.black.opacity(0.55), in: Circle())
                                    .scaleEffect(isFavoriting ? 0.85 : 1.0)
                            }
                            .buttonStyle(.plain)
                            .opacity((isHovered || post.isFavorited) ? 1.0 : 0.0)
                            .help(post.isFavorited ? "Remove from Favorites" : "Add to Favorites")
                        }
                        .padding(6)

                        Spacer()

                        if isHovered {
                            HStack {
                                Text(post.artistSummary)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(post.dimensionsText)
                                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 5))
                            .padding(5)
                        }
                    }
                }
                .clipped()

            // Bottom stats bar
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    Image(systemName: post.score.total >= 0 ? "arrow.up" : "arrow.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(post.score.total > 0 ? .green : (post.score.total < 0 ? .red : .secondary))
                    Text("\(post.score.total)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                }

                HStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(post.isFavorited ? .pink : .secondary)
                    Text("\(post.favCount)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                }

                Spacer()

                Text("#\(post.id)")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.4) : Color.primary.opacity(0.1)),
                    lineWidth: isSelected ? 3 : (isHovered ? 1.5 : 1)
                )
        )
        .scaleEffect(isHovered ? 1.18 : 1.0)
        .shadow(
            color: .black.opacity(isHovered ? 0.42 : 0.08),
            radius: isHovered ? 14 : 3,
            y: isHovered ? 6 : 2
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
