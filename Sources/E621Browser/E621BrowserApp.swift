import SwiftUI
import AppKit
import Combine

final class StateBox<Value>: ObservableObject {
    @Published var value: Value
    init(_ value: Value) {
        self.value = value
    }
}

/// Property wrapper backed by `@StateObject` so local view state updates reliably on CommandLineTools SDK without requiring `SwiftUIMacros`.
@MainActor
@propertyWrapper
struct ViewState<Value>: DynamicProperty {
    @StateObject private var box: StateBox<Value>

    init(wrappedValue: Value) {
        _box = StateObject(wrappedValue: StateBox(wrappedValue))
    }

    var wrappedValue: Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }

    var projectedValue: Binding<Value> {
        Binding(
            get: { box.value },
            set: { box.value = $0 }
        )
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let iconImage = NSImage(contentsOf: icnsURL) {
            NSApp.applicationIconImage = iconImage
        }
        _ = BackgroundMonitorManager.shared
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the menu bar when background monitoring or the menu bar item is enabled
        if AppSettings.shared.showMenuBarItem || AppSettings.shared.enableBackgroundMonitoring {
            return false
        }
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Always restore and focus the main browser window when clicking the Dock icon
        // (`flag` can be true even when hidden because NSStatusBarWindow counts as a visible window).
        BackgroundMonitorManager.shared.activateMainWindow()
        return true
    }
}

@main
struct E621BrowserApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = BrowserViewModel()
    @ObservedObject private var monitor = BackgroundMonitorManager.shared

    var body: some Scene {
        WindowGroup("e621 Browser") {
            MainBrowserView(viewModel: viewModel)
                .frame(minWidth: 960, minHeight: 620)
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandMenu(monitor.totalBadgeCount > 0 ? "Updates (\(monitor.totalBadgeCount))" : "Updates") {
                Button(
                    monitor.newTagPostsBadgeCount == 1
                        ? "Followed Tags: 1 New Post Available"
                        : "Followed Tags: \(monitor.newTagPostsBadgeCount) New Posts Available"
                ) {
                    monitor.openFollowedTagsFromMenuBar()
                }

                Button(
                    monitor.newPoolPagesBadgeCount == 1
                        ? "Followed Pools: 1 New Pool Page Available"
                        : "Followed Pools: \(monitor.newPoolPagesBadgeCount) New Pool Pages Available"
                ) {
                    monitor.openFollowedPoolsFromMenuBar()
                }

                Divider()

                Button(monitor.isBackgroundChecking ? "Checking for Updates…" : "Check Followed Tags & Pools Now") {
                    monitor.checkNowFromMenuBar()
                }
                .disabled(monitor.isBackgroundChecking)

                if monitor.totalBadgeCount > 0 {
                    Button("Clear All New Posts & Pool Pages (\(monitor.totalBadgeCount))") {
                        monitor.clearAllNewFromMenuBar()
                    }
                }
            }

            CommandMenu("Post") {
                Button(
                    PostQuickLookManager.shared.isShowingQuickLook ? "Close Quick Look" : "Quick Look Hovered Post"
                ) {
                    if PostQuickLookManager.shared.isShowingQuickLook {
                        PostQuickLookManager.shared.dismissQuickLook(animated: true)
                    } else if let hovered = PostQuickLookManager.shared.hoveredPost {
                        PostQuickLookManager.shared.presentQuickLook(for: hovered)
                    } else if let selected = viewModel.selectedPost {
                        PostQuickLookManager.shared.presentQuickLook(for: selected)
                    }
                }
                .disabled(PostQuickLookManager.shared.hoveredPost == nil && viewModel.selectedPost == nil && !PostQuickLookManager.shared.isShowingQuickLook)

                Divider()

                Button(
                    viewModel.selectedPost?.isFavorited == true ? "Remove Selected Post from Favorites" : "Add Selected Post to Favorites"
                ) {
                    if let post = viewModel.selectedPost {
                        viewModel.toggleFavorite(for: post)
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(viewModel.selectedPost == nil)

                Button("Quick Save Selected Post") {
                    if let post = viewModel.selectedPost {
                        viewModel.downloadPost(post, promptForLocation: false)
                    }
                }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(viewModel.selectedPost == nil)

                Button("Save Selected Post As…") {
                    if let post = viewModel.selectedPost {
                        viewModel.downloadPost(post, promptForLocation: true)
                    }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(viewModel.selectedPost == nil)

                Divider()

                Button("Select Previous Post") {
                    viewModel.selectPreviousPost()
                }
                .keyboardShortcut(.upArrow, modifiers: [.option])
                .disabled(viewModel.posts.isEmpty)

                Button("Select Next Post") {
                    viewModel.selectNextPost()
                }
                .keyboardShortcut(.downArrow, modifiers: [.option])
                .disabled(viewModel.posts.isEmpty)
            }
        }

        Settings {
            SettingsView()
        }
    }
}
