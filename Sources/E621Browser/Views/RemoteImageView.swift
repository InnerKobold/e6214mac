import SwiftUI
import AppKit
import Combine

final class ImageMemoryCache: @unchecked Sendable {
    static let shared = ImageMemoryCache()
    private let cache = NSCache<NSURL, NSImage>()

    private init() {
        cache.countLimit = 400
        cache.totalCostLimit = 250 * 1024 * 1024 // 250 MB
    }

    func image(for url: URL) -> NSImage? {
        cache.object(forKey: url as NSURL)
    }

    func insert(_ image: NSImage, for url: URL, cost: Int = 0) {
        cache.setObject(image, forKey: url as NSURL, cost: cost)
    }
}

@MainActor
final class RemoteImageLoader: ObservableObject {
    @Published var nsImage: NSImage?
    @Published var isLoading: Bool = false
    @Published var hasFailed: Bool = false

    private var currentURL: URL?

    func load(url: URL?) async {
        guard let url else {
            currentURL = nil
            nsImage = nil
            isLoading = false
            hasFailed = true
            return
        }

        if currentURL == url, nsImage != nil {
            return
        }
        currentURL = url
        hasFailed = false

        if let cached = ImageMemoryCache.shared.image(for: url) {
            nsImage = cached
            isLoading = false
            return
        }

        isLoading = true
        do {
            let data = try await E621APIClient.shared.downloadMediaData(from: url)
            guard !Task.isCancelled, currentURL == url else { return }

            // Decode image off the main actor so scrolling stays 60/120fps
            let decodedImage: NSImage? = await Task.detached(priority: .userInitiated) {
                guard let img = NSImage(data: data) else { return nil }
                return img
            }.value

            guard !Task.isCancelled, currentURL == url else { return }
            if let loaded = decodedImage {
                ImageMemoryCache.shared.insert(loaded, for: url, cost: data.count)
                nsImage = loaded
                hasFailed = false
            } else {
                hasFailed = true
            }
        } catch {
            if !Task.isCancelled && currentURL == url {
                hasFailed = true
            }
        }
        if currentURL == url {
            isLoading = false
        }
    }
}

struct RemoteImageView: View {
    let url: URL?
    var contentMode: ContentMode = .fill

    @StateObject private var loader = RemoteImageLoader()

    var body: some View {
        Group {
            if let image = loader.nsImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if loader.hasFailed {
                VStack(spacing: 6) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("Preview Unavailable")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.secondary.opacity(0.08))
            } else {
                ZStack {
                    Color.secondary.opacity(0.08)
                    if loader.isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
        }
        .task(id: url) {
            await loader.load(url: url)
        }
    }
}
