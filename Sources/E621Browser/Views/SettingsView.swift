import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    var onDismiss: (() -> Void)? = nil

    @ViewState private var isTestingAuth = false
    @ViewState private var authTestMessage: String?
    @ViewState private var authTestSucceeded: Bool = false

    var body: some View {
        VStack(spacing: 0) {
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

                    Picker("Posts Per Page", selection: $settings.postsPerPage) {
                        Text("40 posts").tag(40)
                        Text("75 posts (Default)").tag(75)
                        Text("120 posts").tag(120)
                        Text("200 posts").tag(200)
                    }

                    Toggle("Default to Sample Resolution in Viewer (Faster loading)", isOn: $settings.useSampleForViewing)
                }

                Section("Downloads") {
                    HStack {
                        TextField("Download Folder", text: $settings.downloadDirectoryPath)
                            .textFieldStyle(.roundedBorder)

                        Button("Choose…") {
                            chooseDownloadDirectory()
                        }
                    }
                }
            }
            .formStyle(.grouped)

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
        .frame(width: 520, height: onDismiss != nil ? 470 : 430)
    }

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
        panel.prompt = "Select Download Folder"
        if panel.runModal() == .OK, let url = panel.url {
            settings.downloadDirectoryPath = url.path
        }
    }
}
