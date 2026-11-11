import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    var onDismiss: (() -> Void)? = nil

    @ViewState private var isTestingAuth = false
    @ViewState private var authTestMessage: String?
    @ViewState private var authTestSucceeded: Bool = false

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
        .frame(width: 560, height: onDismiss != nil ? 500 : 460)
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
            }

            Section("Video & Media Playback") {
                Toggle("Mute videos by default when viewing a post", isOn: $settings.muteVideosByDefault)

                Toggle("Play videos (.webm / .mp4) in thumbnail on hover", isOn: $settings.playVideoOnThumbnailHover)

                if settings.playVideoOnThumbnailHover {
                    Toggle("Mute audio during thumbnail hover playback", isOn: $settings.muteHoverVideoPreview)
                }

                Toggle("Autoplay animated GIFs in thumbnails while browsing", isOn: $settings.autoplayGifsInThumbnails)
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
}
