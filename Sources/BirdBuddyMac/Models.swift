import Foundation

/// Tolerant Codable models for the unofficial Bird Buddy GraphQL API.
/// Field names/shapes verified against pybirdbuddy's test fixtures
/// (tests/fixtures/api_payloads.json, collect_flow.json). Almost everything
/// is optional: the API is undocumented and partial payloads are common
/// (e.g. preview media carries only a thumbnailUrl).

enum BBDate {
    static func parse(_ string: String?) -> Date? {
        guard let string else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: string) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: string) { return date }
        // e.g. 2026-07-09T01:10:56.363+0000 (pybirdbuddy's documented format)
        let fallback = DateFormatter()
        fallback.locale = Locale(identifier: "en_US_POSIX")
        fallback.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        return fallback.date(from: string)
    }
}

struct BBUser: Decodable {
    var id: String?
    var name: String?
    var email: String?
    var avatarUrl: String?
    var signInType: String?
}

struct Battery: Decodable {
    var charging: Bool?
    var percentage: Int?
    var state: String?
}

struct Food: Decodable { var state: String? }

struct Signal: Decodable {
    var state: String?
    var value: Int?
}

struct Temperature: Decodable { var value: Int? }

struct FeederLocation: Decodable {
    var city: String?
    var country: String?
}

struct Feeder: Decodable, Identifiable {
    var id: String
    var name: String?
    var state: String?
    var battery: Battery?
    var food: Food?
    var signal: Signal?
    var temperature: Temperature?
    var firmwareVersion: String?
    var availableFirmwareVersion: String?
    var serialNumber: String?
    var offGrid: Bool?
    var audioEnabled: Bool?
    var powerProfile: String?
    var location: FeederLocation?
    var locationCity: String?
    var locationCountry: String?
    var ownerName: String?

    enum CodingKeys: String, CodingKey {
        case id, name, state, battery, food, signal, temperature
        case firmwareVersion, availableFirmwareVersion, serialNumber
        case offGrid, audioEnabled, powerProfile, location
        case locationCity, locationCountry, ownerName
    }

    var displayName: String { name ?? "Bird Buddy" }
    var locationText: String? {
        let city = location?.city ?? locationCity
        let country = location?.country ?? locationCountry
        let parts = [city, country].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
    var isPending: Bool { state == nil && battery == nil }
}

struct MePayload: Decodable {
    var user: BBUser?
    var feeders: [Feeder]?
}

struct Species: Decodable, Identifiable {
    var id: String { rawId ?? name ?? "unknown-species" }
    var rawId: String?
    var name: String?
    var iconUrl: String?

    enum CodingKeys: String, CodingKey {
        case rawId = "id"
        case name, iconUrl
    }
}

struct MediaItem: Decodable, Identifiable {
    /// Stable identity; preview media may have no id, so fall back to the
    /// thumbnail URL, then to a generated value fixed at decode time.
    var id: String
    var typename: String?
    var createdAt: String?
    var thumbnailUrl: String?
    var contentUrl: String?

    var isVideo: Bool { typename == "MediaVideo" }
    var thumbnail: URL? { thumbnailUrl.flatMap(URL.init(string:)) }
    var content: URL? { (contentUrl ?? thumbnailUrl).flatMap(URL.init(string:)) }
    /// Videos must use the real content URL; feeding AVPlayer a thumbnail
    /// image URL (the `content` fallback) can crash playback.
    var videoURL: URL? {
        guard isVideo, let contentUrl,
              let url = URL(string: contentUrl),
              url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }
    var createdDate: Date? { BBDate.parse(createdAt) }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, thumbnailUrl, contentUrl
        case typename = "__typename"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        typename = try c.decodeIfPresent(String.self, forKey: .typename)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        thumbnailUrl = try c.decodeIfPresent(String.self, forKey: .thumbnailUrl)
        contentUrl = try c.decodeIfPresent(String.self, forKey: .contentUrl)
        id = try c.decodeIfPresent(String.self, forKey: .id)
            ?? thumbnailUrl ?? UUID().uuidString
    }
}

struct CollectionMedia: Decodable, Identifiable {
    var id: String { rawId ?? media?.id ?? "collection-media" }
    var rawId: String?
    var feederName: String?
    var liked: Bool?
    var likes: Int?
    var isShared: Bool?
    var locationCity: String?
    var locationCountry: String?
    var ownerName: String?
    var origin: String?
    var media: MediaItem?

    enum CodingKeys: String, CodingKey {
        case rawId = "id"
        case feederName, liked, likes, isShared, locationCity
        case locationCountry, ownerName, origin, media
    }
}

struct CollectionItem: Decodable, Identifiable {
    var id: String
    var typename: String?
    var species: Species?
    var coverCollectionMedia: CollectionMedia?
    var markedAsNew: Bool?
    var visitsAllTime: Int?
    var visitLastTime: String?
    var previewMedia: [CollectionMedia]?

    enum CodingKeys: String, CodingKey {
        case id, species, coverCollectionMedia, markedAsNew
        case visitsAllTime, visitLastTime, previewMedia
        case typename = "__typename"
    }

    var displayName: String {
        if typename == "CollectionMysteryVisitor" { return "Mystery visitors" }
        return species?.name ?? "Unknown species"
    }
    var cover: MediaItem? { coverCollectionMedia?.media }
    var lastVisit: Date? { BBDate.parse(visitLastTime) }
}

struct FeederRef: Decodable {
    var id: String?
    var name: String?
}

/// One feed edge node. The FEED query selects different fields per
/// __typename; unused fields simply decode as nil.
struct FeedItem: Decodable, Identifiable {
    var id: String
    var typename: String?
    var createdAt: String?
    var expiresAt: String?
    var hasNewSpecies: Bool?
    var hasMysteryVisitor: Bool?
    var medias: [MediaItem]?
    var species: [Species]?
    var media: MediaItem?
    var collection: CollectionItem?
    var numberOfLikes: Int?
    var feeder: FeederRef?
    var feederName: String?
    var approvedByUsername: String?
    var declinedByUsername: String?
    var removedByUsername: String?

    enum CodingKeys: String, CodingKey {
        case id, createdAt, expiresAt, hasNewSpecies, hasMysteryVisitor
        case medias, species, media, collection, numberOfLikes
        case feeder, feederName, approvedByUsername, declinedByUsername
        case removedByUsername
        case typename = "__typename"
    }

    var createdDate: Date? { BBDate.parse(createdAt) }
    var isNewPostcard: Bool { typename == "FeedItemNewPostcard" }
    var isCollectedPostcard: Bool { typename == "FeedItemCollectedPostcard" }
    var speciesNames: [String] { (species ?? []).compactMap(\.name) }
}

/// Result of identify (POSTCARD_REANALYZE): species + media for a new
/// postcard, without collecting it.
struct PostcardAnalysis: Decodable {
    var id: String?
    var createdAt: String?
    var inferenceConfidenceLevel: String?
    var feeder: FeederRef?
    var medias: [MediaItem]?
    var sightingReportPreview: SightingPreview?

    struct SightingPreview: Decodable {
        var sightings: [Sighting]?
    }
    struct Sighting: Decodable {
        var typename: String?
        var species: Species?
        enum CodingKeys: String, CodingKey {
            case species
            case typename = "__typename"
        }
    }

    var speciesNames: [String] {
        (sightingReportPreview?.sightings ?? [])
            .filter { $0.typename == "SightingRecognizedBird"
                || $0.typename == "SightingRecognizedBirdUnlocked" }
            .compactMap { $0.species?.name }
    }
}

// MARK: - Livestream (watching session)

/// A Bird Buddy "watching" (livestream) session. Shapes from
/// barloew/birdbuddy-livestream's GraphQL documents; all optional.
struct WatchingSession: Decodable {
    var id: String?
    var state: String?
    var streamUrl: String?
    var imageUrls: [String]?
    var feeder: WatchingFeeder?

    var streamURL: URL? {
        guard let streamUrl, let url = URL(string: streamUrl),
              url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }
}

struct WatchingFeeder: Decodable {
    var id: String?
    var name: String?
    var state: String?
    var version: String?
    var supportsWebRTC: Bool?
    var supportsLivestreamSnapshot: Bool?
    var typename: String?

    enum CodingKeys: String, CodingKey {
        case id, name, state, version, supportsWebRTC, supportsLivestreamSnapshot
        case typename = "__typename"
    }
}

/// Union result of watchingStartV2 / watchingStartCheck:
/// WatchingActiveResult, WatchingStartInProgressResult, or
/// WatchingFailedResult (with failedReason).
struct WatchingResult: Decodable {
    var typename: String?
    var failedReason: String?
    var watching: WatchingSession?

    enum CodingKeys: String, CodingKey {
        case failedReason, watching
        case typename = "__typename"
    }

    var isActive: Bool { typename == "WatchingActiveResult" }
    var isInProgress: Bool { typename == "WatchingStartInProgressResult" }
    var isFailed: Bool { typename == "WatchingFailedResult" }
}
