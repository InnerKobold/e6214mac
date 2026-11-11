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

// MARK: - Full Detail Web Media View & Native Fullscreen Host

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

private final class FullscreenKeyWindow: NSWindow {
    var onEscapePressed: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape key
            onEscapePressed?()
        } else {
            super.keyDown(with: event)
        }
    }
}

final class VideoPlayerHostView: NSView {
    let webView: WKWebView
    private var fullscreenWindow: FullscreenKeyWindow?
    private weak var previousMainWindow: NSWindow?
    private var keyEventMonitor: Any?
    private(set) var isFullscreen: Bool = false

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        if !isFullscreen && webView.superview === self {
            webView.frame = bounds
        }
    }

    func toggleFullscreen() {
        if isFullscreen {
            exitFullscreen()
        } else {
            enterFullscreen()
        }
    }

    func enterFullscreen() {
        guard !isFullscreen else { return }
        let sourceWindow = self.window ?? NSApp.keyWindow ?? NSApp.mainWindow
        guard let screen = sourceWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }

        isFullscreen = true
        previousMainWindow = sourceWindow

        let screenFrame = screen.frame
        let fsWindow = FullscreenKeyWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        fsWindow.level = .mainMenu + 1
        fsWindow.backgroundColor = .black
        fsWindow.isOpaque = true
        fsWindow.hasShadow = false
        fsWindow.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces]
        fsWindow.isReleasedWhenClosed = false
        fsWindow.onEscapePressed = { [weak self] in
            self?.exitFullscreen()
        }

        let contentView = NSView(frame: NSRect(origin: .zero, size: screenFrame.size))
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor.black.cgColor
        fsWindow.contentView = contentView

        webView.removeFromSuperview()
        webView.frame = contentView.bounds
        webView.autoresizingMask = [.width, .height]
        contentView.addSubview(webView)

        fsWindow.setFrame(screenFrame, display: true)
        fsWindow.makeKeyAndOrderFront(nil)
        fsWindow.makeFirstResponder(webView)
        fullscreenWindow = fsWindow

        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isFullscreen else { return event }
            if event.keyCode == 53 { // Escape key
                self.exitFullscreen()
                return nil
            }
            return event
        }

        webView.evaluateJavaScript("window.__setFullscreenState && window.__setFullscreenState(true);", completionHandler: nil)
    }

    func exitFullscreen() {
        guard isFullscreen else { return }
        isFullscreen = false

        if let monitor = keyEventMonitor {
            NSEvent.removeMonitor(monitor)
            keyEventMonitor = nil
        }

        webView.removeFromSuperview()
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
        needsLayout = true
        layoutSubtreeIfNeeded()

        if let fsWindow = fullscreenWindow {
            fsWindow.orderOut(nil)
            fsWindow.close()
            fullscreenWindow = nil
        }

        if let prev = previousMainWindow {
            prev.makeKeyAndOrderFront(nil)
        }

        webView.evaluateJavaScript("window.__setFullscreenState && window.__setFullscreenState(false);", completionHandler: nil)
    }
}

struct WebMediaContainerView: NSViewRepresentable {
    let mediaURL: URL
    let isVideo: Bool
    var mutedByDefault: Bool = AppSettings.shared.muteVideosByDefault

    func makeNSView(context: Context) -> VideoPlayerHostView {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = false
        config.userContentController.add(
            WeakScriptMessageHandler(delegate: context.coordinator),
            name: "videoPlayer"
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = AppSettings.shared.userAgent
        webView.setValue(false, forKey: "drawsBackground")

        let hostView = VideoPlayerHostView(webView: webView)
        context.coordinator.hostView = hostView

        loadHTML(into: webView, url: mediaURL, muted: mutedByDefault)
        return hostView
    }

    func updateNSView(_ hostView: VideoPlayerHostView, context: Context) {
        let webView = hostView.webView
        if context.coordinator.currentURL != mediaURL {
            context.coordinator.currentURL = mediaURL
            context.coordinator.mutedByDefault = mutedByDefault
            loadHTML(into: webView, url: mediaURL, muted: mutedByDefault)
        } else if context.coordinator.mutedByDefault != mutedByDefault {
            context.coordinator.mutedByDefault = mutedByDefault
            if isVideo {
                let js = """
                (function() {
                    const v = document.getElementById('post-video');
                    if (v) {
                        v.muted = \(mutedByDefault ? "true" : "false");
                    }
                })();
                """
                webView.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }

    static func dismantleNSView(_ hostView: VideoPlayerHostView, coordinator: Coordinator) {
        hostView.exitFullscreen()
        let webView = hostView.webView
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "videoPlayer")
        webView.evaluateJavaScript("document.querySelectorAll('video').forEach(v => { v.pause(); v.src = ''; });", completionHandler: nil)
        webView.loadHTMLString("", baseURL: nil)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(currentURL: mediaURL, mutedByDefault: mutedByDefault)
    }

    private func loadHTML(into webView: WKWebView, url: URL, muted: Bool) {
        let escapedURL = url.absoluteString
        let mutedAttr = muted ? "muted" : ""
        let mutedJSBool = muted ? "true" : "false"
        let elementHTML: String
        if isVideo {
            elementHTML = """
            <div id="video-wrapper">
                <video id="post-video" src="\(escapedURL)" controls autoplay loop playsinline \(mutedAttr)></video>
                <div id="glass-hud" class="glass-hud">
                    <button id="mute-btn" class="hud-btn" type="button" title="Toggle Mute (M)">
                        <span id="mute-icon"></span>
                        <span id="mute-label"></span>
                    </button>
                    <button id="fs-btn" class="hud-btn" type="button" title="Toggle Fullscreen (Double-click video or press Esc)">
                        <span id="fs-icon"></span>
                        <span id="fs-label">Fullscreen</span>
                    </button>
                </div>
            </div>
            <script>
            (function() {
                const video = document.getElementById('post-video');
                const hud = document.getElementById('glass-hud');
                const muteBtn = document.getElementById('mute-btn');
                const muteIcon = document.getElementById('mute-icon');
                const muteLabel = document.getElementById('mute-label');
                const fsBtn = document.getElementById('fs-btn');
                const fsIcon = document.getElementById('fs-icon');
                const fsLabel = document.getElementById('fs-label');

                let isFullscreen = false;
                let idleTimer = null;

                const shouldMuteInitially = \(mutedJSBool);
                video.defaultMuted = shouldMuteInitially;
                video.muted = shouldMuteInitially;

                const speakerMutedSVG = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"></polygon><line x1="23" y1="9" x2="17" y2="15"></line><line x1="17" y1="9" x2="23" y2="15"></line></svg>';
                const speakerUnmutedSVG = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"></polygon><path d="M15.54 8.46a5 5 0 0 1 0 7.07"></path><path d="M19.07 4.93a10 10 0 0 1 0 14.14"></path></svg>';
                const enterFsSVG = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="15 3 21 3 21 9"></polyline><polyline points="9 21 3 21 3 15"></polyline><line x1="21" y1="3" x2="14" y2="10"></line><line x1="3" y1="21" x2="10" y2="14"></line></svg>';
                const exitFsSVG = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 14 10 14 10 20"></polyline><polyline points="20 10 14 10 14 4"></polyline><line x1="14" y1="10" x2="21" y2="3"></line><line x1="3" y1="21" x2="10" y2="14"></line></svg>';

                function updateMuteUI() {
                    if (video.muted || video.volume === 0) {
                        muteIcon.innerHTML = speakerMutedSVG;
                        muteLabel.textContent = 'Muted';
                        muteBtn.classList.add('is-muted');
                    } else {
                        muteIcon.innerHTML = speakerUnmutedSVG;
                        muteLabel.textContent = 'Audio On';
                        muteBtn.classList.remove('is-muted');
                    }
                }

                function updateFullscreenUI() {
                    if (isFullscreen) {
                        fsIcon.innerHTML = exitFsSVG;
                        fsLabel.textContent = 'Exit Fullscreen';
                        fsBtn.classList.add('is-active');
                        document.body.classList.add('is-fullscreen');
                    } else {
                        fsIcon.innerHTML = enterFsSVG;
                        fsLabel.textContent = 'Fullscreen';
                        fsBtn.classList.remove('is-active');
                        document.body.classList.remove('is-fullscreen');
                        hud.classList.remove('hud-hidden');
                    }
                }

                window.__setFullscreenState = function(active) {
                    isFullscreen = !!active;
                    updateFullscreenUI();
                };

                function requestToggleFullscreen() {
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                        window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'toggleFullscreen' });
                    }
                }

                muteBtn.addEventListener('click', function(e) {
                    e.stopPropagation();
                    video.muted = !video.muted;
                    if (!video.muted && video.volume === 0) {
                        video.volume = 1.0;
                    }
                    updateMuteUI();
                });

                fsBtn.addEventListener('click', function(e) {
                    e.stopPropagation();
                    requestToggleFullscreen();
                });

                video.addEventListener('dblclick', function(e) {
                    e.preventDefault();
                    requestToggleFullscreen();
                });

                window.addEventListener('keydown', function(e) {
                    if (e.key === 'Escape' && isFullscreen) {
                        e.preventDefault();
                        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                            window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'exitFullscreen' });
                        }
                    } else if ((e.key === 'm' || e.key === 'M') && !e.metaKey && !e.ctrlKey && !e.altKey) {
                        video.muted = !video.muted;
                        updateMuteUI();
                    }
                });

                window.addEventListener('mousemove', function() {
                    hud.classList.remove('hud-hidden');
                    if (idleTimer) clearTimeout(idleTimer);
                    if (isFullscreen) {
                        idleTimer = setTimeout(function() {
                            hud.classList.add('hud-hidden');
                        }, 2400);
                    }
                });

                video.addEventListener('volumechange', updateMuteUI);
                video.addEventListener('loadedmetadata', function() {
                    video.muted = shouldMuteInitially;
                    updateMuteUI();
                });

                updateMuteUI();
                updateFullscreenUI();
            })();
            </script>
            """
        } else {
            elementHTML = """
            <img src="\(escapedURL)" style="width: 100vw; height: 100vh; object-fit: contain;" />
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
                overflow: hidden;
                font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
                user-select: none;
                -webkit-user-select: none;
            }
            body.is-fullscreen {
                background: #000000;
            }
            #video-wrapper {
                position: fixed;
                top: 0;
                left: 0;
                right: 0;
                bottom: 0;
                width: 100vw;
                height: 100vh;
                display: flex;
                align-items: center;
                justify-content: center;
                background: transparent;
            }
            body.is-fullscreen #video-wrapper {
                background: #000000;
            }
            video {
                width: 100vw !important;
                height: 100vh !important;
                max-width: 100vw !important;
                max-height: 100vh !important;
                object-fit: contain !important;
                outline: none;
            }
            .glass-hud {
                position: fixed;
                top: 14px;
                right: 14px;
                display: flex;
                align-items: center;
                gap: 8px;
                z-index: 9999;
                opacity: 0.94;
                transition: opacity 0.22s ease;
            }
            .glass-hud:hover {
                opacity: 1.0 !important;
            }
            .glass-hud.hud-hidden {
                opacity: 0.0;
            }
            .hud-btn {
                display: inline-flex;
                align-items: center;
                gap: 6px;
                padding: 7px 13px;
                border-radius: 999px;
                border: 1px solid rgba(255, 255, 255, 0.30);
                background: linear-gradient(135deg, rgba(20, 30, 48, 0.85), rgba(10, 16, 28, 0.90));
                backdrop-filter: blur(12px);
                -webkit-backdrop-filter: blur(12px);
                color: #ffffff;
                font-size: 12px;
                font-weight: 600;
                letter-spacing: 0.1px;
                cursor: pointer;
                box-shadow: 0 4px 14px rgba(0, 0, 0, 0.45);
                transition: transform 0.12s ease, border-color 0.15s ease, background 0.15s ease;
            }
            .hud-btn:hover {
                transform: scale(1.03);
                border-color: rgba(100, 210, 255, 0.70);
                background: linear-gradient(135deg, rgba(30, 46, 72, 0.92), rgba(16, 26, 44, 0.95));
            }
            .hud-btn:active {
                transform: scale(0.97);
            }
            .hud-btn.is-muted {
                border-color: rgba(255, 115, 135, 0.60);
                color: #ffd6dd;
            }
            .hud-btn.is-active {
                border-color: rgba(100, 210, 255, 0.80);
                background: linear-gradient(135deg, rgba(0, 160, 215, 0.60), rgba(20, 40, 70, 0.90));
            }
            .hud-btn span {
                display: inline-flex;
                align-items: center;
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

    final class Coordinator: NSObject, WKScriptMessageHandler {
        var currentURL: URL
        var mutedByDefault: Bool
        weak var hostView: VideoPlayerHostView?

        init(currentURL: URL, mutedByDefault: Bool) {
            self.currentURL = currentURL
            self.mutedByDefault = mutedByDefault
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let action = body["action"] as? String else { return }
            DispatchQueue.main.async { [weak self] in
                guard let hostView = self?.hostView else { return }
                if action == "toggleFullscreen" {
                    hostView.toggleFullscreen()
                } else if action == "exitFullscreen" {
                    hostView.exitFullscreen()
                }
            }
        }
    }
}

struct PostMediaViewer: View {
    let post: E621Post
    @Binding var useOriginalResolution: Bool
    @ObservedObject private var settings = AppSettings.shared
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
                    WebMediaContainerView(
                        mediaURL: videoURL,
                        isVideo: true,
                        mutedByDefault: settings.muteVideosByDefault
                    )
                    .id(videoURL)
                } else {
                    ContentUnavailableView("Video Unavailable", systemImage: "video.slash")
                }
            } else if post.isAnimatedGif {
                if let gifURL = post.resolvedFileURL {
                    WebMediaContainerView(
                        mediaURL: gifURL,
                        isVideo: false,
                        mutedByDefault: settings.muteVideosByDefault
                    )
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
