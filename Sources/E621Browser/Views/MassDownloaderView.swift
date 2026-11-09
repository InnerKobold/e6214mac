import SwiftUI
import AppKit

struct MassDownloaderView: View {
    @ObservedObject var downloaderVM: MassDownloaderViewModel
    @ObservedObject var browserVM: BrowserViewModel
    @ObservedObject var settings = AppSettings.shared

    @FocusState private var isTagFieldFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LiquidGlassCanvasBackground()

            VStack(spacing: 12) {
                configurationHeader
                    .liquidGlassPanel(cornerRadius: 16, tint: .cyan, tintOpacity: 0.04)

                settingsSummaryBar
                    .liquidGlassPanel(cornerRadius: 14, tint: .blue, tintOpacity: 0.03, shadowRadius: 8)

                progressSection
                    .liquidGlassPanel(cornerRadius: 14, tint: .green, tintOpacity: 0.03, shadowRadius: 8)

                queueListArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .liquidGlassPanel(cornerRadius: 16)
            }
            .padding(14)

            if !downloaderVM.autocompleteSuggestions.isEmpty && isTagFieldFocused {
                autocompleteDropdown
                    .padding(.leading, 32)
                    .padding(.top, 102)
            }
        }
    }

    // MARK: - Top Search & Batch Configuration

    private var configurationHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mass Tag Downloader", systemImage: "arrow.down.to.line.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.primary)

                Spacer()

                if !browserVM.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        downloaderVM.tagQuery = browserVM.searchText
                        downloaderVM.ratingFilter = browserVM.ratingFilter
                        downloaderVM.sortOrder = browserVM.sortOrder
                    } label: {
                        Label("Use Current Browse Search", systemImage: "arrow.uturn.down")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
                }
            }

            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "tag.fill")
                        .foregroundStyle(.cyan)

                    TextField(
                        "Enter e621 tags to mass download (e.g., wolf solo rating:s order:score)…",
                        text: $downloaderVM.tagQuery
                    )
                    .textFieldStyle(.plain)
                    .focused($isTagFieldFocused)
                    .disabled(downloaderVM.isRunning)
                    .onSubmit {
                        if !downloaderVM.isRunning {
                            downloaderVM.startBatchDownload()
                        }
                    }
                    .onChange(of: downloaderVM.tagQuery) { _, newValue in
                        downloaderVM.updateAutocomplete(for: newValue)
                    }

                    if !downloaderVM.tagQuery.isEmpty && !downloaderVM.isRunning {
                        Button {
                            downloaderVM.tagQuery = ""
                            downloaderVM.autocompleteSuggestions = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .liquidGlassCapsule(isActive: isTagFieldFocused, tint: .cyan)

                if downloaderVM.isRunning {
                    Button {
                        downloaderVM.cancelBatchDownload()
                    } label: {
                        Label("Stop Download", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .red, isProminent: true))
                } else {
                    Button {
                        downloaderVM.startBatchDownload()
                    } label: {
                        Label("Start Mass Download", systemImage: "arrow.down.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, isProminent: true))
                }
            }

            HStack(spacing: 14) {
                if settings.host == .e621 {
                    Picker("Rating:", selection: $downloaderVM.ratingFilter) {
                        ForEach(PostRatingFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .controlSize(.small)
                    .frame(width: 195)
                    .disabled(downloaderVM.isRunning)
                }

                Picker("Sort:", selection: $downloaderVM.sortOrder) {
                    ForEach(PostSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .controlSize(.small)
                .frame(width: 170)
                .disabled(downloaderVM.isRunning)

                Picker("Max Files:", selection: $downloaderVM.maxPostsLimit) {
                    Text("25 files").tag(25)
                    Text("50 files").tag(50)
                    Text("100 files").tag(100)
                    Text("200 files").tag(200)
                    Text("320 files (1 page)").tag(320)
                    Text("500 files").tag(500)
                    Text("1,000 files").tag(1000)
                    Divider()
                    Text("No Limit (All Matching)").tag(0)
                }
                .controlSize(.small)
                .frame(width: 205)
                .disabled(downloaderVM.isRunning)

                Stepper("Start Page: \(downloaderVM.startPage)", value: $downloaderVM.startPage, in: 1...750)
                    .font(.caption)
                    .disabled(downloaderVM.isRunning)

                Spacer()
            }
        }
        .padding(14)
    }

    // MARK: - Active Downloader Settings Banner

    private var settingsSummaryBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Download Location")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(settings.downloadDirectoryPath)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Divider()
                .frame(height: 24)

            HStack(spacing: 6) {
                Image(systemName: "doc.badge.gearshape")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Filename Format")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text("Example: \(settings.sampleFilenamePreview)")
                        .font(.caption.monospaced())
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                let urlToOpen = downloaderVM.activeTargetFolderURL ?? settings.downloadDirectoryURL
                NSWorkspace.shared.open(urlToOpen)
            } label: {
                Label("Open in Finder", systemImage: "folder")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .blue))

            Button {
                settings.selectedSettingsTab = 1
                browserVM.showSettingsSheet = true
            } label: {
                Label("Downloader Settings…", systemImage: "slider.horizontal.3")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Progress Bar & Counters

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(downloaderVM.statusHeadline)
                    .font(.callout.weight(.medium))

                Spacer()

                HStack(spacing: 12) {
                    Label("\(downloaderVM.downloadedCount) Saved", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)

                    Label("\(downloaderVM.skippedCount) Skipped", systemImage: "arrow.uturn.right.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    if downloaderVM.failedCount > 0 {
                        Label("\(downloaderVM.failedCount) Failed", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                    }

                    Text(downloaderVM.formattedBytesDownloaded)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .liquidGlassCapsule(isActive: false)
                }
            }

            ProgressView(value: downloaderVM.progressFraction)
                .progressViewStyle(.linear)
                .tint(.cyan)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Queue Items List

    private var queueListArea: some View {
        Group {
            if downloaderVM.items.isEmpty {
                ContentUnavailableView(
                    "Mass Downloader Ready",
                    systemImage: "arrow.down.to.line.compact",
                    description: Text("Enter any tag search above (e.g., an artist, character, or fav:\(settings.username.isEmpty ? "username" : settings.username)) and click Start Mass Download.\nFiles are named using their MD5 hash by default, configurable in Downloader Settings.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(downloaderVM.items) { item in
                            HStack(spacing: 12) {
                                Color.clear
                                    .frame(width: 44, height: 44)
                                    .overlay {
                                        RemoteImageView(url: item.post.resolvedPreviewURL, contentMode: .fill)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(Color.white.opacity(0.25), lineWidth: 0.8)
                                    )

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(item.targetFilename)
                                            .font(.callout.monospaced().weight(.medium))
                                            .lineLimit(1)

                                        Text("#\(item.post.id)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .liquidGlassCapsule(isActive: false)
                                    }

                                    Text("by \(item.post.artistSummary) • \(item.post.dimensionsText) • \(item.post.formattedFileSize)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                statusBadge(for: item.status)

                                Button {
                                    browserVM.selectedPost = item.post
                                } label: {
                                    Image(systemName: "info.circle")
                                }
                                .buttonStyle(.borderless)
                                .help("Inspect post details")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlassPanel(cornerRadius: 12, useMaterial: false)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    @ViewBuilder
    private func statusBadge(for status: BatchDownloadItemStatus) -> some View {
        switch status {
        case .queued:
            Text("Queued")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .liquidGlassCapsule(isActive: false)
        case .downloading:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("Downloading…")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.cyan)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .liquidGlassCapsule(isActive: true, tint: .cyan)
        case .saved(let fileURL):
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            } label: {
                Label("Saved", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .liquidGlassCapsule(isActive: true, tint: .green)
            }
            .buttonStyle(.plain)
            .help("Click to reveal in Finder")
        case .skippedExists(let fileURL):
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            } label: {
                Label("Exists", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .liquidGlassCapsule(isActive: false)
            }
            .buttonStyle(.plain)
            .help("Already on disk — click to reveal in Finder")
        case .failed(let reason):
            Label("Failed", systemImage: "exclamationmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .liquidGlassCapsule(isActive: true, tint: .red)
                .help(reason)
        }
    }

    private var autocompleteDropdown: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(downloaderVM.autocompleteSuggestions) { suggestion in
                Button {
                    downloaderVM.applyAutocompleteTag(suggestion)
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(suggestion.categoryColor)
                            .frame(width: 7, height: 7)
                        Text(suggestion.name)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.primary)
                        if let antecedent = suggestion.antecedentName {
                            Text("← \(antecedent)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(suggestion.postCount)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().opacity(0.3)
            }
        }
        .frame(width: 360)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .liquidGlassPanel(cornerRadius: 12, tint: .cyan, tintOpacity: 0.05, shadowRadius: 18)
    }
}
