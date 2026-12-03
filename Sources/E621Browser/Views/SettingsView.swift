import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    var onDismiss: (() -> Void)? = nil

    @ViewState private var isTestingAuth = false
    @ViewState private var authTestMessage: String?
    @ViewState private var authTestSucceeded: Bool = false

    @ViewState private var importMode: DataImportMode = .merge
    @ViewState private var backupStatusMessage: String?
    @ViewState private var backupStatusSucceeded: Bool = true

    @ViewState private var blacklistInput: String = ""
    @ViewState private var blacklistAutocomplete: [AutocompleteTag] = []

    private let availableTokens = [
        "{md5}", "{id}", "{artist}", "{character}", "{species}", "{copyright}", "{rating}", "{score}"
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $settings.selectedSettingsTab) {
                accountAndBrowsingTab
                    .tabItem {
                        Label("Account & Browsing", systemImage: "person.crop.circle")
                    }
                    .tag(0)

                downloaderSettingsTab
                    .tabItem {
                        Label("Downloader", systemImage: "arrow.down.circle.fill")
                    }
                    .tag(1)

                poolFoldersTab
                    .tabItem {
                        Label("Pool Folders", systemImage: "folder.fill.badge.gearshape")
                    }
                    .tag(2)

                tagFoldersTab
                    .tabItem {
                        Label("Tag Folders", systemImage: "folder.fill.badge.plus")
                    }
                    .tag(3)

                blacklistTab
                    .tabItem {
                        Label("Blacklist", systemImage: "eye.slash.fill")
                    }
                    .tag(4)

                dataBackupTab
                    .tabItem {
                        Label("Data & Backup", systemImage: "externaldrive.fill.badge.checkmark")
                    }
                    .tag(5)
            }
            .padding(.top, 8)

            if let onDismiss {
                Divider()
                HStack {
                    Spacer()
                    Button("Done") {
                        onDismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
                .padding(12)
            }
        }
        .frame(width: 680, height: onDismiss != nil ? 520 : 480)
    }

    // MARK: - Tab 1: Account & Browsing

    private var accountAndBrowsingTab: some View {
        Form {
            Section {
                TextField("e621 Username", text: $settings.username)
                    .textFieldStyle(.roundedBorder)

                SecureField("API Key (from Account Settings → API Key)", text: $settings.apiKey)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 10) {
                    Button {
                        testAuthentication()
                    } label: {
                        if isTestingAuth {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Verify Credentials", systemImage: "checkmark.shield")
                        }
                    }
                    .disabled(!settings.hasCredentials || isTestingAuth)

                    if let msg = authTestMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(authTestSucceeded ? .green : .red)
                    }

                    Spacer()

                    if let profileURL = URL(string: "https://e621.net/users/home") {
                        Link("Get API Key on e621.net ↗", destination: profileURL)
                            .font(.caption)
                    }
                }

                Text("User-Agent Header: \(settings.userAgent)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            } header: {
                Text("e621 Account & API Authentication")
            } footer: {
                Text("Your API Key is stored securely in your macOS Keychain and is required to add or remove Favorites.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Host & Browsing") {
                Picker("API Host", selection: $settings.host) {
                    ForEach(E621Host.allCases) { host in
                        Text(host.displayName).tag(host)
                    }
                }

                Picker("Default Sort on Launch", selection: $settings.defaultSortOrder) {
                    ForEach(PostSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Picker("Posts Per Page", selection: $settings.postsPerPage) {
                    Text("40 posts").tag(40)
                    Text("75 posts (Default)").tag(75)
                    Text("120 posts").tag(120)
                    Text("200 posts").tag(200)
                }

                Toggle("Default to Sample Resolution in Viewer (Faster loading)", isOn: $settings.useSampleForViewing)

                Toggle("Double-click post thumbnail to favorite", isOn: $settings.doubleClickThumbnailToFavorite)
            }

            Section("Video & Media Playback") {
                Toggle("Mute videos by default when viewing a post", isOn: $settings.muteVideosByDefault)

                Toggle("Play videos (.webm / .mp4) in thumbnail on hover", isOn: $settings.playVideoOnThumbnailHover)

                if settings.playVideoOnThumbnailHover {
                    Toggle("Mute audio during thumbnail hover playback", isOn: $settings.muteHoverVideoPreview)
                }

                Toggle("Autoplay animated GIFs in thumbnails while browsing", isOn: $settings.autoplayGifsInThumbnails)
            }

            Section {
                Toggle("Show Menu Bar Icon with Unread Badge", isOn: $settings.showMenuBarItem)

                Toggle("Show Unread New Posts & Pools Badge on Dock Icon", isOn: $settings.showDockBadge)

                Toggle("Continuously Monitor Followed Tags & Pools in Background", isOn: $settings.enableBackgroundMonitoring)

                if settings.enableBackgroundMonitoring {
                    Picker("Background Check Interval", selection: $settings.backgroundCheckIntervalMinutes) {
                        Text("Every 5 minutes").tag(5)
                        Text("Every 15 minutes (Battery Saver Default)").tag(15)
                        Text("Every 30 minutes").tag(30)
                        Text("Every 60 minutes").tag(60)
                    }
                }
            } header: {
                Text("Menu Bar & Background Monitoring")
            } footer: {
                Text("Uses macOS coalesced timers with 25% tolerance, pauses automatically during system sleep, and doubles the check interval in Low Power Mode to preserve battery life.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 2: Downloader

    private var downloaderSettingsTab: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    TextField("Download Folder", text: $settings.downloadDirectoryPath)
                        .textFieldStyle(.roundedBorder)

                    Button("Choose…") {
                        chooseDownloadDirectory()
                    }

                    Button {
                        NSWorkspace.shared.open(settings.downloadDirectoryURL)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .help("Open Download Folder in Finder")
                }

                Toggle("Create a subfolder for each Mass Downloader tag search", isOn: $settings.createSubfolderForBatch)
            } header: {
                Text("Download Location")
            }

            Section {
                Picker("Filename Style", selection: $settings.filenamePreset) {
                    ForEach(FilenameFormatPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                if settings.filenamePreset == .custom {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Custom Template (e.g. {md5} or {artist}_{id})", text: $settings.customFilenameTemplate)
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 4) {
                            Text("Insert token:")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            ForEach(availableTokens, id: \.self) { token in
                                Button(token) {
                                    if settings.customFilenameTemplate.isEmpty {
                                        settings.customFilenameTemplate = token
                                    } else {
                                        settings.customFilenameTemplate += "_\(token)"
                                    }
                                }
                                .controlSize(.mini)
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                HStack {
                    Text("Example Filename:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.sampleFilenamePreview)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                }
            } header: {
                Text("Filename Format")
            } footer: {
                Text("Defaults to the image's MD5 hash ({md5}.{ext}). Used by both Quick Save (⌘S) and the Mass Downloader.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Mass Downloader Behavior") {
                Toggle("Skip files that already exist on disk", isOn: $settings.skipExistingFiles)

                Picker("Simultaneous Downloads", selection: $settings.maxConcurrentDownloads) {
                    Text("2 files at a time").tag(2)
                    Text("4 files at a time (Recommended)").tag(4)
                    Text("6 files at a time").tag(6)
                    Text("8 files at a time").tag(8)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 3: Pool Folders & Naming

    private var poolFoldersTab: some View {
        Form {
            Section {
                Picker("Filename Options", selection: $settings.followedPoolFilenameStyle) {
                    ForEach(FollowedPoolFilenameStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                HStack {
                    Text("Example Page Filename:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.followedPoolFilenameStyle.samplePreview)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                }
            } header: {
                Text("Followed Pool Quick-Save Filename Format")
            } footer: {
                Text("New pool pages quick-saved from Followed Pools are named using their 3-digit zero-padded page number in the pool (001, 002, 003, …).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if settings.followedPools.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No Followed Pools Yet")
                            .font(.subheadline.weight(.semibold))
                        Text("Follow any pool in the Pool Browser or Followed Pools tab to assign it a designated folder on your Mac.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(settings.followedPools) { sub in
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(sub.formattedName)
                                        .font(.body.weight(.semibold))
                                        .lineLimit(1)
                                    Text("#\(sub.poolId)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                if let folderPath = sub.assignedFolderPath, !folderPath.isEmpty {
                                    HStack(spacing: 4) {
                                        Image(systemName: "folder.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.cyan)
                                        Text(folderPath)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                } else {
                                    HStack(spacing: 4) {
                                        Image(systemName: "folder.badge.questionmark")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                        Text("No folder assigned")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            Spacer()

                            if let folderURL = sub.assignedFolderURL,
                               FileManager.default.fileExists(atPath: folderURL.path) {
                                Button {
                                    NSWorkspace.shared.open(folderURL)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .help("Open assigned folder in Finder")
                            }

                            Button(sub.hasAssignedFolder ? "Reselect Folder…" : "Select Folder…") {
                                settings.promptAndAssignFolder(forPoolId: sub.poolId)
                            }

                            if sub.hasAssignedFolder {
                                Button(role: .destructive) {
                                    settings.setAssignedFolder(path: nil, forPoolId: sub.poolId)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Clear assigned folder")
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            } header: {
                Text("Followed Pool Folder Assignments (\(settings.followedPools.count))")
            } footer: {
                Text("Assigning a folder lets you quick-save new pages from that pool with one click directly into its designated folder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 4: Tag Folders

    private var tagFoldersTab: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Filename Style")
                            .font(.body.weight(.medium))
                        Text(settings.filenamePreset.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Change in Downloader…") {
                        settings.selectedSettingsTab = 1
                    }
                }

                HStack {
                    Text("Example Post Filename:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.sampleFilenamePreview)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                }
            } header: {
                Text("Followed Tag Quick-Save Filename Format")
            } footer: {
                Text("Posts quick-saved from Followed Tags use the filename format configured in the Downloader tab.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if settings.followedTags.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No Followed Tags Yet")
                            .font(.subheadline.weight(.semibold))
                        Text("Follow any artist, character, or tag combination in the Followed Tags tab to assign it a designated folder on your Mac.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(settings.followedTags) { sub in
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(sub.query)
                                    .font(.body.weight(.semibold))
                                    .lineLimit(1)

                                if let folderPath = sub.assignedFolderPath, !folderPath.isEmpty {
                                    HStack(spacing: 4) {
                                        Image(systemName: "folder.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.cyan)
                                        Text(folderPath)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                } else {
                                    HStack(spacing: 4) {
                                        Image(systemName: "folder.badge.questionmark")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                        Text("No folder assigned")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            Spacer()

                            if let folderURL = sub.assignedFolderURL,
                               FileManager.default.fileExists(atPath: folderURL.path) {
                                Button {
                                    NSWorkspace.shared.open(folderURL)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .help("Open assigned folder in Finder")
                            }

                            Button(sub.hasAssignedFolder ? "Reselect Folder…" : "Select Folder…") {
                                settings.promptAndAssignFolder(forTagSubscriptionId: sub.id)
                            }

                            if sub.hasAssignedFolder {
                                Button(role: .destructive) {
                                    settings.setAssignedFolder(path: nil, forTagSubscriptionId: sub.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Clear assigned folder")
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            } header: {
                Text("Followed Tag Folder Assignments (\(settings.followedTags.count))")
            } footer: {
                Text("Assigning a folder lets you quick-save posts from that followed tag with one click directly into its designated folder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 5: Blacklist

    private var blacklistTab: some View {
        Form {
            Section {
                Toggle("Enable Tag Blacklist", isOn: $settings.blacklistEnabled)

                HStack(spacing: 8) {
                    TextField(
                        "Add tag or rule (e.g., gore, feral rating:e, type:webm)…",
                        text: $blacklistInput
                    )
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        submitBlacklistInput()
                    }

                    Button("Add") {
                        submitBlacklistInput()
                    }
                    .disabled(blacklistInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !blacklistAutocomplete.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text("Suggestions:")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            ForEach(blacklistAutocomplete) { suggestion in
                                Button {
                                    applyBlacklistAutocomplete(suggestion)
                                } label: {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(suggestion.categoryColor)
                                            .frame(width: 6, height: 6)
                                        Text(suggestion.name)
                                            .font(.caption)
                                    }
                                }
                                .controlSize(.small)
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            } header: {
                Text("Tag Blacklist")
            } footer: {
                Text("Posts matching any rule are hidden across Browse, Favorites, Followed Tags, and Pools. Supports single tags (tag_name), multi-tag rules (tag1 tag2), exclusions (tag1 -tag2), ratings (rating:e), and file types (type:webm). Separate multiple entries with commas.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if settings.blacklistedTags.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No Blacklisted Tags Yet")
                            .font(.subheadline.weight(.semibold))
                        Text("Add tags above or click any tag pill in the Post Inspector and choose \"Add to Blacklist\".")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(settings.blacklistedTags, id: \.self) { rule in
                        HStack(spacing: 10) {
                            Image(systemName: settings.blacklistEnabled ? "eye.slash.fill" : "eye.slash")
                                .font(.caption)
                                .foregroundStyle(settings.blacklistEnabled ? .orange : .secondary)

                            Text(rule)
                                .font(.body.monospaced())
                                .foregroundStyle(settings.blacklistEnabled ? .primary : .secondary)
                                .lineLimit(1)

                            Spacer()

                            Button(role: .destructive) {
                                settings.removeBlacklistedTag(rule)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Remove \"\(rule)\" from blacklist")
                        }
                        .padding(.vertical, 2)
                    }

                    HStack {
                        Spacer()
                        Button("Clear All Blacklisted Tags", role: .destructive) {
                            settings.clearBlacklist()
                        }
                    }
                }
            } header: {
                Text("Blacklisted Tags & Rules (\(settings.blacklistedTags.count))")
            }
        }
        .formStyle(.grouped)
        .task(id: blacklistInput) {
            await loadBlacklistAutocomplete(for: blacklistInput)
        }
    }

    private func submitBlacklistInput() {
        let added = settings.addBlacklistedTags(from: blacklistInput)
        if added > 0 || !blacklistInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blacklistInput = ""
            blacklistAutocomplete = []
        }
    }

    private func applyBlacklistAutocomplete(_ suggestion: AutocompleteTag) {
        let trimmed = blacklistInput.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts = trimmed.components(separatedBy: ",")
        if parts.isEmpty {
            blacklistInput = suggestion.name
        } else {
            let lastSegment = parts.removeLast()
            var words = lastSegment.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            if words.isEmpty {
                words.append(suggestion.name)
            } else {
                let lastWord = words.removeLast()
                let prefix = lastWord.hasPrefix("-") ? "-" : ""
                words.append(prefix + suggestion.name)
            }
            parts.append(words.joined(separator: " "))
            blacklistInput = parts.joined(separator: ", ")
        }
        blacklistAutocomplete = []
    }

    private func loadBlacklistAutocomplete(for input: String) async {
        let lastSegment = input.components(separatedBy: ",").last ?? ""
        let rawToken = lastSegment.split(separator: " ", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        var prefix = rawToken
        if prefix.hasPrefix("-") {
            prefix.removeFirst()
        }
        guard prefix.count >= 2, !prefix.contains(":") else {
            blacklistAutocomplete = []
            return
        }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        if let results = try? await E621APIClient.shared.autocompleteTags(prefix: prefix),
           !Task.isCancelled {
            blacklistAutocomplete = Array(results.prefix(6))
        }
    }

    // MARK: - Tab 6: Data & Backup

    private var dataBackupTab: some View {
        Form {
            Section("Current Saved Data") {
                LabeledContent("Followed Tags & Artists") {
                    Text("\(settings.followedTags.count)")
                        .font(.body.monospacedDigit().weight(.semibold))
                }
                LabeledContent("Followed Pools") {
                    Text("\(settings.followedPools.count)")
                        .font(.body.monospacedDigit().weight(.semibold))
                }
                LabeledContent("Pinned Sidebar Tag Searches") {
                    Text("\(settings.savedSearches.count)")
                        .font(.body.monospacedDigit().weight(.semibold))
                }
                LabeledContent("Blacklisted Tags & Rules") {
                    Text("\(settings.blacklistedTags.count)")
                        .font(.body.monospacedDigit().weight(.semibold))
                }
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Export Tags & Pools Backup (.json)")
                            .font(.body.weight(.medium))
                        Text("Saves all followed tags, followed pools, blacklisted tags, upload history baselines, and pinned sidebar searches to a portable JSON file.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        performExport()
                    } label: {
                        Label("Export to File…", systemImage: "square.and.arrow.up")
                    }
                }
            } header: {
                Text("Export")
            }

            Section {
                Picker("When Importing", selection: $importMode) {
                    ForEach(DataImportMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Import Tags & Pools Backup (.json)")
                            .font(.body.weight(.medium))
                        Text(
                            importMode == .merge
                                ? "Merges imported tags, pools, blacklisted tags, and saved searches with your existing list without removing current items."
                                : "Replaces your current followed tags, followed pools, blacklisted tags, and saved searches with the imported file."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        performImport()
                    } label: {
                        Label("Import from File…", systemImage: "square.and.arrow.down")
                    }
                }

                if let msg = backupStatusMessage {
                    HStack(spacing: 6) {
                        Image(systemName: backupStatusSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(backupStatusSucceeded ? .green : .red)
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(backupStatusSucceeded ? .green : .red)
                    }
                }
            } header: {
                Text("Import")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Actions

    private func testAuthentication() {
        isTestingAuth = true
        authTestMessage = nil
        Task {
            do {
                _ = try await E621APIClient.shared.verifyCredentials()
                await MainActor.run {
                    isTestingAuth = false
                    authTestSucceeded = true
                    authTestMessage = "Authenticated as \(settings.username)!"
                }
            } catch {
                await MainActor.run {
                    isTestingAuth = false
                    authTestSucceeded = false
                    authTestMessage = error.localizedDescription
                }
            }
        }
    }

    private func chooseDownloadDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Select Download Folder"
        if panel.runModal() == .OK, let url = panel.url {
            settings.downloadDirectoryPath = url.path
        }
    }

    private func performExport() {
        guard let result = settings.exportTagsAndPoolsInteractive() else { return }
        switch result {
        case .success(let url):
            backupStatusSucceeded = true
            backupStatusMessage = "Exported to \(url.lastPathComponent)"
        case .failure(let error):
            backupStatusSucceeded = false
            backupStatusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func performImport() {
        guard let result = settings.importTagsAndPoolsInteractive(mode: importMode) else { return }
        switch result {
        case .success(let summary):
            backupStatusSucceeded = true
            backupStatusMessage = summary.statusDescription
        case .failure(let error):
            backupStatusSucceeded = false
            backupStatusMessage = "Import failed: \(error.localizedDescription)"
        }
    }
}
