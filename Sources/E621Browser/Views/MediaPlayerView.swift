import SwiftUI
import WebKit
import AVKit
import AppKit

// MARK: - Native AppKit Animated GIF View for Thumbnails

struct AnimatedNSImageViewRepresentable: NSViewRepresentable {
    let image: NSImage
    let isFit: Bool

    func makeNSView(context: Context) -> NSImageView {
        let imageView = NSImageView()
        imageView.animates = true
        imageView.canDrawSubviewsIntoLayer = true
        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = isFit ? .scaleProportionallyUpOrDown : .scaleAxesIndependently
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        imageView.image = image
        return imageView
    }

    func updateNSView(_ imageView: NSImageView, context: Context) {
        if imageView.image !== image {
            imageView.image = image
        }
        imageView.animates = true
        imageView.imageScaling = isFit ? .scaleProportionallyUpOrDown : .scaleAxesIndependently
    }
}

struct AnimatedGifThumbnailView: View {
    let gifURL: URL?
    let previewURL: URL?
    var contentMode: ContentMode = .fill

    @StateObject private var gifLoader = RemoteImageLoader()

    var body: some View {
        ZStack {
            if let animatedImage = gifLoader.nsImage {
                GeometryReader { geo in
                    let imgSize = animatedImage.size
                    let aspect = (imgSize.height > 0 && imgSize.width > 0) ? (imgSize.width / imgSize.height) : 1.0
                    if contentMode == .fit {
                        AnimatedNSImageViewRepresentable(image: animatedImage, isFit: true)
                            .frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        // Fill square container while preserving aspect ratio
                        let targetWidth = aspect >= 1.0 ? geo.size.height * aspect : geo.size.width
                        let targetHeight = aspect >= 1.0 ? geo.size.height : geo.size.width / max(aspect, 0.01)
                        AnimatedNSImageViewRepresentable(image: animatedImage, isFit: true)
                            .frame(width: targetWidth, height: targetHeight)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                }
                .allowsHitTesting(false)
            } else {
                RemoteImageView(url: previewURL, contentMode: contentMode)
            }
        }
        .task(id: gifURL) {
            await gifLoader.load(url: gifURL)
        }
    }
}

// MARK: - Thumbnail Hover Video Player (.webm / .mp4)

final class NonInteractiveWKWebView: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

struct ThumbnailVideoHoverView: NSViewRepresentable {
    let videoURL: URL
    let muted: Bool

    func makeNSView(context: Context) -> NonInteractiveWKWebView {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        let webView = NonInteractiveWKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = AppSettings.shared.userAgent
        webView.setValue(false, forKey: "drawsBackground")
        loadVideoHTML(into: webView, url: videoURL, muted: muted)
        return webView
    }

    func updateNSView(_ webView: NonInteractiveWKWebView, context: Context) {
        if context.coordinator.currentURL != videoURL || context.coordinator.muted != muted {
            context.coordinator.currentURL = videoURL
            context.coordinator.muted = muted
            loadVideoHTML(into: webView, url: videoURL, muted: muted)
        }
    }

    static func dismantleNSView(_ webView: NonInteractiveWKWebView, coordinator: Coordinator) {
        webView.evaluateJavaScript("document.querySelectorAll('video').forEach(v => { v.pause(); v.src = ''; });", completionHandler: nil)
        webView.loadHTMLString("", baseURL: nil)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(currentURL: videoURL, muted: muted)
    }

    private func loadVideoHTML(into webView: WKWebView, url: URL, muted: Bool) {
        let escapedURL = url.absoluteString
        let mutedAttr = muted ? "muted" : ""
        let html = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>
            html, body {
                margin: 0;
                padding: 0;
                width: 100%;
                height: 100%;
                background: transparent;
                display: flex;
                align-items: center;
                justify-content: center;
                overflow: hidden;
            }
            video {
                width: 100%;
                height: 100%;
                object-fit: contain;
                outline: none;
                pointer-events: none;
            }
        </style>
        </head>
        <body>
            <video src="\(escapedURL)" autoplay loop playsinline \(mutedAttr)></video>
        </body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: url.deletingLastPathComponent())
    }

    final class Coordinator {
        var currentURL: URL
        var muted: Bool
        init(currentURL: URL, muted: Bool) {
            self.currentURL = currentURL
            self.muted = muted
        }
    }
}

// MARK: - Full Detail Web Media View

struct WebMediaContainerView: NSViewRepresentable {
    let mediaURL: URL
    let isVideo: Bool

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = AppSettings.shared.userAgent
        webView.setValue(false, forKey: "drawsBackground")
        loadHTML(into: webView, url: mediaURL)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if context.coordinator.currentURL != mediaURL {
            context.coordinator.currentURL = mediaURL
            loadHTML(into: webView, url: mediaURL)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(currentURL: mediaURL)
    }

    private func loadHTML(into webView: WKWebView, url: URL) {
        let escapedURL = url.absoluteString
        let elementHTML: String
        if isVideo {
            elementHTML = """
            <video src="\(escapedURL)" controls autoplay loop playsinline style="max-width: 100%; max-height: 100vh; object-fit: contain; outline: none;"></video>
            """
        } else {
            elementHTML = """
            <img src="\(escapedURL)" style="max-width: 100%; max-height: 100vh; object-fit: contain;" />
            """
        }

        let html = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>
            html, body {
                margin: 0;
                padding: 0;
                width: 100%;
                height: 100%;
                background: transparent;
                display: flex;
                align-items: center;
                justify-content: center;
                overflow: hidden;
            }
        </style>
        </head>
        <body>
            \(elementHTML)
        </body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: url.deletingLastPathComponent())
    }

    final class Coordinator {
        var currentURL: URL
        init(currentURL: URL) {
            self.currentURL = currentURL
        }
    }
}

struct PostMediaViewer: View {
    let post: E621Post
    @Binding var useOriginalResolution: Bool
    @ViewState private var zoomScale: CGFloat = 1.0

    var activeImageURL: URL? {
        if useOriginalResolution {
            return post.resolvedFileURL
        }
        return post.resolvedSampleURL ?? post.resolvedFileURL
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.22)

            if post.isVideo {
                if let videoURL = (useOriginalResolution ? post.resolvedFileURL : (post.mp4VideoURL ?? post.resolvedFileURL)) {
                    WebMediaContainerView(mediaURL: videoURL, isVideo: true)
                        .id(videoURL)
                } else {
                    ContentUnavailableView("Video Unavailable", systemImage: "video.slash")
                }
            } else if post.isAnimatedGif {
                if let gifURL = post.resolvedFileURL {
                    WebMediaContainerView(mediaURL: gifURL, isVideo: false)
                        .id(gifURL)
                } else {
                    ContentUnavailableView("GIF Unavailable", systemImage: "photo.badge.exclamationmark")
                }
            } else if post.isFlash {
                VStack(spacing: 12) {
                    Image(systemName: "bolt.slash.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Adobe Flash (.swf) Post")
                        .font(.headline)
                    Text("Download the file or open in browser to view with Ruffle on e621.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let url = URL(string: "https://\(AppSettings.shared.host.rawValue)/posts/\(post.id)") {
                        Link("Open Post #\(post.id) on Web", destination: url)
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
            } else {
                GeometryReader { geo in
                    ScrollView([.horizontal, .vertical], showsIndicators: zoomScale > 1.0) {
                        RemoteImageView(url: activeImageURL, contentMode: .fit)
                            .frame(
                                width: max(geo.size.width * zoomScale, 100),
                                height: max(geo.size.height * zoomScale, 100)
                            )
                    }
                }
            }

            // Floating overlay controls for static images
            if !post.isVideo && !post.isAnimatedGif && !post.isFlash {
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.snappy) {
                            zoomScale = max(1.0, zoomScale - 0.5)
                        }
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .disabled(zoomScale <= 1.0)

                    Text("\(Int(zoomScale * 100))%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 44)

                    Button {
                        withAnimation(.snappy) {
                            zoomScale = min(4.0, zoomScale + 0.5)
                        }
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .disabled(zoomScale >= 4.0)

                    if zoomScale != 1.0 {
                        Button("Reset") {
                            withAnimation(.snappy) {
                                zoomScale = 1.0
                            }
                        }
                        .font(.caption)
                    }

                    Divider()
                        .frame(height: 14)

                    Toggle(isOn: $useOriginalResolution) {
                        Text(useOriginalResolution ? "Original (\(post.dimensionsText))" : "Sample")
                            .font(.caption)
                    }
                    .toggleStyle(.button)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .liquidGlassCapsule(isActive: false)
                .padding(.bottom, 14)
            }
        }
        .onChange(of: post.id) { _, _ in
            zoomScale = 1.0
        }
    }
}
