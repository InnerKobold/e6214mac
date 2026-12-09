import Foundation
import Security
import Combine
import AppKit
import UniformTypeIdentifiers

extension Notification.Name {
    static let didImportTagsAndPoolsData = Notification.Name("com.evanlands.E621Browser.didImportTagsAndPoolsData")
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard
    private let keychainService = "com.evanlands.E621Browser"
    private let keychainAccount = "e621_api_key"

    @Published var selectedSettingsTab: Int = 0

    @Published var username: String {
        didSet {
            defaults.set(username.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "e621_username")
        }
    }

    @Published var apiKey: String {
        didSet {
            let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            saveAPIKeyToKeychain(trimmed)
        }
    }

    @Published var host: E621Host {
        didSet {
            defaults.set(host.rawValue, forKey: "e621_host")
        }
    }

    @Published var postsPerPage: Int {
        didSet {
            defaults.set(postsPerPage, forKey: "e621_posts_per_page")
        }
    }

    @Published var defaultSortOrder: PostSortOrder {
        didSet {
            defaults.set(defaultSortOrder.rawValue, forKey: "e621_default_sort_order")
        }
    }

    @Published var useSampleForViewing: Bool {
        didSet {
            defaults.set(useSampleForViewing, forKey: "e621_use_sample")
        }
    }

    @Published var doubleClickThumbnailToFavorite: Bool {
        didSet {
            defaults.set(doubleClickThumbnailToFavorite, forKey: "e621_double_click_thumbnail_to_favorite")
        }
    }

    @Published var muteVideosByDefault: Bool {
        didSet {
            defaults.set(muteVideosByDefault, forKey: "e621_mute_videos_by_default")
        }
    }

    @Published var playVideoOnThumbnailHover: Bool {
        didSet {
            defaults.set(playVideoOnThumbnailHover, forKey: "e621_play_video_on_hover")
        }
    }

    @Published var muteHoverVideoPreview: Bool {
        didSet {
            defaults.set(muteHoverVideoPreview, forKey: "e621_mute_hover_video")
        }
    }

    @Published var autoplayGifsInThumbnails: Bool {
        didSet {
            defaults.set(autoplayGifsInThumbnails, forKey: "e621_autoplay_gifs_in_thumbnails")
        }
    }

    @Published var downloadDirectoryPath: String {
        didSet {
            defaults.set(downloadDirectoryPath, forKey: "e621_download_dir")
        }
    }

    @Published var lastSaveAsDirectoryPath: String {
        didSet {
            defaults.set(lastSaveAsDirectoryPath, forKey: "e621_last_save_as_dir")
        }
    }

    @Published var filenamePreset: FilenameFormatPreset {
        didSet {
            defaults.set(filenamePreset.rawValue, forKey: "e621_filename_preset")
        }
    }

    @Published var customFilenameTemplate: String {
        didSet {
            defaults.set(customFilenameTemplate, forKey: "e621_custom_filename_template")
        }
    }

    @Published var createSubfolderForBatch: Bool {
        didSet {
            defaults.set(createSubfolderForBatch, forKey: "e621_batch_subfolder")
        }
    }

    @Published var skipExistingFiles: Bool {
        didSet {
            defaults.set(skipExistingFiles, forKey: "e621_skip_existing")
        }
    }

    @Published var maxConcurrentDownloads: Int {
        didSet {
            defaults.set(maxConcurrentDownloads, forKey: "e621_max_concurrent_downloads")
        }
    }

    @Published var savedSearches: [String] {
        didSet {
            defaults.set(savedSearches, forKey: "e621_saved_searches")
        }
    }

    @Published var blacklistEnabled: Bool {
        didSet {
            defaults.set(blacklistEnabled, forKey: "e621_blacklist_enabled")
        }
    }

    @Published var blacklistedTags: [String] {
        didSet {
            defaults.set(blacklistedTags, forKey: "e621_blacklisted_tags")
        }
    }

    @Published var followedTags: [FollowedTagSubscription] {
        didSet {
            saveFollowedTagsToDefaults()
        }
    }

    @Published var followedPools: [FollowedPoolSubscription] {
        didSet {
            saveFollowedPoolsToDefaults()
        }
    }

    @Published var followedPoolFilenameStyle: FollowedPoolFilenameStyle {
        didSet {
            defaults.set(followedPoolFilenameStyle.rawValue, forKey: "e621_followed_pool_filename_style")
        }
    }

    @Published var showMenuBarItem: Bool {
        didSet {
            defaults.set(showMenuBarItem, forKey: "e621_show_menu_bar_item")
        }
    }

    @Published var showDockBadge: Bool {
        didSet {
            defaults.set(showDockBadge, forKey: "e621_show_dock_badge")
        }
    }

    @Published var enableBackgroundMonitoring: Bool {
        didSet {
            defaults.set(enableBackgroundMonitoring, forKey: "e621_enable_background_monitoring")
        }
    }

    @Published var backgroundCheckIntervalMinutes: Int {
        didSet {
            defaults.set(backgroundCheckIntervalMinutes, forKey: "e621_background_check_interval_minutes")
        }
    }

    @Published var showInspector: Bool {
        didSet {
            defaults.set(showInspector, forKey: "e621_show_inspector")
        }
    }

    var isSidebarVisible: Bool {
        get {
            defaults.object(forKey: "e621_sidebar_visible") != nil
                ? defaults.bool(forKey: "e621_sidebar_visible")
                : true
        }
        set {
            defaults.set(newValue, forKey: "e621_sidebar_visible")
        }
    }

    var thumbnailSize: Double {
        get {
            let stored = defaults.object(forKey: "e621_thumbnail_size") != nil
                ? defaults.double(forKey: "e621_thumbnail_size")
                : 185.0
            return min(max(stored, 130.0), 300.0)
        }
        set {
            defaults.set(min(max(newValue, 130.0), 300.0), forKey: "e621_thumbnail_size")
        }
    }

    var browseLayoutMode: BrowseLayoutMode {
        get {
            if let raw = defaults.string(forKey: "e621_browse_layout_mode"),
               let parsed = BrowseLayoutMode(rawValue: raw) {
                return parsed
            }
            return .grid
        }
        set {
            defaults.set(newValue.rawValue, forKey: "e621_browse_layout_mode")
        }
    }

    var browsingRatingFilter: PostRatingFilter {
        get {
            if let raw = defaults.string(forKey: "e621_browsing_rating_filter"),
               let parsed = PostRatingFilter(rawValue: raw) {
                return parsed
            }
            return .all
        }
        set {
            defaults.set(newValue.rawValue, forKey: "e621_browsing_rating_filter")
        }
    }

    var savedSidebarWidth: Double {
        get {
            let stored = defaults.object(forKey: "e621_sidebar_width") != nil
                ? defaults.double(forKey: "e621_sidebar_width")
                : 220.0
            return min(max(stored, 180.0), 340.0)
        }
        set {
            defaults.set(min(max(newValue, 180.0), 340.0), forKey: "e621_sidebar_width")
        }
    }

    var savedInspectorWidth: Double {
        get {
            let stored = defaults.object(forKey: "e621_inspector_width") != nil
                ? defaults.double(forKey: "e621_inspector_width")
                : 430.0
            return min(max(stored, 320.0), 760.0)
        }
        set {
            defaults.set(min(max(newValue, 320.0), 760.0), forKey: "e621_inspector_width")
        }
    }

    var savedInspectorMediaHeight: Double {
        get {
            let stored = defaults.object(forKey: "e621_inspector_media_height") != nil
                ? defaults.double(forKey: "e621_inspector_media_height")
                : 440.0
            return min(max(stored, 200.0), 900.0)
        }
        set {
            defaults.set(min(max(newValue, 200.0), 900.0), forKey: "e621_inspector_media_height")
        }
    }

    var hasCredentials: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var userAgent: String {
        let userPart = username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "anonymous_mac_user"
            : username.trimmingCharacters(in: .whitespacesAndNewlines)
        return "E621MacBrowser/1.10.3 (by \(userPart) on e621)"
    }

    var downloadDirectoryURL: URL {
        if !downloadDirectoryPath.isEmpty {
            let expanded = (downloadDirectoryPath as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    var lastSaveAsDirectoryURL: URL {
        if !lastSaveAsDirectoryPath.isEmpty {
            let expanded = (lastSaveAsDirectoryPath as NSString).expandingTildeInPath
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue {
                return URL(fileURLWithPath: expanded)
            }
        }
        return downloadDirectoryURL
    }

    func formattedFilename(for post: E621Post) -> String {
        post.formattedFilename(preset: filenamePreset, customTemplate: customFilenameTemplate)
    }

    var sampleFilenamePreview: String {
        let template = (filenamePreset == .custom)
            ? (customFilenameTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "{md5}" : customFilenameTemplate.trimmingCharacters(in: .whitespacesAndNewlines))
            : filenamePreset.templateString

        var base = template
            .replacingOccurrences(of: "{md5}", with: "9e107d9d372bb6826bd81d3542a419d6")
            .replacingOccurrences(of: "{id}", with: "4829104")
            .replacingOccurrences(of: "{artist}", with: "example_artist")
            .replacingOccurrences(of: "{character}", with: "fox_mccloud")
            .replacingOccurrences(of: "{species}", with: "canine")
            .replacingOccurrences(of: "{copyright}", with: "star_fox")
            .replacingOccurrences(of: "{rating}", with: "s")
            .replacingOccurrences(of: "{score}", with: "245")
            .replacingOccurrences(of: ".{ext}", with: "")
            .replacingOccurrences(of: "{ext}", with: "png")

        let invalidChars = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        base = base.components(separatedBy: invalidChars).joined(separator: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ._"))
        if base.isEmpty {
            base = "9e107d9d372bb6826bd81d3542a419d6"
        }
        return "\(base).png"
    }

    private init() {
        self.username = defaults.string(forKey: "e621_username") ?? ""
        if let rawHost = defaults.string(forKey: "e621_host"),
           let parsedHost = E621Host(rawValue: rawHost) {
            self.host = parsedHost
        } else {
            self.host = .e621
        }
        let savedLimit = defaults.integer(forKey: "e621_posts_per_page")
        self.postsPerPage = savedLimit > 0 ? savedLimit : 75
        if let rawSort = defaults.string(forKey: "e621_default_sort_order"),
           let parsedSort = PostSortOrder(rawValue: rawSort) {
            self.defaultSortOrder = parsedSort
        } else {
            self.defaultSortOrder = .newest
        }
        if defaults.object(forKey: "e621_use_sample") != nil {
            self.useSampleForViewing = defaults.bool(forKey: "e621_use_sample")
        } else {
            self.useSampleForViewing = true
        }
        if defaults.object(forKey: "e621_double_click_thumbnail_to_favorite") != nil {
            self.doubleClickThumbnailToFavorite = defaults.bool(forKey: "e621_double_click_thumbnail_to_favorite")
        } else {
            self.doubleClickThumbnailToFavorite = true
        }
        if defaults.object(forKey: "e621_mute_videos_by_default") != nil {
            self.muteVideosByDefault = defaults.bool(forKey: "e621_mute_videos_by_default")
        } else {
            self.muteVideosByDefault = true
        }
        if defaults.object(forKey: "e621_play_video_on_hover") != nil {
            self.playVideoOnThumbnailHover = defaults.bool(forKey: "e621_play_video_on_hover")
        } else {
            self.playVideoOnThumbnailHover = true
        }
        if defaults.object(forKey: "e621_mute_hover_video") != nil {
            self.muteHoverVideoPreview = defaults.bool(forKey: "e621_mute_hover_video")
        } else {
            self.muteHoverVideoPreview = true
        }
        if defaults.object(forKey: "e621_autoplay_gifs_in_thumbnails") != nil {
            self.autoplayGifsInThumbnails = defaults.bool(forKey: "e621_autoplay_gifs_in_thumbnails")
        } else {
            self.autoplayGifsInThumbnails = true
        }
        let defaultDownloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? "~/Downloads"
        self.downloadDirectoryPath = defaults.string(forKey: "e621_download_dir") ?? defaultDownloads
        self.lastSaveAsDirectoryPath = defaults.string(forKey: "e621_last_save_as_dir") ?? ""

        if let rawPreset = defaults.string(forKey: "e621_filename_preset"),
           let parsedPreset = FilenameFormatPreset(rawValue: rawPreset) {
            self.filenamePreset = parsedPreset
        } else {
            self.filenamePreset = .md5
        }
        self.customFilenameTemplate = defaults.string(forKey: "e621_custom_filename_template") ?? "{md5}"

        if defaults.object(forKey: "e621_batch_subfolder") != nil {
            self.createSubfolderForBatch = defaults.bool(forKey: "e621_batch_subfolder")
        } else {
            self.createSubfolderForBatch = false
        }

        if defaults.object(forKey: "e621_skip_existing") != nil {
            self.skipExistingFiles = defaults.bool(forKey: "e621_skip_existing")
        } else {
            self.skipExistingFiles = true
        }

        let savedConcurrent = defaults.integer(forKey: "e621_max_concurrent_downloads")
        self.maxConcurrentDownloads = savedConcurrent > 0 ? savedConcurrent : 4

        self.savedSearches = defaults.stringArray(forKey: "e621_saved_searches") ?? [
            "order:rank",
            "order:favcount rating:s",
            "animated"
        ]
        if defaults.object(forKey: "e621_blacklist_enabled") != nil {
            self.blacklistEnabled = defaults.bool(forKey: "e621_blacklist_enabled")
        } else {
            self.blacklistEnabled = true
        }
        self.blacklistedTags = defaults.stringArray(forKey: "e621_blacklisted_tags") ?? []
        if let data = defaults.data(forKey: "e621_followed_tag_subscriptions"),
           let decoded = try? JSONDecoder().decode([FollowedTagSubscription].self, from: data) {
            self.followedTags = decoded
        } else {
            self.followedTags = []
        }
        if let poolData = defaults.data(forKey: "e621_followed_pool_subscriptions"),
           let decodedPools = try? JSONDecoder().decode([FollowedPoolSubscription].self, from: poolData) {
            self.followedPools = decodedPools
        } else {
            self.followedPools = []
        }
        if let rawPoolNaming = defaults.string(forKey: "e621_followed_pool_filename_style"),
           let parsedPoolNaming = FollowedPoolFilenameStyle(rawValue: rawPoolNaming) {
            self.followedPoolFilenameStyle = parsedPoolNaming
        } else {
            self.followedPoolFilenameStyle = .pageNumberOnly
        }
        if defaults.object(forKey: "e621_show_menu_bar_item") != nil {
            self.showMenuBarItem = defaults.bool(forKey: "e621_show_menu_bar_item")
        } else {
            self.showMenuBarItem = true
        }
        if defaults.object(forKey: "e621_show_dock_badge") != nil {
            self.showDockBadge = defaults.bool(forKey: "e621_show_dock_badge")
        } else {
            self.showDockBadge = true
        }
        if defaults.object(forKey: "e621_enable_background_monitoring") != nil {
            self.enableBackgroundMonitoring = defaults.bool(forKey: "e621_enable_background_monitoring")
        } else {
            self.enableBackgroundMonitoring = true
        }
        let savedInterval = defaults.integer(forKey: "e621_background_check_interval_minutes")
        self.backgroundCheckIntervalMinutes = savedInterval > 0 ? savedInterval : 15
        if defaults.object(forKey: "e621_show_inspector") != nil {
            self.showInspector = defaults.bool(forKey: "e621_show_inspector")
        } else {
            self.showInspector = true
        }
        self.apiKey = ""
        self.apiKey = loadAPIKeyFromKeychain()
    }

    func toggleSavedSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let idx = savedSearches.firstIndex(of: trimmed) {
            savedSearches.remove(at: idx)
        } else {
            savedSearches.insert(trimmed, at: 0)
        }
    }

    func isSavedSearch(_ query: String) -> Bool {
        savedSearches.contains(query.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: - Tag Blacklist

    private func normalizeBlacklistRule(_ rule: String) -> String {
        rule
            .split(whereSeparator: { $0.isWhitespace })
            .map { $0.lowercased() }
            .joined(separator: " ")
    }

    func isTagBlacklisted(_ rule: String) -> Bool {
        let normalized = normalizeBlacklistRule(rule)
        guard !normalized.isEmpty else { return false }
        return blacklistedTags.contains { normalizeBlacklistRule($0) == normalized }
    }

    @discardableResult
    func addBlacklistedTags(from rawInput: String) -> Int {
        let entries = rawInput.components(separatedBy: CharacterSet(charactersIn: "\r\n,"))
        var updated = blacklistedTags
        var addedCount = 0

        for entry in entries {
            let normalized = normalizeBlacklistRule(entry)
            guard !normalized.isEmpty else { continue }
            if !updated.contains(where: { normalizeBlacklistRule($0) == normalized }) {
                updated.insert(normalized, at: 0)
                addedCount += 1
            }
        }

        if addedCount > 0 {
            blacklistedTags = updated
        }
        return addedCount
    }

    func removeBlacklistedTag(_ rule: String) {
        let normalized = normalizeBlacklistRule(rule)
        blacklistedTags.removeAll { normalizeBlacklistRule($0) == normalized }
    }

    func toggleBlacklistedTag(_ rule: String) {
        if isTagBlacklisted(rule) {
            removeBlacklistedTag(rule)
        } else {
            addBlacklistedTags(from: rule)
        }
    }

    func clearBlacklist() {
        blacklistedTags = []
    }

    func isPostBlacklisted(_ post: E621Post) -> Bool {
        post.isBlacklisted(rules: blacklistedTags, enabled: blacklistEnabled)
    }

    // MARK: - Followed Tag Subscriptions

    private func normalizeTagQuery(_ query: String) -> String {
        query
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
            .joined(separator: " ")
    }

    func isFollowingTag(_ query: String) -> Bool {
        let normalized = normalizeTagQuery(query).lowercased()
        guard !normalized.isEmpty else { return false }
        return followedTags.contains { normalizeTagQuery($0.query).lowercased() == normalized }
    }

    @discardableResult
    func followTag(_ query: String) -> FollowedTagSubscription? {
        let normalized = normalizeTagQuery(query)
        guard !normalized.isEmpty else { return nil }
        if let existing = followedTags.first(where: { normalizeTagQuery($0.query).lowercased() == normalized.lowercased() }) {
            return existing
        }
        let sub = FollowedTagSubscription(query: normalized)
        followedTags.insert(sub, at: 0)
        return sub
    }

    func unfollowTag(_ query: String) {
        let normalized = normalizeTagQuery(query).lowercased()
        followedTags.removeAll { normalizeTagQuery($0.query).lowercased() == normalized }
    }

    func toggleFollowTag(_ query: String) {
        if isFollowingTag(query) {
            unfollowTag(query)
        } else {
            followTag(query)
        }
    }

    func removeFollowedSubscription(id: UUID) {
        followedTags.removeAll { $0.id == id }
    }

    func updateFollowedSubscription(_ updated: FollowedTagSubscription) {
        if let idx = followedTags.firstIndex(where: { $0.id == updated.id }) {
            followedTags[idx] = updated
        }
    }

    func setAssignedFolder(path: String?, forTagSubscriptionId subscriptionId: UUID) {
        guard let idx = followedTags.firstIndex(where: { $0.id == subscriptionId }) else { return }
        var updated = followedTags[idx]
        let trimmed = path?.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.assignedFolderPath = (trimmed?.isEmpty == false) ? trimmed : nil
        followedTags[idx] = updated
    }

    @MainActor
    @discardableResult
    func promptAndAssignFolder(forTagSubscriptionId subscriptionId: UUID) -> URL? {
        guard let sub = followedTags.first(where: { $0.id == subscriptionId }) else { return nil }
        let openPanel = NSOpenPanel()
        openPanel.title = "Select Folder for \"\(sub.query)\""
        openPanel.message = "Choose a destination folder on your Mac for quick-saving posts from \"\(sub.query)\"."
        openPanel.prompt = "Assign Folder"
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.allowsMultipleSelection = false
        openPanel.canCreateDirectories = true
        if let currentFolder = sub.assignedFolderURL,
           FileManager.default.fileExists(atPath: currentFolder.path) {
            openPanel.directoryURL = currentFolder
        } else {
            openPanel.directoryURL = lastSaveAsDirectoryURL
        }

        guard openPanel.runModal() == .OK, let chosenURL = openPanel.url else {
            return nil
        }
        lastSaveAsDirectoryPath = chosenURL.path
        setAssignedFolder(path: chosenURL.path, forTagSubscriptionId: subscriptionId)
        return chosenURL
    }

    /// Called once when the app launches so that the highest post ID observed during the previous app launch
    /// becomes the baseline for detecting new uploads since the app was last opened.
    func advanceFollowedTagBaselinesForNewLaunch() {
        var updatedList = followedTags
        var didChange = false
        for i in updatedList.indices {
            if let observed = updatedList[i].latestObservedPostId {
                let currentBaseline = updatedList[i].baselinePostId ?? 0
                if observed > currentBaseline {
                    updatedList[i].baselinePostId = observed
                    didChange = true
                }
            }
            if let lastCheck = updatedList[i].lastCheckedAt {
                updatedList[i].previousSessionCheckedAt = lastCheck
                didChange = true
            }
        }
        if didChange {
            followedTags = updatedList
        }
    }

    private func saveFollowedTagsToDefaults() {
        if let data = try? JSONEncoder().encode(followedTags) {
            defaults.set(data, forKey: "e621_followed_tag_subscriptions")
        }
    }

    // MARK: - Followed Pool Subscriptions

    func isFollowingPool(_ poolId: Int) -> Bool {
        followedPools.contains { $0.poolId == poolId }
    }

    @discardableResult
    func followPool(_ pool: E621Pool) -> FollowedPoolSubscription {
        if let existing = followedPools.first(where: { $0.poolId == pool.id }) {
            return existing
        }
        let sub = FollowedPoolSubscription(
            poolId: pool.id,
            poolName: pool.name,
            category: pool.category,
            baselinePostIds: pool.postIds,
            latestObservedPostIds: pool.postIds,
            lastCheckedAt: Date()
        )
        followedPools.insert(sub, at: 0)
        return sub
    }

    func unfollowPool(_ poolId: Int) {
        followedPools.removeAll { $0.poolId == poolId }
    }

    func toggleFollowPool(_ pool: E621Pool) {
        if isFollowingPool(pool.id) {
            unfollowPool(pool.id)
        } else {
            followPool(pool)
        }
    }

    func updateFollowedPoolSubscription(_ updated: FollowedPoolSubscription) {
        if let idx = followedPools.firstIndex(where: { $0.poolId == updated.poolId }) {
            followedPools[idx] = updated
        }
    }

    func setAssignedFolder(path: String?, forPoolId poolId: Int) {
        guard let idx = followedPools.firstIndex(where: { $0.poolId == poolId }) else { return }
        var updated = followedPools[idx]
        let trimmed = path?.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.assignedFolderPath = (trimmed?.isEmpty == false) ? trimmed : nil
        followedPools[idx] = updated
    }

    @MainActor
    @discardableResult
    func promptAndAssignFolder(forPoolId poolId: Int) -> URL? {
        guard let sub = followedPools.first(where: { $0.poolId == poolId }) else { return nil }
        let openPanel = NSOpenPanel()
        openPanel.title = "Select Folder for \"\(sub.formattedName)\""
        openPanel.message = "Choose a destination folder on your Mac for quick-saving new pages from \"\(sub.formattedName)\"."
        openPanel.prompt = "Assign Folder"
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.allowsMultipleSelection = false
        openPanel.canCreateDirectories = true
        if let currentFolder = sub.assignedFolderURL,
           FileManager.default.fileExists(atPath: currentFolder.path) {
            openPanel.directoryURL = currentFolder
        } else {
            openPanel.directoryURL = lastSaveAsDirectoryURL
        }

        guard openPanel.runModal() == .OK, let chosenURL = openPanel.url else {
            return nil
        }
        lastSaveAsDirectoryPath = chosenURL.path
        setAssignedFolder(path: chosenURL.path, forPoolId: poolId)
        return chosenURL
    }

    /// Called once when the app launches so that the pool pages observed during the previous app session
    /// become the baseline for detecting newly added pool pages since the app was last opened.
    func advanceFollowedPoolBaselinesForNewLaunch() {
        var updatedList = followedPools
        var didChange = false
        for i in updatedList.indices {
            if !updatedList[i].latestObservedPostIds.isEmpty {
                let mergedSet = Set(updatedList[i].baselinePostIds).union(updatedList[i].latestObservedPostIds)
                if mergedSet.count != Set(updatedList[i].baselinePostIds).count {
                    // Preserve order using latestObservedPostIds plus any baseline IDs
                    var ordered = updatedList[i].latestObservedPostIds
                    for oldId in updatedList[i].baselinePostIds where !ordered.contains(oldId) {
                        ordered.append(oldId)
                    }
                    updatedList[i].baselinePostIds = ordered
                    didChange = true
                }
            }
        }
        if didChange {
            followedPools = updatedList
        }
    }

    private func saveFollowedPoolsToDefaults() {
        if let data = try? JSONEncoder().encode(followedPools) {
            defaults.set(data, forKey: "e621_followed_pool_subscriptions")
        }
    }

    // MARK: - Export & Import Saved Tags and Pools

    func exportTagsAndPoolsData() throws -> Data {
        let backup = E621UserDataBackup(
            savedSearches: savedSearches,
            followedTags: followedTags,
            followedPools: followedPools,
            blacklistedTags: blacklistedTags
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    @discardableResult
    func importTagsAndPoolsData(_ data: Data, mode: DataImportMode) throws -> DataImportSummary {
        let backup: E621UserDataBackup
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let decodedISO = try? isoDecoder.decode(E621UserDataBackup.self, from: data) {
            backup = decodedISO
        } else {
            let fallbackDecoder = JSONDecoder()
            backup = try fallbackDecoder.decode(E621UserDataBackup.self, from: data)
        }

        switch mode {
        case .replace:
            savedSearches = backup.savedSearches
            followedTags = backup.followedTags
            followedPools = backup.followedPools
            blacklistedTags = backup.blacklistedTags.map { normalizeBlacklistRule($0) }.filter { !$0.isEmpty }

        case .merge:
            // 1. Merge Saved Searches (case-insensitively deduplicated)
            var mergedSearches = savedSearches
            for query in backup.savedSearches {
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if !mergedSearches.contains(where: { $0.lowercased() == trimmed.lowercased() }) {
                    mergedSearches.append(trimmed)
                }
            }
            savedSearches = mergedSearches

            // 2. Merge Followed Tags
            var mergedTags = followedTags
            for incoming in backup.followedTags {
                let normIncoming = normalizeTagQuery(incoming.query)
                guard !normIncoming.isEmpty else { continue }
                if let existingIdx = mergedTags.firstIndex(where: { normalizeTagQuery($0.query).lowercased() == normIncoming.lowercased() }) {
                    if let incBase = incoming.baselinePostId {
                        mergedTags[existingIdx].baselinePostId = max(mergedTags[existingIdx].baselinePostId ?? 0, incBase)
                    }
                    if let incObs = incoming.latestObservedPostId {
                        mergedTags[existingIdx].latestObservedPostId = max(mergedTags[existingIdx].latestObservedPostId ?? 0, incObs)
                    }
                    if mergedTags[existingIdx].assignedFolderPath == nil,
                       let incomingFolder = incoming.assignedFolderPath {
                        mergedTags[existingIdx].assignedFolderPath = incomingFolder
                    }
                } else {
                    var cleanSub = incoming
                    cleanSub.query = normIncoming
                    mergedTags.append(cleanSub)
                }
            }
            followedTags = mergedTags

            // 3. Merge Followed Pools
            var mergedPools = followedPools
            for incoming in backup.followedPools {
                if let existingIdx = mergedPools.firstIndex(where: { $0.poolId == incoming.poolId }) {
                    var combinedBaseline = mergedPools[existingIdx].baselinePostIds
                    for pid in incoming.baselinePostIds where !combinedBaseline.contains(pid) {
                        combinedBaseline.append(pid)
                    }
                    mergedPools[existingIdx].baselinePostIds = combinedBaseline

                    var combinedObserved = mergedPools[existingIdx].latestObservedPostIds
                    for pid in incoming.latestObservedPostIds where !combinedObserved.contains(pid) {
                        combinedObserved.append(pid)
                    }
                    mergedPools[existingIdx].latestObservedPostIds = combinedObserved
                    if mergedPools[existingIdx].assignedFolderPath == nil,
                       let incomingFolder = incoming.assignedFolderPath {
                        mergedPools[existingIdx].assignedFolderPath = incomingFolder
                    }
                } else {
                    mergedPools.append(incoming)
                }
            }
            followedPools = mergedPools

            // 4. Merge Blacklisted Tags
            var mergedBlacklist = blacklistedTags
            for rule in backup.blacklistedTags {
                let normalized = normalizeBlacklistRule(rule)
                guard !normalized.isEmpty else { continue }
                if !mergedBlacklist.contains(where: { normalizeBlacklistRule($0) == normalized }) {
                    mergedBlacklist.append(normalized)
                }
            }
            blacklistedTags = mergedBlacklist
        }

        NotificationCenter.default.post(name: .didImportTagsAndPoolsData, object: nil)
        return DataImportSummary(
            savedSearchesCount: backup.savedSearches.count,
            followedTagsCount: backup.followedTags.count,
            followedPoolsCount: backup.followedPools.count,
            blacklistedTagsCount: backup.blacklistedTags.count
        )
    }

    @MainActor
    func exportTagsAndPoolsInteractive() -> Result<URL, Error>? {
        let savePanel = NSSavePanel()
        savePanel.title = "Export Saved Tags & Pools"
        savePanel.message = "Save your followed tags, followed pools, and pinned tag searches to a JSON backup file."
        savePanel.nameFieldStringValue = "E621Browser-TagsAndPools.json"
        savePanel.allowedContentTypes = [.json]
        savePanel.canCreateDirectories = true

        guard savePanel.runModal() == .OK, let targetURL = savePanel.url else {
            return nil
        }

        do {
            let data = try exportTagsAndPoolsData()
            try data.write(to: targetURL, options: .atomic)
            return .success(targetURL)
        } catch {
            return .failure(error)
        }
    }

    @MainActor
    func importTagsAndPoolsInteractive(mode: DataImportMode) -> Result<DataImportSummary, Error>? {
        let openPanel = NSOpenPanel()
        openPanel.title = "Import Saved Tags & Pools"
        openPanel.message = "Choose a previously exported E621Browser JSON backup file to load your saved tags and pools."
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true

        guard openPanel.runModal() == .OK, let sourceURL = openPanel.url else {
            return nil
        }

        do {
            let data = try Data(contentsOf: sourceURL)
            let summary = try importTagsAndPoolsData(data, mode: mode)
            return .success(summary)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Keychain Operations

    private func saveAPIKeyToKeychain(_ key: String) {
        let data = Data(key.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)

        if !key.isEmpty {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            let status = SecItemAdd(addQuery as CFDictionary, nil)
            if status != errSecSuccess {
                defaults.set(key, forKey: "e621_api_key_fallback")
            } else {
                defaults.removeObject(forKey: "e621_api_key_fallback")
            }
        } else {
            defaults.removeObject(forKey: "e621_api_key_fallback")
        }
    }

    private func loadAPIKeyFromKeychain() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let str = String(data: data, encoding: .utf8) {
            return str
        }
        return defaults.string(forKey: "e621_api_key_fallback") ?? ""
    }
}
