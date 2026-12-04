import Foundation
import SwiftUI

// MARK: - API Host & Filters

enum E621Host: String, CaseIterable, Identifiable, Codable {
    case e621 = "e621.net"
    case e926 = "e926.net"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .e621: return "e621.net (All Ratings)"
        case .e926: return "e926.net (Safe Only)"
        }
    }

    var baseURL: URL {
        URL(string: "https://\(rawValue)")!
    }
}

enum PostRatingFilter: String, CaseIterable, Identifiable, Codable {
    case all = "All"
    case safe = "Safe"
    case questionable = "Questionable"
    case explicit = "Explicit"
    case safeQuestionable = "Safe + Questionable"

    var id: String { rawValue }

    var tagQuery: String? {
        switch self {
        case .all: return nil
        case .safe: return "rating:s"
        case .questionable: return "rating:q"
        case .explicit: return "rating:e"
        case .safeQuestionable: return "-rating:e"
        }
    }
}

enum PostSortOrder: String, CaseIterable, Identifiable, Codable {
    case newest = "Newest"
    case hot = "Hot"
    case score = "Highest Score"
    case favorites = "Most Favorited"
    case random = "Random"
    case oldest = "Oldest"

    var id: String { rawValue }

    var tagQuery: String? {
        switch self {
        case .newest: return nil
        case .hot: return "order:hot"
        case .score: return "order:score"
        case .favorites: return "order:favcount"
        case .random: return "order:random"
        case .oldest: return "order:id_asc"
        }
    }
}

enum FilenameFormatPreset: String, CaseIterable, Identifiable, Codable {
    case md5 = "md5"
    case postId = "id"
    case artistAndId = "artist_id"
    case artistAndMd5 = "artist_md5"
    case idArtistCharacter = "id_artist_character"
    case custom = "custom"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .md5: return "MD5 Hash (Default) — {md5}.{ext}"
        case .postId: return "Post ID — {id}.{ext}"
        case .artistAndId: return "Artist + Post ID — {artist}_{id}.{ext}"
        case .artistAndMd5: return "Artist + MD5 Hash — {artist}_{md5}.{ext}"
        case .idArtistCharacter: return "Post ID + Artist + Character — {id}_{artist}_{character}.{ext}"
        case .custom: return "Custom Template…"
        }
    }

    var templateString: String {
        switch self {
        case .md5: return "{md5}"
        case .postId: return "{id}"
        case .artistAndId: return "{artist}_{id}"
        case .artistAndMd5: return "{artist}_{md5}"
        case .idArtistCharacter: return "{id}_{artist}_{character}"
        case .custom: return "{md5}"
        }
    }
}

// MARK: - Post Response Wrappers

private struct LossyDecodableElement<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        self.value = try? T(from: decoder)
    }
}

struct PostsResponse: Decodable {
    let posts: [E621Post]

    enum CodingKeys: String, CodingKey {
        case posts
    }

    init(from decoder: Decoder) throws {
        // New v2 API returns a top-level array `[E621Post]`
        if let singleValue = try? decoder.singleValueContainer(),
           let rawArray = try? singleValue.decode([LossyDecodableElement<E621Post>].self) {
            self.posts = rawArray.compactMap(\.value)
            return
        }
        // Legacy v1 API returns `{"posts": [E621Post]}`
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawElements = try container.decode([LossyDecodableElement<E621Post>].self, forKey: .posts)
        self.posts = rawElements.compactMap(\.value)
    }
}

struct SinglePostResponse: Decodable {
    let post: E621Post

    enum CodingKeys: String, CodingKey {
        case post
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self),
           let wrapped = try? container.decode(E621Post.self, forKey: .post) {
            self.post = wrapped
            return
        }
        let singleValue = try decoder.singleValueContainer()
        self.post = try singleValue.decode(E621Post.self)
    }
}

// MARK: - V2 Nested Helper Containers

private struct V2PostFilesContainer: Codable, Hashable {
    struct Meta: Codable, Hashable {
        let md5: String?
        let ext: String?
        let size: Int?
        let duration: Double?
        let hasSample: Bool?

        enum CodingKeys: String, CodingKey {
            case md5, ext, size, duration
            case hasSample = "has_sample"
        }
    }

    struct Original: Codable, Hashable {
        let width: Int?
        let height: Int?
        let url: String?
    }

    struct ImageVariant: Codable, Hashable {
        let width: Int?
        let height: Int?
        let url: String?
        let jpg: String?
        let webp: String?

        var bestURL: String? {
            jpg ?? webp ?? url
        }
    }

    let meta: Meta?
    let original: Original?
    let preview: ImageVariant?
    let sample: ImageVariant?
    let video: SampleAlternates?
}

private struct V2PostStatsContainer: Codable, Hashable {
    let score: PostScore?
    let favCount: Int?
    let isFavorited: Bool?

    enum CodingKeys: String, CodingKey {
        case score
        case favCount = "fav_count"
        case isFavorited = "is_favorited"
    }
}

private struct V2PostHasContainer: Codable, Hashable {
    let parent: Bool?
    let children: Bool?
    let activeChildren: Bool?
    let notes: Bool?
    let sample: Bool?

    enum CodingKeys: String, CodingKey {
        case parent, children, notes, sample
        case activeChildren = "active_children"
    }
}

// MARK: - Post Model

struct E621Post: Codable, Identifiable, Hashable {
    let id: Int
    let createdAt: String?
    let updatedAt: String?
    let file: PostFile
    let preview: PostPreview
    let sample: PostSample
    let score: PostScore
    let tags: PostTags
    let rating: String
    var favCount: Int
    var isFavorited: Bool
    let relationships: PostRelationships
    let pools: [Int]
    let sources: [String]
    let description: String
    let duration: Double?
    let uploaderName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case file, preview, sample, score, tags, rating
        case favCount = "fav_count"
        case isFavorited = "is_favorited"
        case uploaderName = "uploader_name"
        case relationships, pools, sources, description, duration
    }

    private enum V2DecodingKeys: String, CodingKey {
        case files, stats, has
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let v2c = try decoder.container(keyedBy: V2DecodingKeys.self)
        self.id = try c.decode(Int.self, forKey: .id)
        self.createdAt = try? c.decodeIfPresent(String.self, forKey: .createdAt)
        self.updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
        self.uploaderName = try? c.decodeIfPresent(String.self, forKey: .uploaderName)

        let v2Files = try? v2c.decodeIfPresent(V2PostFilesContainer.self, forKey: .files)
        let v2Stats = try? v2c.decodeIfPresent(V2PostStatsContainer.self, forKey: .stats)
        let v2Has = try? v2c.decodeIfPresent(V2PostHasContainer.self, forKey: .has)

        if let v2Files {
            self.file = PostFile(
                width: v2Files.original?.width ?? 0,
                height: v2Files.original?.height ?? 0,
                ext: v2Files.meta?.ext,
                size: v2Files.meta?.size,
                md5: v2Files.meta?.md5,
                url: v2Files.original?.url
            )
            self.preview = PostPreview(
                width: v2Files.preview?.width ?? 0,
                height: v2Files.preview?.height ?? 0,
                url: v2Files.preview?.bestURL
            )
            self.sample = PostSample(
                has: v2Files.meta?.hasSample ?? v2Has?.sample ?? (v2Files.sample?.bestURL != nil),
                width: v2Files.sample?.width,
                height: v2Files.sample?.height,
                url: v2Files.sample?.bestURL,
                alternates: v2Files.video
            )
            self.duration = v2Files.meta?.duration ?? (try? c.decodeIfPresent(Double.self, forKey: .duration))
        } else {
            self.file = (try? c.decodeIfPresent(PostFile.self, forKey: .file)) ?? PostFile()
            self.preview = (try? c.decodeIfPresent(PostPreview.self, forKey: .preview)) ?? PostPreview()
            self.sample = (try? c.decodeIfPresent(PostSample.self, forKey: .sample)) ?? PostSample()
            self.duration = try? c.decodeIfPresent(Double.self, forKey: .duration)
        }

        if let v2Stats {
            self.score = v2Stats.score ?? (try? c.decodeIfPresent(PostScore.self, forKey: .score)) ?? PostScore()
            self.favCount = v2Stats.favCount ?? (try? c.decodeIfPresent(Int.self, forKey: .favCount)) ?? 0
            self.isFavorited = v2Stats.isFavorited ?? (try? c.decodeIfPresent(Bool.self, forKey: .isFavorited)) ?? false
        } else {
            self.score = (try? c.decodeIfPresent(PostScore.self, forKey: .score)) ?? PostScore()
            self.favCount = (try? c.decodeIfPresent(Int.self, forKey: .favCount)) ?? 0
            self.isFavorited = (try? c.decodeIfPresent(Bool.self, forKey: .isFavorited)) ?? false
        }

        self.tags = (try? c.decodeIfPresent(PostTags.self, forKey: .tags)) ?? PostTags()
        self.rating = (try? c.decodeIfPresent(String.self, forKey: .rating)) ?? "e"

        var parsedRel = (try? c.decodeIfPresent(PostRelationships.self, forKey: .relationships)) ?? PostRelationships()
        if let v2Has {
            parsedRel = PostRelationships(
                parentId: parsedRel.parentId,
                hasChildren: parsedRel.hasChildren || (v2Has.children == true) || !parsedRel.children.isEmpty,
                hasActiveChildren: parsedRel.hasActiveChildren || (v2Has.activeChildren == true),
                children: parsedRel.children
            )
        }
        self.relationships = parsedRel
        self.pools = (try? c.decodeIfPresent([Int].self, forKey: .pools)) ?? []
        self.sources = (try? c.decodeIfPresent([String].self, forKey: .sources)) ?? []
        self.description = (try? c.decodeIfPresent(String.self, forKey: .description)) ?? ""
    }

    static func == (lhs: E621Post, rhs: E621Post) -> Bool {
        lhs.id == rhs.id && lhs.isFavorited == rhs.isFavorited && lhs.favCount == rhs.favCount
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(isFavorited)
        hasher.combine(favCount)
    }

    // MARK: - Computed Helpers

    var ratingDisplay: String {
        switch rating.lowercased() {
        case "s": return "Safe"
        case "q": return "Questionable"
        case "e": return "Explicit"
        default: return rating.uppercased()
        }
    }

    var ratingShort: String {
        rating.uppercased()
    }

    var ratingColor: Color {
        switch rating.lowercased() {
        case "s": return .green
        case "q": return .orange
        case "e": return .red
        default: return .secondary
        }
    }

    var fileExtension: String {
        (file.ext ?? "jpg").lowercased()
    }

    var isVideo: Bool {
        fileExtension == "webm" || fileExtension == "mp4"
    }

    var isAnimatedGif: Bool {
        fileExtension == "gif"
    }

    var isFlash: Bool {
        fileExtension == "swf"
    }

    /// Reconstructs the static1.e621.net URL from MD5 if the API omitted `url` due to anonymous default filters
    var resolvedFileURL: URL? {
        if let urlString = file.url, !urlString.isEmpty, let url = URL(string: urlString) {
            return url
        }
        guard let md5 = file.md5, md5.count >= 4, let ext = file.ext, !ext.isEmpty else {
            return nil
        }
        let prefix1 = String(md5.prefix(2))
        let start2 = md5.index(md5.startIndex, offsetBy: 2)
        let end2 = md5.index(md5.startIndex, offsetBy: 4)
        let prefix2 = String(md5[start2..<end2])
        return URL(string: "https://static1.e621.net/data/\(prefix1)/\(prefix2)/\(md5).\(ext)")
    }

    var resolvedSampleURL: URL? {
        if let urlString = sample.url, !urlString.isEmpty, let url = URL(string: urlString) {
            return url
        }
        if let md5 = file.md5, md5.count >= 4, sample.has == true {
            let prefix1 = String(md5.prefix(2))
            let start2 = md5.index(md5.startIndex, offsetBy: 2)
            let end2 = md5.index(md5.startIndex, offsetBy: 4)
            let prefix2 = String(md5[start2..<end2])
            return URL(string: "https://static1.e621.net/data/sample/\(prefix1)/\(prefix2)/\(md5).jpg")
        }
        return resolvedFileURL
    }

    var resolvedPreviewURL: URL? {
        if let urlString = preview.url, !urlString.isEmpty, let url = URL(string: urlString) {
            return url
        }
        guard let md5 = file.md5, md5.count >= 4 else {
            return nil
        }
        let prefix1 = String(md5.prefix(2))
        let start2 = md5.index(md5.startIndex, offsetBy: 2)
        let end2 = md5.index(md5.startIndex, offsetBy: 4)
        let prefix2 = String(md5[start2..<end2])
        return URL(string: "https://static1.e621.net/data/preview/\(prefix1)/\(prefix2)/\(md5).jpg")
    }

    /// Returns an MP4 alternate URL if e621 provides one for WebM posts
    var mp4VideoURL: URL? {
        if fileExtension == "mp4", let url = resolvedFileURL {
            return url
        }
        if let alternates = sample.alternates {
            if let variant = alternates.variants?["mp4"],
               let urlStr = variant.primaryURLString,
               let url = URL(string: urlStr) {
                return url
            }
            for key in ["720p", "480p", "original"] {
                if let sampleAlt = alternates.samples?[key],
                   let urlStr = sampleAlt.allURLStrings.first(where: { $0.hasSuffix(".mp4") }),
                   let url = URL(string: urlStr) {
                    return url
                }
            }
        }
        return nil
    }

    /// Best lightweight video URL for playing inside a hovered thumbnail (prefers 480p/720p sample for instant start)
    var thumbnailVideoPreviewURL: URL? {
        if let alternates = sample.alternates {
            for key in ["480p", "720p"] {
                if let sampleAlt = alternates.samples?[key],
                   let urlStr = sampleAlt.primaryURLString,
                   let url = URL(string: urlStr) {
                    return url
                }
            }
        }
        return mp4VideoURL ?? resolvedFileURL
    }

    var artistSummary: String {
        let artists = tags.artist.filter { $0 != "conditional_dnp" && $0 != "sound_warning" }
        if !artists.isEmpty {
            return artists.joined(separator: ", ")
        }
        if !tags.contributor.isEmpty {
            return tags.contributor.joined(separator: ", ")
        }
        if let uploader = uploaderName, !uploader.isEmpty {
            return uploader
        }
        return "Unknown Artist"
    }

    var formattedFileSize: String {
        guard let size = file.size, size > 0 else { return "Unknown size" }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    var dimensionsText: String {
        "\(file.width) × \(file.height)"
    }

    var suggestedFilename: String {
        AppSettings.shared.formattedFilename(for: self)
    }

    func formattedFilename(preset: FilenameFormatPreset, customTemplate: String) -> String {
        let md5Token = (file.md5?.isEmpty == false) ? file.md5! : "post_\(id)"
        let cleanArtists = tags.artist.filter { $0 != "conditional_dnp" && $0 != "sound_warning" }
        let artistToken = cleanArtists.isEmpty ? "unknown_artist" : cleanArtists.prefix(2).joined(separator: "_")
        let charToken = tags.character.isEmpty ? "character" : tags.character.prefix(2).joined(separator: "_")
        let speciesToken = tags.species.isEmpty ? "species" : tags.species.prefix(2).joined(separator: "_")
        let copyrightToken = tags.copyright.isEmpty ? "copyright" : tags.copyright.prefix(1).joined(separator: "_")

        let template = (preset == .custom)
            ? (customTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "{md5}" : customTemplate.trimmingCharacters(in: .whitespacesAndNewlines))
            : preset.templateString

        var base = template
            .replacingOccurrences(of: "{md5}", with: md5Token)
            .replacingOccurrences(of: "{id}", with: String(id))
            .replacingOccurrences(of: "{artist}", with: artistToken)
            .replacingOccurrences(of: "{character}", with: charToken)
            .replacingOccurrences(of: "{species}", with: speciesToken)
            .replacingOccurrences(of: "{copyright}", with: copyrightToken)
            .replacingOccurrences(of: "{rating}", with: rating.lowercased())
            .replacingOccurrences(of: "{score}", with: String(score.total))
            .replacingOccurrences(of: ".{ext}", with: "")
            .replacingOccurrences(of: "{ext}", with: fileExtension)

        // Sanitize invalid filesystem characters
        let invalidChars = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        base = base.components(separatedBy: invalidChars).joined(separator: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ._"))

        if base.isEmpty {
            base = md5Token
        }
        return "\(base).\(fileExtension)"
    }

    func matchesBlacklistRule(_ rule: String, tagSet: Set<String>? = nil) -> Bool {
        let tokens = rule
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !tokens.isEmpty else { return false }
        let resolvedTags = tagSet ?? tags.allTagsLowercased
        for token in tokens {
            if token.hasPrefix("-"), token.count > 1 {
                let inner = String(token.dropFirst())
                if matchesBlacklistToken(inner, tagSet: resolvedTags) {
                    return false
                }
            } else {
                if !matchesBlacklistToken(token, tagSet: resolvedTags) {
                    return false
                }
            }
        }
        return true
    }

    private func matchesBlacklistToken(_ token: String, tagSet: Set<String>) -> Bool {
        if token.hasPrefix("rating:") {
            let value = String(token.dropFirst("rating:".count))
            switch value {
            case "s", "safe": return rating.lowercased() == "s"
            case "q", "questionable": return rating.lowercased() == "q"
            case "e", "explicit": return rating.lowercased() == "e"
            default: return false
            }
        }
        if token.hasPrefix("type:") {
            let ext = String(token.dropFirst("type:".count))
            return fileExtension.lowercased() == ext
        }
        if token.hasPrefix("filetype:") {
            let ext = String(token.dropFirst("filetype:".count))
            return fileExtension.lowercased() == ext
        }
        if token.hasPrefix("id:") {
            let idStr = String(token.dropFirst("id:".count))
            return String(id) == idStr
        }
        return tagSet.contains(token)
    }

    func isBlacklisted(rules: [String], enabled: Bool) -> Bool {
        guard enabled, !rules.isEmpty else { return false }
        let tagSet = tags.allTagsLowercased
        return rules.contains { matchesBlacklistRule($0, tagSet: tagSet) }
    }
}

struct PostFile: Codable, Hashable {
    let width: Int
    let height: Int
    let ext: String?
    let size: Int?
    let md5: String?
    let url: String?

    init(width: Int = 0, height: Int = 0, ext: String? = nil, size: Int? = nil, md5: String? = nil, url: String? = nil) {
        self.width = width
        self.height = height
        self.ext = ext
        self.size = size
        self.md5 = md5
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.width = (try? c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        self.height = (try? c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
        self.ext = try? c.decodeIfPresent(String.self, forKey: .ext)
        self.size = try? c.decodeIfPresent(Int.self, forKey: .size)
        self.md5 = try? c.decodeIfPresent(String.self, forKey: .md5)
        self.url = try? c.decodeIfPresent(String.self, forKey: .url)
    }
}

struct PostPreview: Codable, Hashable {
    let width: Int
    let height: Int
    let url: String?

    init(width: Int = 0, height: Int = 0, url: String? = nil) {
        self.width = width
        self.height = height
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.width = (try? c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        self.height = (try? c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
        self.url = try? c.decodeIfPresent(String.self, forKey: .url)
    }
}

struct PostSample: Codable, Hashable {
    let has: Bool?
    let width: Int?
    let height: Int?
    let url: String?
    let alternates: SampleAlternates?

    init(has: Bool? = nil, width: Int? = nil, height: Int? = nil, url: String? = nil, alternates: SampleAlternates? = nil) {
        self.has = has
        self.width = width
        self.height = height
        self.url = url
        self.alternates = alternates
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.has = try? c.decodeIfPresent(Bool.self, forKey: .has)
        self.width = try? c.decodeIfPresent(Int.self, forKey: .width)
        self.height = try? c.decodeIfPresent(Int.self, forKey: .height)
        self.url = try? c.decodeIfPresent(String.self, forKey: .url)
        self.alternates = try? c.decodeIfPresent(SampleAlternates.self, forKey: .alternates)
    }
}

struct SampleAlternates: Codable, Hashable {
    let has: Bool?
    let original: AlternateMediaItem?
    let samples: [String: AlternateMediaItem]?
    let variants: [String: AlternateMediaItem]?
}

struct AlternateMediaItem: Codable, Hashable {
    let fps: Double?
    let codec: String?
    let size: Int?
    let width: Int?
    let height: Int?
    let url: String?
    let urls: [String?]?

    var primaryURLString: String? {
        if let url, !url.isEmpty {
            return url
        }
        return urls?.compactMap({ $0 }).first(where: { !$0.isEmpty })
    }

    var allURLStrings: [String] {
        var result: [String] = []
        if let url, !url.isEmpty {
            result.append(url)
        }
        if let urls {
            for u in urls.compactMap({ $0 }) where !u.isEmpty && !result.contains(u) {
                result.append(u)
            }
        }
        return result
    }
}

struct PostScore: Codable, Hashable {
    let up: Int
    let down: Int
    let total: Int

    init(up: Int = 0, down: Int = 0, total: Int = 0) {
        self.up = up
        self.down = down
        self.total = total
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.up = (try? c.decodeIfPresent(Int.self, forKey: .up)) ?? 0
        self.down = (try? c.decodeIfPresent(Int.self, forKey: .down)) ?? 0
        self.total = (try? c.decodeIfPresent(Int.self, forKey: .total)) ?? 0
    }
}

struct PostTags: Codable, Hashable {
    let general: [String]
    let artist: [String]
    let contributor: [String]
    let copyright: [String]
    let character: [String]
    let species: [String]
    let invalid: [String]
    let meta: [String]
    let lore: [String]

    enum CodingKeys: String, CodingKey {
        case general, artist, contributor, copyright, character, species, invalid, meta, lore
    }

    init(
        general: [String] = [],
        artist: [String] = [],
        contributor: [String] = [],
        copyright: [String] = [],
        character: [String] = [],
        species: [String] = [],
        invalid: [String] = [],
        meta: [String] = [],
        lore: [String] = []
    ) {
        self.general = general
        self.artist = artist
        self.contributor = contributor
        self.copyright = copyright
        self.character = character
        self.species = species
        self.invalid = invalid
        self.meta = meta
        self.lore = lore
    }

    init(from decoder: Decoder) throws {
        // Handle v2 `mode=basic` where `tags` is a flat `[String]` array
        if let single = try? decoder.singleValueContainer(),
           let flatTags = try? single.decode([String].self) {
            self.general = flatTags
            self.artist = []
            self.contributor = []
            self.copyright = []
            self.character = []
            self.species = []
            self.invalid = []
            self.meta = []
            self.lore = []
            return
        }

        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.general = (try? c.decodeIfPresent([String].self, forKey: .general)) ?? []
        self.artist = (try? c.decodeIfPresent([String].self, forKey: .artist)) ?? []
        self.contributor = (try? c.decodeIfPresent([String].self, forKey: .contributor)) ?? []
        self.copyright = (try? c.decodeIfPresent([String].self, forKey: .copyright)) ?? []
        self.character = (try? c.decodeIfPresent([String].self, forKey: .character)) ?? []
        self.species = (try? c.decodeIfPresent([String].self, forKey: .species)) ?? []
        self.invalid = (try? c.decodeIfPresent([String].self, forKey: .invalid)) ?? []
        self.meta = (try? c.decodeIfPresent([String].self, forKey: .meta)) ?? []
        self.lore = (try? c.decodeIfPresent([String].self, forKey: .lore)) ?? []
    }

    var categorizedList: [(category: TagCategory, tags: [String])] {
        var result: [(TagCategory, [String])] = []
        if !artist.isEmpty { result.append((.artist, artist)) }
        if !contributor.isEmpty { result.append((.contributor, contributor)) }
        if !copyright.isEmpty { result.append((.copyright, copyright)) }
        if !character.isEmpty { result.append((.character, character)) }
        if !species.isEmpty { result.append((.species, species)) }
        if !general.isEmpty { result.append((.general, general)) }
        if !lore.isEmpty { result.append((.lore, lore)) }
        if !meta.isEmpty { result.append((.meta, meta)) }
        return result
    }

    var allTagsLowercased: Set<String> {
        var set = Set<String>()
        for list in [general, artist, contributor, copyright, character, species, invalid, meta, lore] {
            for tag in list {
                set.insert(tag.lowercased())
            }
        }
        return set
    }
}

enum TagCategory: String, CaseIterable, Identifiable {
    case artist = "Artist"
    case contributor = "Contributor"
    case copyright = "Copyright"
    case character = "Character"
    case species = "Species"
    case general = "General"
    case lore = "Lore"
    case meta = "Meta"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .artist: return Color(red: 0.95, green: 0.65, blue: 0.25)
        case .contributor: return Color(red: 0.85, green: 0.55, blue: 0.35)
        case .copyright: return Color(red: 0.78, green: 0.42, blue: 0.95)
        case .character: return Color(red: 0.25, green: 0.82, blue: 0.45)
        case .species: return Color(red: 0.92, green: 0.38, blue: 0.35)
        case .general: return Color(red: 0.35, green: 0.68, blue: 0.95)
        case .lore: return Color(red: 0.20, green: 0.78, blue: 0.68)
        case .meta: return Color.secondary
        }
    }
}

struct PostRelationships: Codable, Hashable {
    let parentId: Int?
    let hasChildren: Bool
    let hasActiveChildren: Bool
    let children: [Int]

    enum CodingKeys: String, CodingKey {
        case parentId = "parent_id"
        case hasChildren = "has_children"
        case hasActiveChildren = "has_active_children"
        case children
    }

    init(parentId: Int? = nil, hasChildren: Bool = false, hasActiveChildren: Bool = false, children: [Int] = []) {
        self.parentId = parentId
        self.hasChildren = hasChildren
        self.hasActiveChildren = hasActiveChildren
        self.children = children
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.parentId = try? c.decodeIfPresent(Int.self, forKey: .parentId)
        self.hasChildren = (try? c.decodeIfPresent(Bool.self, forKey: .hasChildren)) ?? false
        self.hasActiveChildren = (try? c.decodeIfPresent(Bool.self, forKey: .hasActiveChildren)) ?? false
        self.children = (try? c.decodeIfPresent([Int].self, forKey: .children)) ?? []
    }
}

// MARK: - Tag Autocomplete Model

struct AutocompleteTag: Codable, Identifiable, Hashable {
    var id: String { name }
    let name: String
    let postCount: Int
    let category: Int
    let antecedentName: String?

    enum CodingKeys: String, CodingKey {
        case name
        case postCount = "post_count"
        case category
        case antecedentName = "antecedent_name"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decode(String.self, forKey: .name)
        self.postCount = (try? c.decodeIfPresent(Int.self, forKey: .postCount)) ?? 0
        self.category = (try? c.decodeIfPresent(Int.self, forKey: .category)) ?? 0
        self.antecedentName = try? c.decodeIfPresent(String.self, forKey: .antecedentName)
    }

    var categoryColor: Color {
        switch category {
        case 1: return TagCategory.artist.color
        case 3: return TagCategory.copyright.color
        case 4: return TagCategory.character.color
        case 5: return TagCategory.species.color
        case 7: return TagCategory.meta.color
        case 8: return TagCategory.lore.color
        default: return TagCategory.general.color
        }
    }
}

// MARK: - Browse Layout Mode & Pool Models

enum BrowseLayoutMode: String, CaseIterable, Identifiable, Codable {
    case grid = "Grid"
    case gallery = "Gallery"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .grid: return "square.grid.2x2.fill"
        case .gallery: return "photo.on.rectangle.angled"
        }
    }
}

enum PoolSortOrder: String, CaseIterable, Identifiable {
    case updatedAt = "updated_at"
    case postCount = "post_count"
    case createdAt = "created_at"
    case name = "name"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .updatedAt: return "Recently Updated"
        case .postCount: return "Most Pages"
        case .createdAt: return "Newest Created"
        case .name: return "Alphabetical"
        }
    }
}

enum PoolCategoryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case series = "Series"
    case collection = "Collection"

    var id: String { rawValue }

    var apiValue: String? {
        switch self {
        case .all: return nil
        case .series: return "series"
        case .collection: return "collection"
        }
    }
}

struct E621Pool: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let description: String?
    let postIds: [Int]
    let postCount: Int
    let category: String
    let creatorName: String?
    let updatedAt: String?
    let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, description, category
        case postIds = "post_ids"
        case postCount = "post_count"
        case creatorName = "creator_name"
        case updatedAt = "updated_at"
        case isActive = "is_active"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(Int.self, forKey: .id)
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Pool"
        self.description = try? c.decodeIfPresent(String.self, forKey: .description)
        self.postIds = (try? c.decodeIfPresent([Int].self, forKey: .postIds)) ?? []
        self.postCount = (try? c.decodeIfPresent(Int.self, forKey: .postCount)) ?? 0
        self.category = (try? c.decodeIfPresent(String.self, forKey: .category)) ?? "series"
        self.creatorName = try? c.decodeIfPresent(String.self, forKey: .creatorName)
        self.updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
        self.isActive = (try? c.decodeIfPresent(Bool.self, forKey: .isActive)) ?? true
    }

    var formattedName: String {
        name.replacingOccurrences(of: "_", with: " ")
    }

    var categoryDisplay: String {
        category.capitalized
    }

    var isSeries: Bool {
        category.lowercased() == "series"
    }
}

// MARK: - Followed Tag Upload History Models

struct FollowedTagSubscription: Codable, Identifiable, Hashable {
    let id: UUID
    var query: String
    var addedAt: Date
    /// Highest post ID cleared by the user (or initial post ID when first followed).
    /// Posts with `id > baselinePostId` (and not in `clearedPostIds`) remain in the New Posts page across launches until cleared.
    var baselinePostId: Int?
    /// Highest post ID observed during checks.
    var latestObservedPostId: Int?
    /// Individual post IDs above `baselinePostId` that the user manually cleared without clearing the entire queue.
    var clearedPostIds: [Int]
    var lastCheckedAt: Date?
    var previousSessionCheckedAt: Date?
    /// Optional local folder path designated for quick-saving posts from this followed tag.
    var assignedFolderPath: String?

    enum CodingKeys: String, CodingKey {
        case id, query, addedAt, baselinePostId, latestObservedPostId, clearedPostIds, lastCheckedAt, previousSessionCheckedAt, assignedFolderPath
    }

    init(
        id: UUID = UUID(),
        query: String,
        addedAt: Date = Date(),
        baselinePostId: Int? = nil,
        latestObservedPostId: Int? = nil,
        clearedPostIds: [Int] = [],
        lastCheckedAt: Date? = nil,
        previousSessionCheckedAt: Date? = nil,
        assignedFolderPath: String? = nil
    ) {
        self.id = id
        self.query = query
        self.addedAt = addedAt
        self.baselinePostId = baselinePostId
        self.latestObservedPostId = latestObservedPostId
        self.clearedPostIds = clearedPostIds
        self.lastCheckedAt = lastCheckedAt
        self.previousSessionCheckedAt = previousSessionCheckedAt
        self.assignedFolderPath = assignedFolderPath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        self.query = (try? c.decodeIfPresent(String.self, forKey: .query)) ?? ""
        self.addedAt = (try? c.decodeIfPresent(Date.self, forKey: .addedAt)) ?? Date()
        self.baselinePostId = try? c.decodeIfPresent(Int.self, forKey: .baselinePostId)
        self.latestObservedPostId = try? c.decodeIfPresent(Int.self, forKey: .latestObservedPostId)
        self.clearedPostIds = (try? c.decodeIfPresent([Int].self, forKey: .clearedPostIds)) ?? []
        self.lastCheckedAt = try? c.decodeIfPresent(Date.self, forKey: .lastCheckedAt)
        self.previousSessionCheckedAt = try? c.decodeIfPresent(Date.self, forKey: .previousSessionCheckedAt)
        self.assignedFolderPath = try? c.decodeIfPresent(String.self, forKey: .assignedFolderPath)
    }

    var assignedFolderURL: URL? {
        guard let raw = assignedFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        let expanded = (raw as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded)
    }

    var hasAssignedFolder: Bool {
        assignedFolderURL != nil
    }
}

enum FollowedFeedFilter: String, CaseIterable, Identifiable {
    case newOnly = "New Posts"
    case allRecent = "Recent Upload History"

    var id: String { rawValue }
}

enum FollowedPoolFilenameStyle: String, CaseIterable, Identifiable, Codable {
    case pageNumberOnly = "page_number"
    case pageNumberAndPostId = "page_number_and_id"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pageNumberOnly:
            return "Page Number Only (Default) — 001.ext"
        case .pageNumberAndPostId:
            return "Page Number + Post ID — 001_123456.ext"
        }
    }

    var samplePreview: String {
        switch self {
        case .pageNumberOnly:
            return "001.png"
        case .pageNumberAndPostId:
            return "001_4829104.png"
        }
    }

    func formatFilename(pageNumber: Int, totalPages: Int, postId: Int, fileExtension: String) -> String {
        let digits = max(3, String(max(totalPages, pageNumber)).count)
        let paddedPage = String(format: "%0*d", digits, pageNumber)
        let cleanExt = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased()
        let ext = cleanExt.isEmpty ? "jpg" : cleanExt

        switch self {
        case .pageNumberOnly:
            return "\(paddedPage).\(ext)"
        case .pageNumberAndPostId:
            return "\(paddedPage)_\(postId).\(ext)"
        }
    }
}

struct FollowedPoolSubscription: Codable, Identifiable, Hashable {
    var id: Int { poolId }
    let poolId: Int
    var poolName: String
    var category: String
    var addedAt: Date
    /// Post IDs already present in the pool as of the previous time the app was opened (or when marked seen).
    /// Any post ID in the pool's current `postIds` not in `baselinePostIds` is treated as a newly added page.
    var baselinePostIds: [Int]
    /// Full list of post IDs observed in the pool during the current app session. Rolled into `baselinePostIds` on next launch.
    var latestObservedPostIds: [Int]
    var lastCheckedAt: Date?
    /// Optional local folder path designated for quick-saving new pages from this pool in `000` page order.
    var assignedFolderPath: String?

    enum CodingKeys: String, CodingKey {
        case poolId, poolName, category, addedAt, baselinePostIds, latestObservedPostIds, lastCheckedAt, assignedFolderPath
    }

    init(
        poolId: Int,
        poolName: String,
        category: String = "series",
        addedAt: Date = Date(),
        baselinePostIds: [Int] = [],
        latestObservedPostIds: [Int] = [],
        lastCheckedAt: Date? = nil,
        assignedFolderPath: String? = nil
    ) {
        self.poolId = poolId
        self.poolName = poolName
        self.category = category
        self.addedAt = addedAt
        self.baselinePostIds = baselinePostIds
        self.latestObservedPostIds = latestObservedPostIds
        self.lastCheckedAt = lastCheckedAt
        self.assignedFolderPath = assignedFolderPath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.poolId = try c.decode(Int.self, forKey: .poolId)
        self.poolName = (try? c.decodeIfPresent(String.self, forKey: .poolName)) ?? "Pool #\(poolId)"
        self.category = (try? c.decodeIfPresent(String.self, forKey: .category)) ?? "series"
        self.addedAt = (try? c.decodeIfPresent(Date.self, forKey: .addedAt)) ?? Date()
        self.baselinePostIds = (try? c.decodeIfPresent([Int].self, forKey: .baselinePostIds)) ?? []
        self.latestObservedPostIds = (try? c.decodeIfPresent([Int].self, forKey: .latestObservedPostIds)) ?? []
        self.lastCheckedAt = try? c.decodeIfPresent(Date.self, forKey: .lastCheckedAt)
        self.assignedFolderPath = try? c.decodeIfPresent(String.self, forKey: .assignedFolderPath)
    }

    var formattedName: String {
        poolName.replacingOccurrences(of: "_", with: " ")
    }

    var isSeries: Bool {
        category.lowercased() == "series"
    }

    var assignedFolderURL: URL? {
        guard let raw = assignedFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        let expanded = (raw as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded)
    }

    var hasAssignedFolder: Bool {
        assignedFolderURL != nil
    }
}

// MARK: - Saved Tag & Pool Backup Export / Import Models

enum DataImportMode: String, CaseIterable, Identifiable {
    case merge = "Merge with Existing"
    case replace = "Replace Existing"

    var id: String { rawValue }
}

struct DataImportSummary {
    let savedSearchesCount: Int
    let followedTagsCount: Int
    let followedPoolsCount: Int
    let blacklistedTagsCount: Int

    init(
        savedSearchesCount: Int,
        followedTagsCount: Int,
        followedPoolsCount: Int,
        blacklistedTagsCount: Int = 0
    ) {
        self.savedSearchesCount = savedSearchesCount
        self.followedTagsCount = followedTagsCount
        self.followedPoolsCount = followedPoolsCount
        self.blacklistedTagsCount = blacklistedTagsCount
    }

    var statusDescription: String {
        var base = "Loaded \(followedTagsCount) followed tag\(followedTagsCount == 1 ? "" : "s"), \(followedPoolsCount) followed pool\(followedPoolsCount == 1 ? "" : "s"), and \(savedSearchesCount) saved search\(savedSearchesCount == 1 ? "" : "es")"
        if blacklistedTagsCount > 0 {
            base += ", plus \(blacklistedTagsCount) blacklisted tag\(blacklistedTagsCount == 1 ? "" : "s")"
        }
        return base + "."
    }
}

struct E621UserDataBackup: Codable {
    var appName: String = "E621Browser"
    var formatVersion: Int = 1
    var exportedAt: Date = Date()
    var savedSearches: [String]
    var followedTags: [FollowedTagSubscription]
    var followedPools: [FollowedPoolSubscription]
    var blacklistedTags: [String] = []

    enum CodingKeys: String, CodingKey {
        case appName = "app_name"
        case formatVersion = "format_version"
        case exportedAt = "exported_at"
        case savedSearches = "saved_searches"
        case followedTags = "followed_tags"
        case followedPools = "followed_pools"
        case blacklistedTags = "blacklisted_tags"
    }

    init(
        appName: String = "E621Browser",
        formatVersion: Int = 1,
        exportedAt: Date = Date(),
        savedSearches: [String],
        followedTags: [FollowedTagSubscription],
        followedPools: [FollowedPoolSubscription],
        blacklistedTags: [String] = []
    ) {
        self.appName = appName
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.savedSearches = savedSearches
        self.followedTags = followedTags
        self.followedPools = followedPools
        self.blacklistedTags = blacklistedTags
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.appName = (try? c.decodeIfPresent(String.self, forKey: .appName)) ?? "E621Browser"
        self.formatVersion = (try? c.decodeIfPresent(Int.self, forKey: .formatVersion)) ?? 1
        self.exportedAt = (try? c.decodeIfPresent(Date.self, forKey: .exportedAt)) ?? Date()
        self.savedSearches = (try? c.decodeIfPresent([String].self, forKey: .savedSearches)) ?? []
        self.followedTags = (try? c.decodeIfPresent([FollowedTagSubscription].self, forKey: .followedTags)) ?? []
        self.followedPools = (try? c.decodeIfPresent([FollowedPoolSubscription].self, forKey: .followedPools)) ?? []
        self.blacklistedTags = (try? c.decodeIfPresent([String].self, forKey: .blacklistedTags)) ?? []
    }
}
