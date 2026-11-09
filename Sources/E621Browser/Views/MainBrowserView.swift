import SwiftUI

struct MainBrowserView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var settings = AppSettings.shared
    @StateObject private var massDownloaderVM = MassDownloaderViewModel()
    @ViewState private var showInspector: Bool = true
    @ViewState private var hoveredPostId: Int? = nil
    @FocusState private var isSearchFieldFocused: Bool

    var body: some View {
        NavigationSplitView {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 260)
        } detail: {
            HSplitView {
                Group {
                    if viewModel.sidebarSelection == .massDownloader {
                        MassDownloaderView(downloaderVM: massDownloaderVM, browserVM: viewModel)
                    } else {
                        centerFeedColumn
                    }
                }
                .frame(minWidth: 440, maxWidth: .infinity, maxHeight: .infinity)

                if showInspector {
                    if let selected = viewModel.selectedPost {
                        PostDetailInspectorView(post: selected, viewModel: viewModel)
                            .frame(minWidth: 340, idealWidth: 430, maxWidth: 640)
                    } else {
                        ContentUnavailableView(
                            "No Post Selected",
                            systemImage: "photo.on.rectangle.angled",
                            description: Text("Click any upload in the grid to inspect full media, tags, and favorite options.")
                        )
                        .frame(minWidth: 320, idealWidth: 380, maxWidth: 500)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("Host", selection: $settings.host) {
                    Text("e621").tag(E621Host.e621)
                    Text("e926 (Safe)").tag(E621Host.e926)
                }
                .pickerStyle(.segmented)
                .frame(width: 145)
                .onChange(of: settings.host) { _, _ in
                    viewModel.performSearch()
                }
                .help("Switch between e621.net and e926.net")

                HStack(spacing: 4) {
                    Image(systemName: "square.grid.3x3")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: $viewModel.thumbnailSize, in: 130...300)
                        .frame(width: 85)
                }
                .help("Adjust thumbnail grid size")

                Button {
                    Task { await viewModel.loadPosts(resetPage: false) }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: [.command])
                .help("Refresh current page (⌘R)")

                Button {
                    viewModel.showSettingsSheet = true
                } label: {
                    Label("Account & Settings", systemImage: settings.hasCredentials ? "person.crop.circle.badge.checkmark" : "person.crop.circle.badge.exclamationmark")
                }
                .help("Configure e621 Username & API Key")

                Button {
                    withAnimation(.snappy) {
                        showInspector.toggle()
                    }
                } label: {
                    Label("Toggle Inspector", systemImage: "sidebar.right")
                }
                .help("Show or hide Post Inspector")
            }
        }
        .sheet(isPresented: $viewModel.showSettingsSheet) {
            SettingsView(onDismiss: {
                viewModel.showSettingsSheet = false
                if case .favorites = viewModel.sidebarSelection {
                    Task { await viewModel.loadPosts(resetPage: true) }
                }
            })
        }
        .task {
            await viewModel.ensureInitialLoad()
        }
        .overlay(alignment: .bottom) {
            if let toast = viewModel.statusToast {
                Text(toast)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.82), in: Capsule())
                    .shadow(radius: 8)
                    .padding(.bottom, 50)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Sidebar

    private var sidebarContent: some View {
        List(selection: $viewModel.sidebarSelection) {
            Section("Explore") {
                NavigationLink(value: SidebarDestination.browse) {
                    Label("Browse Uploads", systemImage: "square.grid.2x2")
                }

                NavigationLink(value: SidebarDestination.favorites) {
                    HStack {
                        Label("My Favorites", systemImage: "heart.fill")
                        Spacer()
                        if !settings.hasCredentials {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink(value: SidebarDestination.massDownloader) {
                    HStack {
                        Label("Mass Downloader", systemImage: "arrow.down.to.line.circle.fill")
                        Spacer()
                        if massDownloaderVM.isRunning {
                            ProgressView()
                                .controlSize(.mini)
                        }
                    }
                }
            }

            Section("Saved Tag Searches") {
                ForEach(settings.savedSearches, id: \.self) { query in
                    NavigationLink(value: SidebarDestination.savedSearch(query)) {
                        Label(query, systemImage: "tag")
                            .lineLimit(1)
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            settings.toggleSavedSearch(query)
                        } label: {
                            Label("Remove Saved Search", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                Button {
                    viewModel.showSettingsSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(settings.hasCredentials ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(settings.hasCredentials ? settings.username : "Not Signed In")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(settings.hasCredentials ? "API Key Active" : "Click to set API Key")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "gearshape")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(.regularMaterial)
        }
    }

    // MARK: - Center Feed Column

    private var centerFeedColumn: some View {
        VStack(spacing: 0) {
            searchAndFilterHeader
            Divider()

            ZStack(alignment: .topLeading) {
                mainGridArea

                // Autocomplete Floating Dropdown
                if !viewModel.autocompleteSuggestions.isEmpty && isSearchFieldFocused {
                    autocompleteOverlay
                        .padding(.leading, 14)
                        .padding(.top, 4)
                }
            }

            Divider()
            paginationFooter
        }
    }

    private var searchAndFilterHeader: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField(
                        viewModel.sidebarSelection == .favorites
                            ? "Filter within your favorites (e.g., wolf rating:s)…"
                            : "Search e621 tags (e.g., canine solo order:score)…",
                        text: $viewModel.searchText
                    )
                    .textFieldStyle(.plain)
                    .focused($isSearchFieldFocused)
                    .onSubmit {
                        viewModel.performSearch()
                    }
                    .onChange(of: viewModel.searchText) { _, newValue in
                        viewModel.updateAutocomplete(for: newValue)
                    }

                    if !viewModel.searchText.isEmpty {
                        Button {
                            viewModel.searchText = ""
                            viewModel.autocompleteSuggestions = []
                            viewModel.performSearch()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )

                Button("Search") {
                    viewModel.performSearch()
                }
                .buttonStyle(.borderedProminent)

                Button {
                    massDownloaderVM.tagQuery = viewModel.effectiveQuery
                    massDownloaderVM.ratingFilter = viewModel.ratingFilter
                    massDownloaderVM.sortOrder = viewModel.sortOrder
                    viewModel.sidebarSelection = .massDownloader
                } label: {
                    Image(systemName: "arrow.down.to.line")
                }
                .help("Open Mass Downloader with current search tags")

                if !viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let isSaved = settings.isSavedSearch(viewModel.searchText)
                    Button {
                        settings.toggleSavedSearch(viewModel.searchText)
                    } label: {
                        Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    }
                    .help(isSaved ? "Remove from Saved Searches" : "Save current tag query to Sidebar")
                }
            }

            HStack(spacing: 10) {
                if settings.host == .e621 {
                    HStack(spacing: 4) {
                        Text("Rating:")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        ForEach(PostRatingFilter.allCases) { filter in
                            Button {
                                viewModel.ratingFilter = filter
                                viewModel.performSearch()
                            } label: {
                                Text(filter.rawValue)
                                    .font(.caption.weight(viewModel.ratingFilter == filter ? .semibold : .regular))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        viewModel.ratingFilter == filter
                                            ? Color.accentColor.opacity(0.2)
                                            : Color.secondary.opacity(0.08),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    Label("e926 Safe Mode Active", systemImage: "checkmark.shield.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                }

                Spacer()

                Picker("Sort", selection: $viewModel.sortOrder) {
                    ForEach(PostSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .controlSize(.small)
                .frame(width: 165)
                .onChange(of: viewModel.sortOrder) { _, _ in
                    viewModel.performSearch()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var autocompleteOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(viewModel.autocompleteSuggestions) { suggestion in
                Button {
                    viewModel.applyAutocompleteTag(suggestion)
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider()
            }
        }
        .frame(width: 340)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.primary.opacity(0.15), lineWidth: 1)
        )
        .shadow(radius: 10)
    }

    private var mainGridArea: some View {
        Group {
            if viewModel.isLoading && viewModel.posts.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Loading posts from \(settings.host.rawValue)…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.errorMessage, viewModel.posts.isEmpty {
                ContentUnavailableView {
                    Label("Unable to Load Posts", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    HStack(spacing: 10) {
                        Button("Retry") {
                            Task { await viewModel.loadPosts(resetPage: false) }
                        }
                        if !settings.hasCredentials {
                            Button("Open Settings (⌘,)") {
                                viewModel.showSettingsSheet = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            } else if viewModel.posts.isEmpty {
                ContentUnavailableView(
                    "No Posts Found",
                    systemImage: "magnifyingglass",
                    description: Text("No uploads matched \"\(viewModel.effectiveQuery)\".")
                )
            } else {
                ScrollView {
                    if let error = viewModel.errorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(error)
                                .font(.caption)
                            Spacer()
                            Button("Dismiss") {
                                viewModel.errorMessage = nil
                            }
                            .font(.caption)
                        }
                        .padding(8)
                        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                    }

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: viewModel.thumbnailSize, maximum: viewModel.thumbnailSize + 50), spacing: 16)],
                        spacing: 16
                    ) {
                        ForEach(viewModel.posts) { post in
                            PostThumbnailCard(
                                post: post,
                                isSelected: viewModel.selectedPost?.id == post.id,
                                isHovered: hoveredPostId == post.id,
                                isFavoriting: viewModel.favoritingPostIds.contains(post.id),
                                onHoverChanged: { hovering in
                                    if hovering {
                                        hoveredPostId = post.id
                                    } else if hoveredPostId == post.id {
                                        hoveredPostId = nil
                                    }
                                },
                                onSelect: {
                                    viewModel.selectedPost = post
                                    if !showInspector {
                                        showInspector = true
                                    }
                                },
                                onToggleFavorite: {
                                    viewModel.toggleFavorite(for: post)
                                },
                                onQuickDownload: {
                                    viewModel.downloadPost(post, promptForLocation: false)
                                },
                                onSaveAs: {
                                    viewModel.downloadPost(post, promptForLocation: true)
                                }
                            )
                            .zIndex(hoveredPostId == post.id ? 100 : (viewModel.selectedPost?.id == post.id ? 10 : 0))
                        }
                    }
                    .padding(26)
                    .onHover { insideGrid in
                        if !insideGrid {
                            hoveredPostId = nil
                        }
                    }
                }
            }
        }
    }

    private var paginationFooter: some View {
        HStack {
            Text("Query: \(viewModel.effectiveQuery.isEmpty ? "(latest uploads)" : viewModel.effectiveQuery)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            if viewModel.isLoading {
                ProgressView()
                    .controlSize(.small)
                    .padding(.trailing, 6)
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.previousPage()
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .disabled(viewModel.currentPage <= 1 || viewModel.isLoading)
                .keyboardShortcut("[", modifiers: [.command])

                Text("Page \(viewModel.currentPage)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 6)

                Button {
                    viewModel.nextPage()
                } label: {
                    Label("Next", systemImage: "chevron.right")
                }
                .disabled(viewModel.posts.isEmpty || viewModel.isLoading)
                .keyboardShortcut("]", modifiers: [.command])
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
