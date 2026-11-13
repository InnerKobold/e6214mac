import SwiftUI
import AppKit
import WebKit
import QuartzCore

// MARK: - Native AppKit Hover Tracker for Post Thumbnails

final class ThumbnailHoverTrackingNSView: NSView {
    var post: E621Post
    var onHoverStateChanged: ((Bool, NSView) -> Void)?
    private var trackingArea: NSTrackingArea?
    private var lastMouseScreenPoint: NSPoint = NSEvent.mouseLocation

    init(post: E621Post) {
        self.post = post
        super.init(frame: .zero)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        lastMouseScreenPoint = NSEvent.mouseLocation
        onHoverStateChanged?(true, self)
    }

    override func mouseMoved(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        if hypot(current.x - lastMouseScreenPoint.x, current.y - lastMouseScreenPoint.y) >= 1.5 {
            lastMouseScreenPoint = current
            onHoverStateChanged?(true, self)
        }
    }

    override func mouseExited(with event: NSEvent) {
        onHoverStateChanged?(false, self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            onHoverStateChanged?(false, self)
        }
    }
}

struct ThumbnailHoverTrackerRepresentable: NSViewRepresentable {
    let post: E621Post

    func makeNSView(context: Context) -> ThumbnailHoverTrackingNSView {
        let view = ThumbnailHoverTrackingNSView(post: post)
        view.onHoverStateChanged = { isHovering, nsView in
            Task { @MainActor in
                if isHovering {
                    PostQuickLookManager.shared.setHoveredPost(view.post, sourceView: nsView)
                } else {
                    PostQuickLookManager.shared.clearHoveredPost(postId: view.post.id)
                }
            }
        }
        return view
    }

    func updateNSView(_ nsView: ThumbnailHoverTrackingNSView, context: Context) {
        nsView.post = post
        if PostQuickLookManager.shared.hoveredPost?.id == post.id {
            PostQuickLookManager.shared.updateHoveredPostModel(post)
        }
    }

    static func dismantleNSView(_ nsView: ThumbnailHoverTrackingNSView, coordinator: ()) {
        let id = nsView.post.id
        Task { @MainActor in
            PostQuickLookManager.shared.clearHoveredPost(postId: id)
        }
    }
}

// MARK: - Quick Look Window & Manager

private final class QuickLookPanelWindow: NSWindow {
    var onDismissRequested: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onDismissRequested?()
    }
}

@MainActor
final class PostQuickLookManager: ObservableObject {
    static let shared = PostQuickLookManager()

    @Published private(set) var hoveredPost: E621Post?
    @Published private(set) var activePost: E621Post?
    @Published var useOriginalResolution: Bool = false

    weak var browserViewModel: BrowserViewModel?

    private weak var hoveredSourceView: NSView?
    private weak var activeSourceView: NSView?
    private var initialSourceScreenRect: NSRect = .zero

    private var quickLookWindow: QuickLookPanelWindow?
    private weak var previousKeyWindow: NSWindow?
    private var backdropView: NSView?
    private var cardContainerView: NSView?
    private var hostingView: NSHostingView<AnyView>?

    private var keyEventMonitor: Any?
    private var isClosing: Bool = false
    private var lastHoverActivityTime: TimeInterval = 0
    private var lastTextTypingTime: TimeInterval = 0

    var isShowingQuickLook: Bool {
        quickLookWindow != nil && activePost != nil
    }

    private init() {
        installKeyboardMonitorIfNeeded()
    }

    func setHoveredPost(_ post: E621Post, sourceView: NSView?) {
        guard !isShowingQuickLook else { return }
        hoveredPost = post
        if let sourceView {
            hoveredSourceView = sourceView
        }
        lastHoverActivityTime = ProcessInfo.processInfo.systemUptime
    }

    func updateHoveredPostModel(_ post: E621Post) {
        if hoveredPost?.id == post.id {
            hoveredPost = post
        }
        if activePost?.id == post.id {
            activePost = post
        }
    }

    func clearHoveredPost(postId: Int) {
        guard !isShowingQuickLook else { return }
        if hoveredPost?.id == postId {
            hoveredPost = nil
            hoveredSourceView = nil
        }
    }

    func toggleQuickLookForHoveredPost() {
        if isShowingQuickLook {
            dismissQuickLook(animated: true)
        } else if let post = hoveredPost {
            presentQuickLook(for: post, sourceView: hoveredSourceView)
        }
    }

    func presentQuickLook(for post: E621Post, sourceView: NSView? = nil) {
        if isShowingQuickLook {
            dismissImmediately()
        }

        isClosing = false
        activePost = post
        useOriginalResolution = !AppSettings.shared.useSampleForViewing
        activeSourceView = sourceView ?? hoveredSourceView

        let sourceWin = activeSourceView?.window ?? NSApp.keyWindow ?? NSApp.mainWindow
        guard let screen = sourceWin?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        previousKeyWindow = sourceWin

        let screenFrame = screen.frame
        let startScreenRect: NSRect
        if let sv = activeSourceView, let win = sv.window {
            let rectInWin = sv.convert(sv.bounds, to: nil)
            startScreenRect = win.convertToScreen(rectInWin)
        } else {
            startScreenRect = NSRect(
                x: screenFrame.midX - 160,
                y: screenFrame.midY - 160,
                width: 320,
                height: 320
            )
        }
        initialSourceScreenRect = startScreenRect

        let startFrameInWindow = NSRect(
            x: startScreenRect.minX - screenFrame.minX,
            y: startScreenRect.minY - screenFrame.minY,
            width: max(startScreenRect.width, 48),
            height: max(startScreenRect.height, 48)
        )

        let targetFrameInWindow = calculateTargetQuickLookRect(for: post, in: screen)

        let qlWindow = QuickLookPanelWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        qlWindow.level = .floating
        qlWindow.backgroundColor = .clear
        qlWindow.isOpaque = false
        qlWindow.hasShadow = false
        qlWindow.acceptsMouseMovedEvents = true
        qlWindow.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces]
        qlWindow.isReleasedWhenClosed = false
        qlWindow.onDismissRequested = { [weak self] in
            self?.dismissQuickLook(animated: true)
        }

        let rootView = NSView(frame: NSRect(origin: .zero, size: screenFrame.size))
        rootView.wantsLayer = true
        rootView.layer?.backgroundColor = NSColor.clear.cgColor

        let backdrop = QuickLookBackdropClickView(frame: rootView.bounds)
        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.76).cgColor
        backdrop.alphaValue = 0.0
        backdrop.autoresizingMask = [.width, .height]
        backdrop.onBackdropClick = { [weak self] in
            self?.dismissQuickLook(animated: true)
        }
        rootView.addSubview(backdrop)
        self.backdropView = backdrop

        let cardContainer = NSView(frame: startFrameInWindow)
        cardContainer.wantsLayer = true
        cardContainer.layer?.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.14, alpha: 0.96).cgColor
        cardContainer.layer?.cornerRadius = 20
        cardContainer.layer?.masksToBounds = true
        cardContainer.layer?.borderWidth = 1.2
        cardContainer.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
        cardContainer.alphaValue = 0.25

        let contentSwiftUIView = AnyView(
            PostQuickLookContentView(manager: self)
        )
        let hosting = NSHostingView(rootView: contentSwiftUIView)
        hosting.frame = cardContainer.bounds
        hosting.autoresizingMask = [.width, .height]
        cardContainer.addSubview(hosting)

        rootView.addSubview(cardContainer)
        self.cardContainerView = cardContainer
        self.hostingView = hosting

        qlWindow.contentView = rootView
        qlWindow.setFrame(screenFrame, display: true)
        qlWindow.makeKeyAndOrderFront(nil)
        self.quickLookWindow = qlWindow

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.24
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 0.88, 0.24, 1.0)
            context.allowsImplicitAnimation = true
            backdrop.animator().alphaValue = 1.0
            cardContainer.animator().frame = targetFrameInWindow
            cardContainer.animator().alphaValue = 1.0
        }
    }

    func dismissQuickLook(animated: Bool = true) {
        guard let qlWindow = quickLookWindow, !isClosing else { return }
        isClosing = true

        guard animated else {
            dismissImmediately()
            return
        }

        let screenFrame = qlWindow.frame
        let destinationScreenRect: NSRect
        if let sv = activeSourceView, let win = sv.window {
            let rectInWin = sv.convert(sv.bounds, to: nil)
            destinationScreenRect = win.convertToScreen(rectInWin)
        } else {
            destinationScreenRect = initialSourceScreenRect
        }

        let targetFrameInWindow = NSRect(
            x: destinationScreenRect.minX - screenFrame.minX,
            y: destinationScreenRect.minY - screenFrame.minY,
            width: max(destinationScreenRect.width, 48),
            height: max(destinationScreenRect.height, 48)
        )

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.20
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1.0)
            context.allowsImplicitAnimation = true
            self.backdropView?.animator().alphaValue = 0.0
            self.cardContainerView?.animator().frame = targetFrameInWindow
            self.cardContainerView?.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.dismissImmediately()
            }
        })
    }

    func dismissImmediately() {
        let lastPost = activePost
        let lastSourceView = activeSourceView
        isClosing = false
        activePost = nil
        hostingView?.removeFromSuperview()
        hostingView = nil
        cardContainerView = nil
        backdropView = nil
        if let qlWindow = quickLookWindow {
            qlWindow.orderOut(nil)
            qlWindow.close()
            quickLookWindow = nil
        }
        if let prev = previousKeyWindow {
            prev.makeKeyAndOrderFront(nil)
        }
        // Restore hovered post if the cursor is still resting over the same thumbnail card
        if let lastPost, let sv = lastSourceView, let win = sv.window {
            let ptInWin = win.convertPoint(fromScreen: NSEvent.mouseLocation)
            let ptInView = sv.convert(ptInWin, from: nil)
            if sv.bounds.insetBy(dx: -8, dy: -8).contains(ptInView) {
                hoveredPost = lastPost
                hoveredSourceView = sv
                lastHoverActivityTime = ProcessInfo.processInfo.systemUptime
            }
        }
    }

    private func calculateTargetQuickLookRect(for post: E621Post, in screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let screenFrame = screen.frame

        let maxPanelWidth = min(visible.width * 0.86, 1380)
        let maxPanelHeight = min(visible.height * 0.88, 980)
        let chromeVerticalPadding: CGFloat = 104 // Header + Footer height

        let mediaW = CGFloat(max(post.file.width, 400))
        let mediaH = CGFloat(max(post.file.height, 400))
        let aspect = mediaW / mediaH

        let maxMediaWidth = maxPanelWidth - 24
        let maxMediaHeight = maxPanelHeight - chromeVerticalPadding

        var fittedMediaWidth = maxMediaHeight * aspect
        var fittedMediaHeight = maxMediaHeight
        if fittedMediaWidth > maxMediaWidth {
            fittedMediaWidth = maxMediaWidth
            fittedMediaHeight = maxMediaWidth / max(aspect, 0.1)
        }

        let panelWidth = max(min(fittedMediaWidth + 24, maxPanelWidth), 560)
        let panelHeight = max(min(fittedMediaHeight + chromeVerticalPadding, maxPanelHeight), 460)

        let originX = (visible.minX - screenFrame.minX) + (visible.width - panelWidth) / 2.0
        let originY = (visible.minY - screenFrame.minY) + (visible.height - panelHeight) / 2.0

        return NSRect(x: originX, y: originY, width: panelWidth, height: panelHeight)
    }

    private func isMouseCurrentlyInsideHoveredView() -> Bool {
        guard let sv = hoveredSourceView, let win = sv.window else {
            return hoveredPost != nil
        }
        let mouseScreen = NSEvent.mouseLocation
        let ptInWin = win.convertPoint(fromScreen: mouseScreen)
        let ptInView = sv.convert(ptInWin, from: nil)
        return sv.bounds.insetBy(dx: -8, dy: -8).contains(ptInView)
    }

    private func installKeyboardMonitorIfNeeded() {
        guard keyEventMonitor == nil else { return }
        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            // Avoid interfering while full-screen static image or video window is active
            if FullscreenStaticImageWindowManager.shared.isShowingFullscreen {
                return event
            }

            let modifiers = event.modifierFlags.intersection([.command, .option, .control])

            // When Quick Look is currently open:
            if self.isShowingQuickLook {
                if event.keyCode == 49 && modifiers.isEmpty { // Spacebar closes Quick Look
                    if !event.isARepeat {
                        self.dismissQuickLook(animated: true)
                    }
                    return nil
                }
                if event.keyCode == 53 { // Escape closes Quick Look
                    self.dismissQuickLook(animated: true)
                    return nil
                }
                if event.charactersIgnoringModifiers?.lowercased() == "f" && modifiers.isEmpty {
                    if !event.isARepeat, let post = self.activePost {
                        self.browserViewModel?.toggleFavorite(for: post)
                    }
                    return nil
                }
                return event
            }

            // Track typing in text fields so Space inside an actively-typed search box still inserts a space
            if let firstResponder = NSApp.keyWindow?.firstResponder,
               firstResponder is NSTextView || firstResponder is NSText {
                if event.keyCode != 49 {
                    self.lastTextTypingTime = ProcessInfo.processInfo.systemUptime
                    return event
                } else {
                    // Spacebar pressed while a text field is firstResponder:
                    // If the user is NOT hovering over a post card, or if they typed in the text field more recently than hovering a post card, let the text field handle Space!
                    if self.hoveredPost == nil || !self.isMouseCurrentlyInsideHoveredView() || self.lastTextTypingTime > self.lastHoverActivityTime {
                        return event
                    }
                }
            }

            // Spacebar pressed while hovering over a post thumbnail
            if event.keyCode == 49 && modifiers.isEmpty {
                if let post = self.hoveredPost, self.isMouseCurrentlyInsideHoveredView() {
                    if !event.isARepeat {
                        self.presentQuickLook(for: post, sourceView: self.hoveredSourceView)
                    }
                    return nil
                }
            }

            return event
        }
    }
}

private final class QuickLookBackdropClickView: NSView {
    var onBackdropClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        onBackdropClick?()
    }
}

// MARK: - Quick Look SwiftUI Content View

struct PostQuickLookContentView: View {
    @ObservedObject var manager: PostQuickLookManager
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        if let post = manager.activePost {
            VStack(spacing: 0) {
                quickLookHeader(for: post)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.45))

                Divider().opacity(0.3)

                quickLookMediaStage(for: post)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().opacity(0.3)

                quickLookFooter(for: post)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.45))
            }
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.09, blue: 0.16),
                        Color(red: 0.04, green: 0.06, blue: 0.11)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    private func quickLookHeader(for post: E621Post) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "eye.fill")
                .foregroundStyle(.cyan)

            Text("Post #\(post.id)")
                .font(.headline.bold().monospacedDigit())
                .foregroundStyle(.white)

            Text("by \(post.artistSummary)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(post.ratingDisplay)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(post.ratingColor.opacity(0.85), in: Capsule())

            Text("\(post.dimensionsText) • \(post.fileExtension.uppercased()) (\(post.formattedFileSize))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer()

            Text("Space or Esc to close")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.08), in: Capsule())

            Button {
                manager.dismissQuickLook(animated: true)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Close Quick Look (Space / Esc)")
        }
    }

    @ViewBuilder
    private func quickLookMediaStage(for post: E621Post) -> some View {
        ZStack {
            Color.black.opacity(0.35)

            if post.isVideo {
                if let videoURL = (manager.useOriginalResolution ? post.resolvedFileURL : (post.mp4VideoURL ?? post.resolvedFileURL)) {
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
                    AnimatedGifThumbnailView(
                        gifURL: gifURL,
                        previewURL: post.resolvedPreviewURL,
                        contentMode: .fit
                    )
                    .padding(8)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        manager.dismissQuickLook(animated: true)
                    }
                } else {
                    ContentUnavailableView("GIF Unavailable", systemImage: "photo.badge.exclamationmark")
                }
            } else {
                let targetURL = manager.useOriginalResolution
                    ? (post.resolvedFileURL ?? post.resolvedSampleURL)
                    : (post.resolvedSampleURL ?? post.resolvedFileURL)
                QuickLookProgressiveImageView(
                    previewURL: post.resolvedPreviewURL,
                    fullURL: targetURL
                )
                .padding(8)
                .contentShape(Rectangle())
                .onTapGesture {
                    manager.dismissQuickLook(animated: true)
                }
            }
        }
    }

    private func quickLookFooter(for post: E621Post) -> some View {
        let currentPost = manager.browserViewModel?.posts.first(where: { $0.id == post.id }) ?? post
        return HStack(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Image(systemName: currentPost.score.total >= 0 ? "arrow.up" : "arrow.down")
                        .font(.caption.bold())
                        .foregroundStyle(currentPost.score.total >= 0 ? .green : .red)
                    Text("\(currentPost.score.total)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }

                HStack(spacing: 4) {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(currentPost.isFavorited ? .pink : .secondary)
                    Text("\(currentPost.favCount)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .liquidGlassCapsule(isActive: false)

            if let vm = manager.browserViewModel {
                Button {
                    vm.toggleFavorite(for: currentPost)
                } label: {
                    Label(
                        currentPost.isFavorited ? "Favorited" : "Favorite (F)",
                        systemImage: currentPost.isFavorited ? "heart.fill" : "heart"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: currentPost.isFavorited ? .pink : .cyan, isProminent: true))

                Button {
                    vm.downloadPost(currentPost, promptForLocation: false)
                } label: {
                    Label("Quick Save", systemImage: "arrow.down.circle.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .blue))

                Button {
                    vm.selectedPost = currentPost
                    manager.dismissQuickLook(animated: true)
                } label: {
                    Label("Select in Inspector", systemImage: "sidebar.right")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(tint: .purple))
            }

            Spacer()

            if !post.isAnimatedGif && !post.isFlash {
                Toggle(isOn: $manager.useOriginalResolution) {
                    Text(manager.useOriginalResolution ? "Original (\(post.dimensionsText))" : "Sample")
                        .font(.caption.weight(.medium))
                }
                .toggleStyle(.button)
                .controlSize(.small)
            }
        }
    }
}

/// Displays the already-cached thumbnail/preview immediately while loading the high-resolution sample/original image.
private struct QuickLookProgressiveImageView: View {
    let previewURL: URL?
    let fullURL: URL?

    @StateObject private var fullLoader = RemoteImageLoader()

    var body: some View {
        ZStack {
            if let highResImage = fullLoader.nsImage {
                Image(nsImage: highResImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                RemoteImageView(url: previewURL, contentMode: .fit)
                if fullLoader.isLoading {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            ProgressView()
                                .controlSize(.small)
                                .padding(8)
                                .background(Color.black.opacity(0.6), in: Circle())
                                .padding(12)
                        }
                    }
                }
            }
        }
        .task(id: fullURL) {
            await fullLoader.load(url: fullURL)
        }
    }
}
