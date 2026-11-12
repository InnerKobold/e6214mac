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

/// Transparent click-catcher view that accepts the very first mouse click in both normal and borderless fullscreen windows.
private final class FirstMouseClickCatcherView: NSView {
    var onClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

@MainActor
final class FullscreenStaticImageWindowManager {
    static let shared = FullscreenStaticImageWindowManager()

    private var fullscreenWindow: FullscreenKeyWindow?
    private weak var previousMainWindow: NSWindow?
    private var keyEventMonitor: Any?

    var isShowingFullscreen: Bool {
        fullscreenWindow != nil
    }

    func toggle(url: URL?) {
        if isShowingFullscreen {
            dismiss()
        } else {
            present(url: url)
        }
    }

    func present(url: URL?) {
        guard let url else { return }
        if isShowingFullscreen {
            dismiss()
        }

        let sourceWindow = NSApp.keyWindow ?? NSApp.mainWindow
        guard let screen = sourceWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        previousMainWindow = sourceWindow

        let screenFrame = screen.frame
        let fsWindow = FullscreenKeyWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        fsWindow.level = .statusBar + 1
        fsWindow.backgroundColor = .black
        fsWindow.isOpaque = true
        fsWindow.hasShadow = false
        fsWindow.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces]
        fsWindow.isReleasedWhenClosed = false
        fsWindow.onEscapePressed = { [weak self] in
            self?.dismiss()
        }

        let containerView = NSView(frame: NSRect(origin: .zero, size: screenFrame.size))
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = NSColor.black.cgColor

        let hostedImage = NSHostingView(
            rootView: ZStack {
                Color.black.ignoresSafeArea()
                RemoteImageView(url: url, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        )
        hostedImage.frame = containerView.bounds
        hostedImage.autoresizingMask = [.width, .height]
        containerView.addSubview(hostedImage)

        let clickCatcher = FirstMouseClickCatcherView(frame: containerView.bounds)
        clickCatcher.autoresizingMask = [.width, .height]
        clickCatcher.onClick = { [weak self] in
            self?.dismiss()
        }
        containerView.addSubview(clickCatcher)

        fsWindow.contentView = containerView
        fsWindow.setFrame(screenFrame, display: true)
        fsWindow.makeKeyAndOrderFront(nil)
        fullscreenWindow = fsWindow

        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isShowingFullscreen else { return event }
            if event.keyCode == 53 { // Escape key
                self.dismiss()
                return nil
            }
            return event
        }
    }

    func dismiss() {
        if let monitor = keyEventMonitor {
            NSEvent.removeMonitor(monitor)
            keyEventMonitor = nil
        }
        if let fsWindow = fullscreenWindow {
            fsWindow.orderOut(nil)
            fsWindow.close()
            fullscreenWindow = nil
        }
        if let prev = previousMainWindow {
            prev.makeKeyAndOrderFront(nil)
        }
    }
}

/// Native AppKit pill button that accepts the very first mouse click without requiring prior window/view focus.
private final class NativeHUDButtonView: NSView {
    private let iconView = NSImageView()
    private let titleField = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private(set) var isHovered = false
    var onPress: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?

    init(title: String, symbolName: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.masksToBounds = true
        layer?.borderWidth = 1.1

        iconView.imageScaling = .scaleProportionallyDown
        iconView.contentTintColor = .white

        titleField.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        titleField.textColor = .white
        titleField.lineBreakMode = .byClipping

        addSubview(iconView)
        addSubview(titleField)

        configure(title: title, symbolName: symbolName, accent: .cyan, isHighlighted: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        alphaValue = 1.0
        NSCursor.pointingHand.push()
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if !isHidden && alphaValue > 0.1 {
            alphaValue = 0.94
        }
        NSCursor.pop()
        onHoverChanged?(false)
    }

    func resetHoverState() {
        if isHovered {
            isHovered = false
            NSCursor.pop()
        }
    }

    override func mouseDown(with event: NSEvent) {
        alphaValue = 0.78
        onPress?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.alphaValue = self?.isHovered == true ? 1.0 : 0.94
        }
    }

    func configure(title: String, symbolName: String, accent: NSColor, isHighlighted: Bool) {
        titleField.stringValue = title
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)?.withSymbolConfiguration(config)
        iconView.contentTintColor = isHighlighted ? accent : .white

        if isHighlighted {
            layer?.backgroundColor = NSColor(calibratedRed: 0.08, green: 0.18, blue: 0.30, alpha: 0.92).cgColor
            layer?.borderColor = accent.withAlphaComponent(0.85).cgColor
        } else {
            layer?.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.11, blue: 0.19, alpha: 0.88).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        }

        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    var preferredSize: NSSize {
        titleField.sizeToFit()
        let textWidth = titleField.frame.width
        return NSSize(width: 12 + 15 + 6 + textWidth + 13, height: 30)
    }

    override func layout() {
        super.layout()
        titleField.sizeToFit()
        let iconSize: CGFloat = 15
        iconView.frame = NSRect(
            x: 12,
            y: (bounds.height - iconSize) / 2.0,
            width: iconSize,
            height: iconSize
        )
        let textHeight = titleField.frame.height
        titleField.frame = NSRect(
            x: iconView.frame.maxX + 6,
            y: (bounds.height - textHeight) / 2.0,
            width: titleField.frame.width,
            height: textHeight
        )
    }
}

final class VideoPlayerHostView: NSView {
    let webView: WKWebView
    private var fullscreenWindow: FullscreenKeyWindow?
    private weak var previousMainWindow: NSWindow?
    private var keyEventMonitor: Any?
    private var mouseActivityMonitor: Any?
    private var idleHideWorkItem: DispatchWorkItem?
    private var lastMouseScreenLocation: NSPoint = NSEvent.mouseLocation
    private(set) var isFullscreen: Bool = false
    private(set) var isMuted: Bool = true
    var isVideoMode: Bool = true {
        didSet {
            updateHUDVisibility()
        }
    }

    private let muteButton = NativeHUDButtonView(title: "Muted", symbolName: "speaker.slash.fill")
    private let fullscreenButton = NativeHUDButtonView(title: "Fullscreen", symbolName: "arrow.up.left.and.arrow.down.right")
    private let gifClickCatcher = FirstMouseClickCatcherView()

    init(webView: WKWebView, initiallyMuted: Bool, isVideo: Bool) {
        self.webView = webView
        self.isMuted = initiallyMuted
        self.isVideoMode = isVideo
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)

        gifClickCatcher.frame = bounds
        gifClickCatcher.autoresizingMask = [.width, .height]
        gifClickCatcher.onClick = { [weak self] in
            self?.toggleFullscreen()
        }
        addSubview(gifClickCatcher)

        muteButton.onPress = { [weak self] in
            self?.registerUserActivity()
            self?.toggleMuteFromNativeHUD()
        }
        fullscreenButton.onPress = { [weak self] in
            self?.registerUserActivity()
            self?.toggleFullscreen()
        }
        muteButton.onHoverChanged = { [weak self] _ in
            self?.registerUserActivity()
        }
        fullscreenButton.onHoverChanged = { [weak self] _ in
            self?.registerUserActivity()
        }

        addSubview(muteButton)
        addSubview(fullscreenButton)

        updateMuteButtonAppearance()
        updateFullscreenButtonAppearance()
        updateHUDVisibility()
        installMouseActivityMonitor()
    }

    deinit {
        idleHideWorkItem?.cancel()
        if let monitor = mouseActivityMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = keyEventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func layout() {
        super.layout()
        if !isFullscreen && webView.superview === self {
            webView.frame = bounds
            gifClickCatcher.frame = bounds
            layoutHUDButtons(in: self, isFullscreenLayout: false, screen: nil)
        }
    }

    private func layoutHUDButtons(in container: NSView, isFullscreenLayout: Bool, screen: NSScreen?) {
        guard isVideoMode else { return }
        let fsSize = fullscreenButton.preferredSize
        let muteSize = muteButton.preferredSize

        // In fullscreen, offset below the macOS menu bar / notch so the top-right hot zone never steals clicks
        let topMargin: CGFloat
        let rightMargin: CGFloat
        if isFullscreenLayout, let screen {
            let menuBarInset = max(screen.frame.maxY - screen.visibleFrame.maxY, 28)
            topMargin = menuBarInset + 14
            rightMargin = 22
        } else {
            topMargin = 12
            rightMargin = 12
        }

        let yPos = container.bounds.height - topMargin - fsSize.height
        fullscreenButton.frame = NSRect(
            x: container.bounds.width - rightMargin - fsSize.width,
            y: max(12, yPos),
            width: fsSize.width,
            height: fsSize.height
        )
        muteButton.frame = NSRect(
            x: fullscreenButton.frame.minX - 8 - muteSize.width,
            y: max(12, yPos),
            width: muteSize.width,
            height: muteSize.height
        )
    }

    private func updateHUDVisibility() {
        muteButton.isHidden = !isVideoMode
        fullscreenButton.isHidden = !isVideoMode
        gifClickCatcher.isHidden = isVideoMode
    }

    private func installMouseActivityMonitor() {
        guard mouseActivityMonitor == nil else { return }
        lastMouseScreenLocation = NSEvent.mouseLocation
        mouseActivityMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown, .scrollWheel]
        ) { [weak self] event in
            guard let self, self.isVideoMode else { return event }

            if event.type == .mouseMoved {
                let currentLoc = NSEvent.mouseLocation
                let dist = hypot(currentLoc.x - self.lastMouseScreenLocation.x, currentLoc.y - self.lastMouseScreenLocation.y)
                guard dist >= 1.5 else { return event }
                self.lastMouseScreenLocation = currentLoc
            } else {
                self.lastMouseScreenLocation = NSEvent.mouseLocation
            }

            if self.isFullscreen {
                self.registerUserActivity()
            } else if let win = self.window, event.window === win {
                let pt = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(pt) {
                    self.registerUserActivity()
                }
            }
            return event
        }
    }

    func registerUserActivity() {
        guard isVideoMode else { return }
        idleHideWorkItem?.cancel()

        muteButton.isHidden = false
        fullscreenButton.isHidden = false
        muteButton.alphaValue = muteButton.isHovered ? 1.0 : 0.94
        fullscreenButton.alphaValue = fullscreenButton.isHovered ? 1.0 : 0.94

        webView.evaluateJavaScript("window.__setControlsVisible && window.__setControlsVisible(true);", completionHandler: nil)

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isVideoMode else { return }
            self.muteButton.resetHoverState()
            self.fullscreenButton.resetHoverState()
            self.muteButton.alphaValue = 0.0
            self.fullscreenButton.alphaValue = 0.0
            self.muteButton.isHidden = true
            self.fullscreenButton.isHidden = true
            self.webView.evaluateJavaScript("window.__setControlsVisible && window.__setControlsVisible(false);", completionHandler: nil)
        }
        idleHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    func cleanupMonitors() {
        idleHideWorkItem?.cancel()
        idleHideWorkItem = nil
        if let monitor = mouseActivityMonitor {
            NSEvent.removeMonitor(monitor)
            mouseActivityMonitor = nil
        }
        if let monitor = keyEventMonitor {
            NSEvent.removeMonitor(monitor)
            keyEventMonitor = nil
        }
    }

    func setMutedState(_ muted: Bool, syncToWebView: Bool) {
        isMuted = muted
        updateMuteButtonAppearance()
        if syncToWebView && isVideoMode {
            let js = """
            (function() {
                const v = document.getElementById('post-video');
                if (v) {
                    v.muted = \(muted ? "true" : "false");
                    if (!v.muted && v.volume === 0) { v.volume = 1.0; }
                }
            })();
            """
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func toggleMuteFromNativeHUD() {
        setMutedState(!isMuted, syncToWebView: true)
    }

    private func updateMuteButtonAppearance() {
        if isMuted {
            muteButton.configure(
                title: "Muted",
                symbolName: "speaker.slash.fill",
                accent: .systemPink,
                isHighlighted: true
            )
        } else {
            muteButton.configure(
                title: "Audio On",
                symbolName: "speaker.wave.2.fill",
                accent: .systemCyan,
                isHighlighted: false
            )
        }
        if isFullscreen, let contentView = fullscreenWindow?.contentView {
            layoutHUDButtons(in: contentView, isFullscreenLayout: true, screen: fullscreenWindow?.screen)
        } else {
            layoutHUDButtons(in: self, isFullscreenLayout: false, screen: nil)
        }
    }

    private func updateFullscreenButtonAppearance() {
        if isFullscreen {
            fullscreenButton.configure(
                title: "Exit Fullscreen (Esc)",
                symbolName: "arrow.down.right.and.arrow.up.left",
                accent: .systemCyan,
                isHighlighted: true
            )
        } else {
            fullscreenButton.configure(
                title: "Fullscreen",
                symbolName: "arrow.up.left.and.arrow.down.right",
                accent: .systemCyan,
                isHighlighted: false
            )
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
        muteButton.resetHoverState()
        fullscreenButton.resetHoverState()
        updateFullscreenButtonAppearance()

        let screenFrame = screen.frame
        let fsWindow = FullscreenKeyWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        fsWindow.level = .statusBar + 1
        fsWindow.backgroundColor = .black
        fsWindow.isOpaque = true
        fsWindow.hasShadow = false
        fsWindow.acceptsMouseMovedEvents = true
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
        gifClickCatcher.removeFromSuperview()
        muteButton.removeFromSuperview()
        fullscreenButton.removeFromSuperview()

        webView.frame = contentView.bounds
        webView.autoresizingMask = [.width, .height]
        gifClickCatcher.frame = contentView.bounds
        gifClickCatcher.autoresizingMask = [.width, .height]
        contentView.addSubview(webView)
        contentView.addSubview(gifClickCatcher)
        contentView.addSubview(muteButton)
        contentView.addSubview(fullscreenButton)

        layoutHUDButtons(in: contentView, isFullscreenLayout: true, screen: screen)

        fsWindow.setFrame(screenFrame, display: true)
        fsWindow.makeKeyAndOrderFront(nil)
        fullscreenWindow = fsWindow

        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isFullscreen else { return event }
            if event.keyCode == 53 { // Escape key
                self.exitFullscreen()
                return nil
            }
            return event
        }

        webView.evaluateJavaScript("document.body.classList.add('is-fullscreen');", completionHandler: nil)
        registerUserActivity()
    }

    func exitFullscreen() {
        guard isFullscreen else { return }
        isFullscreen = false
        muteButton.resetHoverState()
        fullscreenButton.resetHoverState()
        updateFullscreenButtonAppearance()

        if let monitor = keyEventMonitor {
            NSEvent.removeMonitor(monitor)
            keyEventMonitor = nil
        }

        webView.removeFromSuperview()
        gifClickCatcher.removeFromSuperview()
        muteButton.removeFromSuperview()
        fullscreenButton.removeFromSuperview()

        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        gifClickCatcher.frame = bounds
        gifClickCatcher.autoresizingMask = [.width, .height]
        addSubview(webView)
        addSubview(gifClickCatcher)
        addSubview(muteButton)
        addSubview(fullscreenButton)

        layoutHUDButtons(in: self, isFullscreenLayout: false, screen: nil)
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

        webView.evaluateJavaScript("document.body.classList.remove('is-fullscreen');", completionHandler: nil)
        registerUserActivity()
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

        let hostView = VideoPlayerHostView(
            webView: webView,
            initiallyMuted: mutedByDefault,
            isVideo: isVideo
        )
        context.coordinator.hostView = hostView

        loadHTML(into: webView, url: mediaURL, muted: mutedByDefault)
        return hostView
    }

    func updateNSView(_ hostView: VideoPlayerHostView, context: Context) {
        let webView = hostView.webView
        hostView.isVideoMode = isVideo
        if context.coordinator.currentURL != mediaURL {
            context.coordinator.currentURL = mediaURL
            context.coordinator.mutedByDefault = mutedByDefault
            hostView.setMutedState(mutedByDefault, syncToWebView: false)
            loadHTML(into: webView, url: mediaURL, muted: mutedByDefault)
        } else if context.coordinator.mutedByDefault != mutedByDefault {
            context.coordinator.mutedByDefault = mutedByDefault
            hostView.setMutedState(mutedByDefault, syncToWebView: true)
        }
    }

    static func dismantleNSView(_ hostView: VideoPlayerHostView, coordinator: Coordinator) {
        hostView.exitFullscreen()
        hostView.cleanupMonitors()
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
            </div>
            <script>
            (function() {
                const video = document.getElementById('post-video');
                const shouldMuteInitially = \(mutedJSBool);
                video.defaultMuted = shouldMuteInitially;
                video.muted = shouldMuteInitially;

                window.__setControlsVisible = function(visible) {
                    if (!visible && !video.paused) {
                        video.controls = false;
                        document.body.style.cursor = 'none';
                        video.style.cursor = 'none';
                    } else {
                        if (!video.controls) {
                            video.controls = true;
                        }
                        document.body.style.cursor = 'default';
                        video.style.cursor = 'default';
                    }
                };

                function notifyMuteState() {
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                        window.webkit.messageHandlers.videoPlayer.postMessage({
                            action: 'muteChanged',
                            muted: (video.muted || video.volume === 0)
                        });
                    }
                }

                let lastMouseX = -1;
                let lastMouseY = -1;

                window.addEventListener('mousemove', function(e) {
                    if (lastMouseX >= 0 && Math.abs(e.screenX - lastMouseX) < 2 && Math.abs(e.screenY - lastMouseY) < 2) {
                        return;
                    }
                    lastMouseX = e.screenX;
                    lastMouseY = e.screenY;
                    window.__setControlsVisible(true);
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                        window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'userActivity' });
                    }
                });

                window.addEventListener('mousedown', function() {
                    window.__setControlsVisible(true);
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                        window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'userActivity' });
                    }
                });

                video.addEventListener('pause', function() {
                    window.__setControlsVisible(true);
                });

                video.addEventListener('play', function() {
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                        window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'userActivity' });
                    }
                });

                video.addEventListener('dblclick', function(e) {
                    e.preventDefault();
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                        window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'toggleFullscreen' });
                    }
                });

                video.addEventListener('volumechange', notifyMuteState);
                video.addEventListener('loadedmetadata', function() {
                    video.muted = shouldMuteInitially;
                    notifyMuteState();
                });

                window.addEventListener('keydown', function(e) {
                    if (e.key === 'Escape') {
                        e.preventDefault();
                        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.videoPlayer) {
                            window.webkit.messageHandlers.videoPlayer.postMessage({ action: 'exitFullscreen' });
                        }
                    }
                });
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
                } else if action == "userActivity" {
                    hostView.registerUserActivity()
                } else if action == "muteChanged", let muted = body["muted"] as? Bool {
                    hostView.setMutedState(muted, syncToWebView: false)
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
                            .contentShape(Rectangle())
                            .onTapGesture {
                                FullscreenStaticImageWindowManager.shared.toggle(url: activeImageURL)
                            }
                    }
                }
                .help("Click image to toggle fullscreen")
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
