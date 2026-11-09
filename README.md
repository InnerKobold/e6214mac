# e621 Browser for macOS

A native macOS application built with SwiftUI for browsing uploads on **e621.net** / **e926.net**, inspecting categorized tags, playing video/GIF posts, downloading media, and managing your account Favorites.

## Features

- **Native macOS Split-View Interface**: Sidebar navigation for **Browse Uploads**, **My Favorites** (`fav:<username>`), and **Saved Tag Searches**.
- **Tag Search & Live Autocomplete**: Real-time tag autocomplete via `/tags/autocomplete.json` with post counts and category color-coding, plus quick filters for **Rating** (`Safe`, `Questionable`, `Explicit`, `Safe + Questionable`) and **Sort Order** (`Newest`, `Highest Score`, `Most Favorited`, `Random`, `Oldest`).
- **One-Click Favoriting**: Add or remove posts from your e621 favorites (`POST /favorites.json` and `DELETE /favorites/{id}.json`) directly from thumbnail hover badges, the Post Inspector, or by pressing **`F`**.
- **Rich Post Inspector**:
  - Zoomable high-resolution image viewer with Sample / Original toggle.
  - Built-in playback for `.webm`, `.mp4`, and animated `.gif` uploads.
  - Color-coded tag pills grouped by category (*Artist, Copyright, Character, Species, General, Lore, Meta*) with click actions to search, append (`+tag`), exclude (`-tag`), or bookmark.
  - Clickable Parent/Child post relationships and Pool links.
- **Local Media Downloading**: Quick-save (`⌘S`) to your configured Downloads folder or `Save As…` (`⇧⌘S`) with automatic artist & post ID filenames.
- **Secure Credentials & Rate-Limited Client**: Stores your e621 API Key in the macOS Keychain, sends the required custom `User-Agent` header on all requests, and automatically throttles API calls to respect e621 rate limits.

## Building & Running

### Option 1: Build `.app` Bundle & Launch
```bash
cd /Users/evanlands/.gemini/antigravity/scratch/E621Browser
chmod +x build_app.sh
./build_app.sh
open E621Browser.app
```

### Option 2: Run via Swift Package Manager CLI
```bash
cd /Users/evanlands/.gemini/antigravity/scratch/E621Browser
swift run --disable-sandbox
```

### Option 3: Open in Xcode
```bash
open /Users/evanlands/.gemini/antigravity/scratch/E621Browser/Package.swift
```

## Setting Up Your e621 API Key (For Favoriting)

1. Log in to [e621.net](https://e621.net/users/home) → **Account** → **Manage API Access** and generate an API key.
2. In **e621 Browser**, press **`⌘,`** (or click the account badge at the bottom of the sidebar) to open **Settings**.
3. Enter your **e621 Username** and **API Key**, then click **Verify Credentials**.
