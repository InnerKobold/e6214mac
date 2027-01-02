# e621 Browser for macOS

A native macOS application built with SwiftUI & AppKit for browsing uploads on **e621.net** / **e926.net**, inspecting categorized tags, playing video/GIF posts, following tag & pool upload history in the background, batch-downloading pools and tag searches, and managing your account Favorites.

---

## Releases

### Latest Release: **v1.10.5**
- **GitHub Release Page**: [Release v1.10.5](https://github.com/InnerKobold/e6214mac/releases/tag/v1.10.5)
- **Standalone macOS App Bundle**: [`E621Browser.app`](./E621Browser.app)
- **Downloadable `.app` Archive (Recommended for Browser Download)**: [`E621Browser-macOS.zip`](./E621Browser-macOS.zip) *(extract to get `E621Browser.app` with executable permissions preserved)*

#### What's New in v1.10.5
- **Saved Pool Browser Scroll Position**: Returning to the **Pool Browser** list after viewing a pool now restores your exact place on the page instead of jumping back to the top (while searches, filters, sorting, and page turns still cleanly scroll to the top).

#### What's New in v1.10.4
- **Followed Tags Context Menu Quick Save Fix**: Right-clicking a post in **Followed Tags** and selecting **Quick Save to Downloads** now saves directly to your Downloads folder without prompting to assign a tag folder; if the followed tag already has a designated folder assigned, a separate **Quick Save to `<Folder>`** option appears alongside it.

#### What's New in v1.10.3
- **Unobscured Top of Inspector Images & Floating Bottom Controls**: Replaced `VSplitView` (`NSSplitView`, which expanded 52pt under the macOS toolbar) with a safe-area-respecting SwiftUI vertical split (`GeometryReader` + `VStack` + draggable divider with persisted preview height), and restored the floating bottom zoom/Sample-Original capsule in `PostMediaViewer` so tall portrait images get maximum vertical space.
- **Scroll-to-Top on Every New Search & Page Turn**: Replaced zero-height `ScrollViewReader.scrollTo` anchors with explicit `VStack` + `scrollResetToken` identity resets on `MainBrowserView` and `PoolBrowserView` grids so new tag searches, filter/sort changes, and page switches always start cleanly at the top of the thumbnail list.

#### What's New in v1.10.2
- **Consistent Panel Widths Across All Tabs**: Replaced `HSplitView` with a `GeometryReader`-stabilized split layout and draggable inspector divider (`320–760pt`, double-click to reset) plus responsive `ViewThatFits` headers in **Followed Tags** and **Followed Pools**, so sidebar and thumbnail/inspector widths never shift when switching tabs.
- **Unobscured Tall Images in Post Inspector**: Offset `PostDetailInspectorView` below the macOS window toolbar using `NSWindow.contentLayoutRect`, removed `ScrollView` bleed at 100% zoom, and moved the zoom/resolution controls below the media viewport so tall images are never covered at the top or bottom.

#### What's New in v1.10.1
- **Persistent Browsing View Settings**: Thumbnail grid size, left sidebar visibility & width, right Post Inspector visibility & width, Grid/Gallery layout mode, browse rating filter, and main window size/position now persist across app quits and relaunches.
- **Compact Color-Coded Rating Buttons**: Redesigned the search bar rating filter into compact color-coded buttons — Green (`S`) for Safe, Yellow (`Q`) for Questionable, Red (`E`) for Explicit, and a split Green+Yellow (`S|Q`) button for Safe + Questionable — inside a responsive filter bar.

#### What's New in v1.10.0
- **Tag Blacklist & Live Filtering**: Add single tags, multi-tag AND rules, exclusions (`-tag`), ratings (`rating:e`), or file types (`type:webm`) to hide matching posts across Browse Uploads, My Favorites, Gallery View, Followed Tags, Followed Pools, and Pool Browser/Reader.
- **Dedicated "Blacklist" Settings Tab & Quick Controls**: Manage rules with live e621 tag autocomplete in **Settings (`⌘,`) → Blacklist**, toggle or inspect hidden post counts directly from the Browse header bar, one-click blacklist/unblacklist tags from the Post Inspector, and include blacklisted tags in JSON backup export/import.

#### What's New in v1.9.0
- **Followed Tag Designated Folders & Tag Folders Settings Tab**: Assign a local folder on your Mac to any followed tag, manage assignments in the new **Settings (`⌘,`) → Tag Folders** tab, and one-click Quick Save new posts, individual posts, or all displayed tag sections straight into their designated folders (preserved in JSON backup export/import).
- **Favorites Sorted by Recently Favorited**: **My Favorites** now fetches from e621's `/favorites.json` endpoint ordered by most recently favorited instead of inheriting Browse Uploads sorts, with a **Recently Favorited** / **Filtered Favorites** header indicator.
- **Double-Click Thumbnail to Favorite**: Double-clicking any post thumbnail toggles favorite with an animated heart burst (without delaying single-click selection), configurable via **Settings (`⌘,`) → Account & Browsing → Double-click post thumbnail to favorite**.

#### What's New in v1.8.1
- **Responsive Pool & Tag Section Headers**: Fixed pool and tag section header bars in **Followed Pools** and **Followed Tags** expanding vertically at narrower split-pane widths by adding single-line constraints and a responsive `ViewThatFits(in: .horizontal)` 1-row / 2-row layout.

#### What's New in v1.8.0
- **Followed Pool Designated Folders & 1-Click `000` Quick Save**: Assign a local folder on your Mac to any followed pool and quick-save newly added pool pages directly into that pool's designated folder with their 3-digit zero-padded page number (`001.ext`, `002.ext`, …).
- **Dedicated "Pool Folders" Options Tab**: Added a **Pool Folders** tab in **Settings (`⌘,`)** listing every followed pool and its associated folder (with buttons to select, reselect, open in Finder, or clear) plus a **Filename Options** dropdown supporting **Page Number Only (Default) — `001.ext`** and **Page Number + Post ID — `001_123456.ext`**.

#### What's New in v1.7.6
- **Per-Tag Sections in Followed Tags**: Posts from each followed tag or tag set are now grouped into dedicated section cards (matching Followed Pools), displaying the tag query, `+\(newCount) NEW POSTS` badge, post count, and baseline post ID.
- **Quick Save All to Selected Folder**: Added a **Quick Save All (`count`)…** button on every followed tag section card (plus in the top header bar and tag pill context menu) to batch-download all posts in a tag section or across all displayed sections directly into any chosen folder with live progress.

#### What's New in v1.7.5
- **e621 v2 API Support**: Updated the API client and models for e621's new v2 API format (`mode=extended` categorized tags including `Contributor`, top-level array/object JSON responses, nested `files` / `video` / `stats` / `has` containers).
- **Continuous Background Monitoring & Menu Bar Status Item**:
  - Low-power background monitor using kernel-coalesced timers (25% tolerance), automatic sleep/wake pausing, and Low Power Mode interval scaling.
  - Native macOS Menu Bar icon (`NSStatusItem`), top-level `Updates` menu, and toolbar badge showing unread counts with 1-click navigation to **Followed Tags → New Posts** and **Followed Pools → New Posts**.
  - Configurable setting to show or hide the unread badge on the macOS Dock icon.
- **Persistent "New Posts" Queues for Followed Tags & Pools**: New uploads for followed tags and new pages in followed pools stay in the **New Posts** view across app launches until you explicitly clear them (individually, per tag/pool, or all at once).
- **Dedicated Sequential Pool Downloader**: Downloads any pool's pages in strict numerical order (`001.ext`, `002.ext`, `003.ext`, …) into a folder automatically named after the pool.
- **Hover + `Space` Quick Look**: Hover over any post thumbnail card and press `Space` to smoothly expand a Finder-style Quick Look preview for images, animated GIFs, and videos.
- **Smooth Fullscreen Media Transitions**: Click images or GIFs in the right inspector tab to smoothly expand to fullscreen and collapse back on click or `Esc`, with auto-hiding HUD controls for fullscreen videos.
- **Gallery View Mode**: Switch between Grid View and full-stage Gallery View with filmstrip navigation and slideshow playback.
- **JSON Backup Export & Import**: Export and import your followed tags, followed pools, and saved tag searches (`.json`) with Merge or Replace modes.
- **Quality-of-Life Improvements**:
  - Automatic scroll-to-top when navigating between pages in post and pool grids.
  - Persistent last-used folder location in the `Save As…` dialog across launches.

---

## Features

- **Native macOS Split-View Interface**: Sidebar navigation for **Browse Uploads**, **My Favorites** (`fav:<username>`), **Followed Tags**, **Pool Browser**, **Followed Pools**, **Pool Downloader**, **Mass Downloader**, and **Saved Tag Searches**.
- **Tag Search & Live Autocomplete**: Real-time tag autocomplete via `/tags/autocomplete.json` with post counts and category color-coding, plus quick filters for **Rating** (`Safe`, `Questionable`, `Explicit`, `Safe + Questionable`) and **Sort Order** (`Newest`, `Hot`, `Highest Score`, `Most Favorited`, `Random`, `Oldest`).
- **One-Click Favoriting**: Add or remove posts from your e621 favorites (`POST /favorites.json` and `DELETE /favorites/{id}.json`) directly from thumbnail hover badges, Quick Look, the Post Inspector, or by pressing **`F`**.
- **Rich Post Inspector**:
  - Zoomable high-resolution image viewer with Sample / Original toggle and click-to-fullscreen animation.
  - Built-in playback for `.webm`, `.mp4`, and animated `.gif` uploads.
  - Color-coded tag pills grouped by category (*Artist, Contributor, Copyright, Character, Species, General, Lore, Meta*) with click actions to search, append (`+tag`), exclude (`-tag`), follow upload history, or bookmark.
  - Clickable Parent/Child post relationships and Pool links.
- **Local & Batch Media Downloading**:
  - Quick-save (`⌘S`) to your configured Downloads folder or `Save As…` (`⇧⌘S`) with customizable filename templates (`{md5}`, `{id}`, `{artist}`, `{character}`, etc.).
  - **Pool Downloader** for sequential `001.ext` page numbering inside `<Pool Name>` folders.
  - **Mass Downloader** for batch-downloading any tag search query.
- **Secure Credentials & Rate-Limited Client**: Stores your e621 API Key in the macOS Keychain, sends the required custom `User-Agent` header on all requests, and automatically throttles API calls to respect e621 rate limits.

## Building & Running from Source

### Option 1: Build `.app` Bundle & Launch
```bash
chmod +x build_app.sh
./build_app.sh
open E621Browser.app
```

### Option 2: Run via Swift Package Manager CLI
```bash
swift run --disable-sandbox
```

### Option 3: Open in Xcode
```bash
open Package.swift
```

## Setting Up Your e621 API Key (For Favoriting)

1. Log in to [e621.net](https://e621.net/users/home) → **Account** → **Manage API Access** and generate an API key.
2. In **e621 Browser**, press **`⌘,`** (or click the account badge at the bottom of the sidebar) to open **Settings**.
3. Enter your **e621 Username** and **API Key**, then click **Verify Credentials**.
