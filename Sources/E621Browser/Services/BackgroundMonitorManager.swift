import Foundation
import AppKit
import SwiftUI
import Combine

/// Window delegate proxy that intercepts window close (red X button or ⌘W) so the window hides (`orderOut`)
/// instead of letting SwiftUI tear down the `WindowGroup` scene while running in the background.
@MainActor
private final class MainWindowCloseInterceptorDelegate: NSObject, NSWindowDelegate {
    weak var originalDelegate: NSWindowDelegate?

    init(originalDelegate: NSWindowDelegate?) {
        self.originalDelegate = originalDelegate
        super.init()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if AppSettings.shared.showMenuBarItem || AppSettings.shared.enableBackgroundMonitoring {
            sender.orderOut(nil)
            return false
        }
        return originalDelegate?.windowShouldClose?(sender) ?? true
    }

    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) {
            return true
        }
        return originalDelegate?.responds(to: aSelector) ?? false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let orig = originalDelegate, orig.responds(to: aSelector) {
            return orig
        }
        return super.forwardingTarget(for: aSelector)
    }
}

/// Embedded inside `MainBrowserView` so the main `NSWindow` is registered as soon as it mounts.
struct MainWindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> MainWindowTrackingNSView {
        MainWindowTrackingNSView()
    }

    func updateNSView(_ nsView: MainWindowTrackingNSView, context: Context) {
        if let window = nsView.window {
            BackgroundMonitorManager.shared.registerMainWindow(window)
        }
    }
}

final class MainWindowTrackingNSView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window = self.window {
            Task { @MainActor in
                BackgroundMonitorManager.shared.registerMainWindow(window)
            }
        }
    }
}

@MainActor
final class BackgroundMonitorManager: NSObject, ObservableObject, NSMenuDelegate {
    static let shared = BackgroundMonitorManager()

    @Published private(set) var isBackgroundChecking: Bool = false
    @Published private(set) var lastBackgroundCheckDate: Date? = nil
    @Published private(set) var newTagPostsBadgeCount: Int = 0
    @Published private(set) var newPoolPagesBadgeCount: Int = 0

    var totalBadgeCount: Int {
        newTagPostsBadgeCount + newPoolPagesBadgeCount
    }

    weak var browserViewModel: BrowserViewModel?
    private(set) var mainWindow: NSWindow?
    private var windowDelegateProxy: MainWindowCloseInterceptorDelegate?

    private var statusItem: NSStatusItem?
    private let statusMenu = NSMenu()

    private var backgroundTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var isSystemSleeping: Bool = false

    private override init() {
        super.init()
        statusMenu.delegate = self
        setupSubscriptions()
        setupWorkspaceSleepWakeNotifications()
        updateStatusItemVisibility()
        rescheduleTimer()
    }

    func configure(browserVM: BrowserViewModel) {
        self.browserViewModel = browserVM
        captureMainWindowIfNeeded()
        updateStatusItemVisibility()
        updateBadgeAndMenu()
        rescheduleTimer()
    }

    func registerMainWindow(_ window: NSWindow) {
        guard window.level == .normal && window.styleMask.contains(.titled) else { return }
        mainWindow = window
        installWindowCloseInterceptor(on: window)
    }

    func captureMainWindowIfNeeded() {
        if let existing = mainWindow {
            installWindowCloseInterceptor(on: existing)
            return
        }
        for window in NSApp.windows {
            if window.level == .normal && window.styleMask.contains(.titled) {
                mainWindow = window
                installWindowCloseInterceptor(on: window)
                break
            }
        }
    }

    private func installWindowCloseInterceptor(on window: NSWindow) {
        window.isReleasedWhenClosed = false
        if window.frameAutosaveName.isEmpty {
            window.setFrameAutosaveName("E621BrowserMainWindow")
        }
        if !(window.delegate is MainWindowCloseInterceptorDelegate) {
            let proxy = MainWindowCloseInterceptorDelegate(originalDelegate: window.delegate)
            windowDelegateProxy = proxy
            window.delegate = proxy
        }
        if let closeButton = window.standardWindowButton(.closeButton) {
            closeButton.target = self
            closeButton.action = #selector(handleMainWindowCloseButton(_:))
        }
    }

    @objc private func handleMainWindowCloseButton(_ sender: Any?) {
        guard let win = mainWindow else { return }
        if AppSettings.shared.showMenuBarItem || AppSettings.shared.enableBackgroundMonitoring {
            win.orderOut(nil)
        } else {
            win.close()
            NSApp.terminate(nil)
        }
    }

    // MARK: - Reactive Subscriptions

    private func setupSubscriptions() {
        let tagsVM = FollowedTagsViewModel.shared
        let poolsVM = FollowedPoolsViewModel.shared
        let settings = AppSettings.shared

        tagsVM.$newPostsBySubscriptionId
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateBadgeAndMenu()
            }
            .store(in: &cancellables)

        poolsVM.$newPostsByPoolId
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateBadgeAndMenu()
            }
            .store(in: &cancellables)

        tagsVM.$isChecking
            .combineLatest(poolsVM.$isChecking)
            .receive(on: RunLoop.main)
            .sink { [weak self] tagsChecking, poolsChecking in
                self?.isBackgroundChecking = tagsChecking || poolsChecking
                self?.updateBadgeAndMenu()
            }
            .store(in: &cancellables)

        settings.$showMenuBarItem
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItemVisibility()
            }
            .store(in: &cancellables)

        settings.$showDockBadge
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateBadgeAndMenu()
            }
            .store(in: &cancellables)

        settings.$enableBackgroundMonitoring
            .combineLatest(settings.$backgroundCheckIntervalMinutes)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.rescheduleTimer()
                self?.updateBadgeAndMenu()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rescheduleTimer()
            }
            .store(in: &cancellables)
    }

    private func setupWorkspaceSleepWakeNotifications() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isSystemSleeping = true
                self?.backgroundTimer?.invalidate()
                self?.backgroundTimer = nil
            }
        }

        wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isSystemSleeping = false
                self.rescheduleTimer()
                // If enough time has passed since the last check before sleep, perform a gentle check after wake settles
                let intervalSec = self.effectiveIntervalSeconds
                if let lastCheck = self.lastBackgroundCheckDate,
                   Date().timeIntervalSince(lastCheck) >= intervalSec * 0.8 {
                    try? await Task.sleep(for: .seconds(6))
                    if !self.isSystemSleeping && AppSettings.shared.enableBackgroundMonitoring {
                        await self.performBackgroundCheck(isManual: false)
                    }
                }
            }
        }
    }

    // MARK: - Battery-Friendly Coalesced Timer

    var effectiveIntervalSeconds: TimeInterval {
        let baseMinutes = max(5, AppSettings.shared.backgroundCheckIntervalMinutes)
        let baseSeconds = TimeInterval(baseMinutes * 60)
        // Double the interval automatically when macOS Low Power Mode is enabled to save battery
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            return baseSeconds * 2.0
        }
        return baseSeconds
    }

    func rescheduleTimer() {
        backgroundTimer?.invalidate()
        backgroundTimer = nil

        guard AppSettings.shared.enableBackgroundMonitoring, !isSystemSleeping else {
            return
        }

        let interval = effectiveIntervalSeconds
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.performBackgroundCheck(isManual: false)
            }
        }
        // Set a generous 25% timer tolerance so macOS XNU kernel coalesces wakeups for minimal battery impact
        timer.tolerance = interval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        backgroundTimer = timer
    }

    func performBackgroundCheck(isManual: Bool = false) async {
        guard !isSystemSleeping else { return }
        let hasTags = !AppSettings.shared.followedTags.isEmpty
        let hasPools = !AppSettings.shared.followedPools.isEmpty
        guard hasTags || hasPools else {
            lastBackgroundCheckDate = Date()
            updateBadgeAndMenu()
            return
        }

        let tagsVM = FollowedTagsViewModel.shared
        let poolsVM = FollowedPoolsViewModel.shared
        guard !tagsVM.isChecking && !poolsVM.isChecking else { return }

        let previousTotal = totalUnreadCount

        if hasTags {
            await tagsVM.checkAllFollowedTags()
        }
        if hasPools {
            await poolsVM.checkAllFollowedPools()
        }

        lastBackgroundCheckDate = Date()
        updateBadgeAndMenu()

        let currentTotal = totalUnreadCount
        if isManual, let browserVM = browserViewModel {
            if currentTotal > 0 {
                browserVM.showToast("\(newTagPostsCount) new tag post\(newTagPostsCount == 1 ? "" : "s"), \(newPoolPagesCount) new pool page\(newPoolPagesCount == 1 ? "" : "s") available")
            } else {
                browserVM.showToast("Followed tags & pools are up to date")
            }
        } else if currentTotal > previousTotal, let browserVM = browserViewModel {
            let delta = currentTotal - previousTotal
            browserVM.showToast("+\(delta) new followed upload\(delta == 1 ? "" : "s") found in background")
        }
    }

    // MARK: - Counts

    var newTagPostsCount: Int {
        FollowedTagsViewModel.shared.totalNewPostsCount
    }

    var newPoolPagesCount: Int {
        FollowedPoolsViewModel.shared.totalNewPagesCount
    }

    var totalUnreadCount: Int {
        newTagPostsCount + newPoolPagesCount
    }

    // MARK: - Menu Bar Status Item & Badge

    func updateStatusItemVisibility() {
        if AppSettings.shared.showMenuBarItem {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.isVisible = true
                item.behavior = []
                item.menu = statusMenu
                statusItem = item
            } else {
                statusItem?.isVisible = true
            }
            updateBadgeAndMenu()
        } else {
            if let existing = statusItem {
                NSStatusBar.system.removeStatusItem(existing)
                statusItem = nil
            }
        }
    }

    func updateBadgeAndMenu() {
        let tagCount = newTagPostsCount
        let poolCount = newPoolPagesCount
        let total = tagCount + poolCount

        newTagPostsBadgeCount = tagCount
        newPoolPagesBadgeCount = poolCount

        // Update Dock icon badge when enabled in Settings
        if AppSettings.shared.showDockBadge && total > 0 {
            NSApp.dockTile.badgeLabel = "\(total)"
        } else {
            NSApp.dockTile.badgeLabel = nil
        }
        NSApp.dockTile.display()

        if let button = statusItem?.button {
            let symbolName = total > 0 ? "pawprint.circle.fill" : "pawprint.fill"
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            if let icon = NSImage(systemSymbolName: symbolName, accessibilityDescription: "e621 Browser")?.withSymbolConfiguration(config) {
                icon.isTemplate = true
                button.image = icon
            }
            button.imagePosition = .imageLeading

            if total > 0 {
                let badgeAttr = NSMutableAttributedString(
                    string: " ●",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 10, weight: .black),
                        .foregroundColor: NSColor.systemPink
                    ]
                )
                badgeAttr.append(
                    NSAttributedString(
                        string: " \(total)",
                        attributes: [
                            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold),
                            .foregroundColor: NSColor.labelColor
                        ]
                    )
                )
                button.attributedTitle = badgeAttr
                button.toolTip = "e621 Browser — \(tagCount) new tag post\(tagCount == 1 ? "" : "s"), \(poolCount) new pool page\(poolCount == 1 ? "" : "s")"
            } else {
                button.attributedTitle = NSAttributedString(string: "")
                button.title = ""
                button.toolTip = "e621 Browser — No new followed posts or pool pages"
            }
        }

        rebuildMenuItems()
    }

    // MARK: - NSMenu Construction & Actions

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenuItems()
    }

    private func rebuildMenuItems() {
        statusMenu.removeAllItems()

        let tagCount = newTagPostsCount
        let poolCount = newPoolPagesCount
        let total = tagCount + poolCount

        // Header item
        let headerTitle: String
        if isBackgroundChecking {
            headerTitle = "e621 Monitor — Checking Now…"
        } else if AppSettings.shared.enableBackgroundMonitoring {
            let lowPowerSuffix = ProcessInfo.processInfo.isLowPowerModeEnabled ? " (Low Power Mode)" : ""
            headerTitle = "e621 Monitor — Active\(lowPowerSuffix)"
        } else {
            headerTitle = "e621 Monitor — Paused"
        }
        let headerItem = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        statusMenu.addItem(headerItem)

        if let lastCheck = lastBackgroundCheckDate {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .abbreviated
            let rel = formatter.localizedString(for: lastCheck, relativeTo: Date())
            let subHeader = NSMenuItem(title: "Last checked \(rel)", action: nil, keyEquivalent: "")
            subHeader.isEnabled = false
            statusMenu.addItem(subHeader)
        }

        statusMenu.addItem(.separator())

        // 1. New Tag Posts Option (takes user directly to Followed Tags -> New Posts)
        let tagsTitle = tagCount == 1
            ? "New Tag Posts: 1 New Post Available"
            : "New Tag Posts: \(tagCount) New Posts Available"
        let tagsItem = NSMenuItem(
            title: tagsTitle,
            action: #selector(openFollowedTagsFromMenuBar),
            keyEquivalent: ""
        )
        tagsItem.target = self
        if let icon = NSImage(
            systemSymbolName: tagCount > 0 ? "bell.badge.fill" : "bell",
            accessibilityDescription: "Followed Tags"
        ) {
            if tagCount > 0 {
                let config = NSImage.SymbolConfiguration(paletteColors: [.systemPink])
                tagsItem.image = icon.withSymbolConfiguration(config)
            } else {
                tagsItem.image = icon
            }
        }
        if tagCount > 0 {
            tagsItem.attributedTitle = makeHighlightedMenuTitle(
                prefix: "Followed Tags: ",
                badgeText: "\(tagCount) New Post\(tagCount == 1 ? "" : "s") Available",
                badgeColor: .systemPink
            )
        } else {
            tagsItem.title = "Followed Tags: 0 New Posts Available"
        }
        statusMenu.addItem(tagsItem)

        // 2. New Pool Pages Option (takes user directly to Followed Pools -> New Posts)
        let poolsTitle = poolCount == 1
            ? "New Pool Pages: 1 New Pool Page Available"
            : "New Pool Pages: \(poolCount) New Pool Pages Available"
        let poolsItem = NSMenuItem(
            title: poolsTitle,
            action: #selector(openFollowedPoolsFromMenuBar),
            keyEquivalent: ""
        )
        poolsItem.target = self
        if let icon = NSImage(
            systemSymbolName: poolCount > 0 ? "book.pages.fill" : "books.vertical",
            accessibilityDescription: "Followed Pools"
        ) {
            if poolCount > 0 {
                let config = NSImage.SymbolConfiguration(paletteColors: [.systemPurple])
                poolsItem.image = icon.withSymbolConfiguration(config)
            } else {
                poolsItem.image = icon
            }
        }
        if poolCount > 0 {
            poolsItem.attributedTitle = makeHighlightedMenuTitle(
                prefix: "Followed Pools: ",
                badgeText: "\(poolCount) New Pool Page\(poolCount == 1 ? "" : "s") Available",
                badgeColor: .systemPurple
            )
        } else {
            poolsItem.title = "Followed Pools: 0 New Pool Pages Available"
        }
        statusMenu.addItem(poolsItem)

        statusMenu.addItem(.separator())

        // Check Now
        let checkNowItem = NSMenuItem(
            title: isBackgroundChecking ? "Checking Followed Tags & Pools…" : "Check for New Posts & Pools Now",
            action: isBackgroundChecking ? nil : #selector(checkNowFromMenuBar),
            keyEquivalent: ""
        )
        checkNowItem.target = self
        checkNowItem.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Check Now")
        statusMenu.addItem(checkNowItem)

        // Clear All New
        if total > 0 {
            let clearItem = NSMenuItem(
                title: "Clear All New Posts & Pool Pages (\(total))",
                action: #selector(clearAllNewFromMenuBar),
                keyEquivalent: ""
            )
            clearItem.target = self
            clearItem.image = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: "Clear All")
            statusMenu.addItem(clearItem)
        }

        // Background Interval Submenu
        let scheduleSubmenu = NSMenu()
        let toggleMonitorItem = NSMenuItem(
            title: "Enable Background Monitoring",
            action: #selector(toggleBackgroundMonitoringFromMenu),
            keyEquivalent: ""
        )
        toggleMonitorItem.target = self
        toggleMonitorItem.state = AppSettings.shared.enableBackgroundMonitoring ? .on : .off
        scheduleSubmenu.addItem(toggleMonitorItem)

        let toggleDockBadgeItem = NSMenuItem(
            title: "Show Unread Badge on Dock Icon",
            action: #selector(toggleDockBadgeFromMenu),
            keyEquivalent: ""
        )
        toggleDockBadgeItem.target = self
        toggleDockBadgeItem.state = AppSettings.shared.showDockBadge ? .on : .off
        scheduleSubmenu.addItem(toggleDockBadgeItem)
        scheduleSubmenu.addItem(.separator())

        for mins in [5, 15, 30, 60] {
            let label = mins == 15 ? "Every 15 Minutes (Battery Saver)" : "Every \(mins) Minutes"
            let intervalItem = NSMenuItem(
                title: label,
                action: #selector(selectIntervalFromMenu(_:)),
                keyEquivalent: ""
            )
            intervalItem.target = self
            intervalItem.tag = mins
            intervalItem.state = (AppSettings.shared.backgroundCheckIntervalMinutes == mins) ? .on : .off
            scheduleSubmenu.addItem(intervalItem)
        }

        let scheduleParentItem = NSMenuItem(title: "Background Check Schedule", action: nil, keyEquivalent: "")
        scheduleParentItem.image = NSImage(systemSymbolName: "battery.100.bolt", accessibilityDescription: "Schedule")
        scheduleParentItem.submenu = scheduleSubmenu
        statusMenu.addItem(scheduleParentItem)

        statusMenu.addItem(.separator())

        let showWindowItem = NSMenuItem(
            title: "Open e621 Browser Window",
            action: #selector(activateMainWindow),
            keyEquivalent: ""
        )
        showWindowItem.target = self
        showWindowItem.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Open Window")
        statusMenu.addItem(showWindowItem)

        let quitItem = NSMenuItem(
            title: "Quit e621 Browser",
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quitItem.target = self
        statusMenu.addItem(quitItem)
    }

    private func makeHighlightedMenuTitle(prefix: String, badgeText: String, badgeColor: NSColor) -> NSAttributedString {
        let result = NSMutableAttributedString(
            string: prefix,
            attributes: [
                .font: NSFont.menuFont(ofSize: 0)
            ]
        )
        result.append(
            NSAttributedString(
                string: badgeText,
                attributes: [
                    .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .bold),
                    .foregroundColor: badgeColor
                ]
            )
        )
        return result
    }

    // MARK: - Menu Actions

    @objc func openFollowedTagsFromMenuBar() {
        activateMainWindow()
        let tagsVM = FollowedTagsViewModel.shared
        tagsVM.selectedSubscriptionId = nil
        tagsVM.feedFilter = .newOnly
        browserViewModel?.sidebarSelection = .followedTags
    }

    @objc func openFollowedPoolsFromMenuBar() {
        activateMainWindow()
        let poolsVM = FollowedPoolsViewModel.shared
        poolsVM.selectedPoolId = nil
        poolsVM.feedFilter = .newOnly
        browserViewModel?.sidebarSelection = .followedPools
    }

    @objc func checkNowFromMenuBar() {
        Task {
            await performBackgroundCheck(isManual: true)
        }
    }

    @objc func clearAllNewFromMenuBar() {
        FollowedTagsViewModel.shared.markAsSeen(subscriptionId: nil)
        FollowedPoolsViewModel.shared.markPoolAsSeen(poolId: nil)
        updateBadgeAndMenu()
    }

    @objc private func toggleBackgroundMonitoringFromMenu() {
        AppSettings.shared.enableBackgroundMonitoring.toggle()
    }

    @objc private func toggleDockBadgeFromMenu() {
        AppSettings.shared.showDockBadge.toggle()
    }

    @objc private func selectIntervalFromMenu(_ sender: NSMenuItem) {
        let mins = sender.tag
        guard mins > 0 else { return }
        AppSettings.shared.backgroundCheckIntervalMinutes = mins
        if !AppSettings.shared.enableBackgroundMonitoring {
            AppSettings.shared.enableBackgroundMonitoring = true
        }
    }

    @objc func activateMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        NSApp.activate(ignoringOtherApps: true)

        captureMainWindowIfNeeded()
        if let win = mainWindow {
            installWindowCloseInterceptor(on: win)
            if win.isMiniaturized {
                win.deminiaturize(nil)
            }
            win.orderFrontRegardless()
            win.makeKeyAndOrderFront(nil)
            return
        }

        for window in NSApp.windows where window.level == .normal && window.styleMask.contains(.titled) {
            installWindowCloseInterceptor(on: window)
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
            mainWindow = window
            return
        }
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }
}
