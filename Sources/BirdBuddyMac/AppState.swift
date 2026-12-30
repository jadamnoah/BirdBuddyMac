import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    enum Phase { case restoring, signedOut, signedIn }

    @Published var phase: Phase = .restoring
    @Published var user: BBUser?
    @Published var feeders: [Feeder] = []
    @Published var feedItems: [FeedItem] = []
    @Published var collections: [CollectionItem] = []
    @Published var analyses: [String: PostcardAnalysis] = [:]
    @Published var identifying: Set<String> = []
    @Published var collecting: Set<String> = []
    @Published var isRefreshing = false
    @Published var isSigningIn = false
    @Published var lastUpdated: Date?
    @Published var errorMessage: String?
    @Published var feedHasNextPage = false
    private var feedEndCursor: String?
    @Published var collectionMedia: [String: [CollectionMedia]] = [:]
    @Published var loadingCollections: Set<String> = []
    /// New-visitor notifications on/off, persisted across launches.
    @Published var notificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(
                notificationsEnabled, forKey: Self.notificationsEnabledKey)
        }
    }

    /// Live-stream session controller (Live tab).
    let live: LiveStreamController

    private static let notificationsEnabledKey = "notificationsEnabled"
    private static let seenPostcardIdsKey = "seenPostcardIds"
    /// Postcard ids already seen (persisted, capped). Notifications fire
    /// only for ids that arrive after this session's initial load.
    private var seenPostcardIds: [String] =
        UserDefaults.standard.stringArray(forKey: "seenPostcardIds") ?? []
    private var didSeedSeenPostcards = false

    private let api = BirdBuddyAPI { token in
        Keychain.saveRefreshToken(token)
    }
    private var pollTask: Task<Void, Never>?

    init() {
        if UserDefaults.standard.object(forKey: Self.notificationsEnabledKey) == nil {
            notificationsEnabled = true
        } else {
            notificationsEnabled = UserDefaults.standard.bool(
                forKey: Self.notificationsEnabledKey)
        }
        live = LiveStreamController(api: api)
        // Install the notification delegate early so clicks work even
        // before sign-in finishes.
        _ = NotificationManager.shared
        // Best-effort: release the livestream session slot on quit so the
        // phone app isn't blocked. Runs off the main actor with a short
        // wait; if it times out the server-side keepalive timeout (~30s)
        // frees the slot anyway.
        let api = self.api
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil, queue: nil
        ) { _ in
            let semaphore = DispatchSemaphore(value: 0)
            Task.detached {
                _ = try? await api.watchingStop()
                try? await api.watchingCooldown()
                semaphore.signal()
            }
            _ = semaphore.wait(timeout: .now() + 4)
        }
        Task { await restore() }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        notificationsEnabled = enabled
        if enabled && phase == .signedIn {
            NotificationManager.shared.requestAuthorizationIfNeeded()
        }
    }

    // MARK: - Session

    private func restore() async {
        guard let token = Keychain.loadRefreshToken() else {
            phase = .signedOut
            return
        }
        do {
            let me = try await api.restoreSession(refreshToken: token)
            apply(me)
            phase = .signedIn
            if notificationsEnabled {
                NotificationManager.shared.requestAuthorizationIfNeeded()
            }
            await refreshAll()
            startPolling()
        } catch {
            Keychain.deleteRefreshToken()
            phase = .signedOut
            if let bbError = error as? BirdBuddyError,
               case .network = bbError {
                errorMessage = "Couldn't reach Bird Buddy to restore your session. Check your connection and sign in again."
            }
        }
    }

    func signIn(email: String, password: String) async {
        isSigningIn = true
        errorMessage = nil
        defer { isSigningIn = false }
        do {
            let me = try await api.signIn(
                email: email.trimmingCharacters(in: .whitespaces),
                password: password)
            apply(me)
            phase = .signedIn
            if notificationsEnabled {
                NotificationManager.shared.requestAuthorizationIfNeeded()
            }
            await refreshAll()
            startPolling()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? error.localizedDescription
        }
    }

    func signOut() {
        pollTask?.cancel()
        pollTask = nil
        didSeedSeenPostcards = false
        Keychain.deleteRefreshToken()
        let live = self.live
        let api = self.api
        Task {
            await live.stopNow()
            await api.signOut()
        }
        user = nil
        feeders = []
        feedItems = []
        collections = []
        analyses = [:]
        collectionMedia = [:]
        lastUpdated = nil
        phase = .signedOut
    }

    private func apply(_ me: MePayload) {
        if let user = me.user { self.user = user }
        if let feeders = me.feeders { self.feeders = feeders }
    }

    private func handle(_ error: Error) {
        if let bbError = error as? BirdBuddyError, case .sessionExpired = bbError {
            signOut()
            errorMessage = bbError.errorDescription
        } else {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? error.localizedDescription
        }
    }

    // MARK: - Refresh

    func refreshAll() async {
        guard phase == .signedIn, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            async let meTask = api.fetchMe()
            async let feedTask = api.fetchFeed(first: 30)
            async let collectionsTask = api.fetchCollections()
            let (me, feed, cols) = try await (meTask, feedTask, collectionsTask)
            apply(me)
            let newPostcards = detectNewPostcards(in: feed.items)
            feedItems = feed.items
            feedHasNextPage = feed.hasNextPage
            feedEndCursor = feed.endCursor
            collections = cols.sorted {
                ($0.lastVisit ?? .distantPast) > ($1.lastVisit ?? .distantPast)
            }
            lastUpdated = Date()
            errorMessage = nil
            await identifyNewPostcards(limit: 10)
            notifyAbout(newPostcards)
        } catch {
            handle(error)
        }
    }

    func loadMoreFeed() async {
        guard feedHasNextPage, let cursor = feedEndCursor else { return }
        do {
            let page = try await api.fetchFeed(first: 30, after: cursor)
            let known = Set(feedItems.map(\.id))
            let older = page.items.filter { !known.contains($0.id) }
            markSeen(older.filter(\.isNewPostcard).map(\.id))
            feedItems += older
            feedHasNextPage = page.hasNextPage
            feedEndCursor = page.endCursor
            await identifyNewPostcards(limit: 10)
        } catch {
            handle(error)
        }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard !Task.isCancelled else { return }
                await self?.refreshAll()
            }
        }
    }

    // MARK: - Postcards

    /// Auto-identify the newest uncollected postcards so the feed shows
    /// species + photos like the iPhone app. Capped per refresh; the rest
    /// get an "Identify" button. (Free accounts analyze on demand, so this
    /// triggers the same inference the phone app would.)
    private func identifyNewPostcards(limit: Int) async {
        let pending = feedItems
            .filter { $0.isNewPostcard && analyses[$0.id] == nil }
            .prefix(limit)
        for item in pending {
            await identify(item)
        }
    }

    func identify(_ item: FeedItem) async {
        guard analyses[item.id] == nil, !identifying.contains(item.id) else { return }
        identifying.insert(item.id)
        defer { identifying.remove(item.id) }
        do {
            analyses[item.id] = try await api.identifyPostcard(id: item.id)
        } catch {
            handle(error)
        }
    }

    func collect(_ item: FeedItem) async {
        guard !collecting.contains(item.id) else { return }
        collecting.insert(item.id)
        defer { collecting.remove(item.id) }
        do {
            let collected = try await api.collectPostcard(id: item.id)
            if let index = feedItems.firstIndex(where: { $0.id == item.id }) {
                feedItems[index] = collected
            }
            analyses[item.id] = nil
            if let cols = try? await api.fetchCollections() {
                collections = cols.sorted {
                    ($0.lastVisit ?? .distantPast) > ($1.lastVisit ?? .distantPast)
                }
            }
        } catch {
            handle(error)
        }
    }

    // MARK: - New-visitor notifications

    /// Compare a freshly fetched first page against the seen set. The
    /// first load of a session only seeds the set (no notifications for
    /// postcards that were already there); later arrivals are returned
    /// for notification. Seen ids update either way, so toggling
    /// notifications off never causes a backlog burst when re-enabled.
    private func detectNewPostcards(in items: [FeedItem]) -> [FeedItem] {
        let postcards = items.filter(\.isNewPostcard)
        if !didSeedSeenPostcards {
            didSeedSeenPostcards = true
            markSeen(postcards.map(\.id))
            return []
        }
        let seen = Set(seenPostcardIds)
        let fresh = postcards.filter { !seen.contains($0.id) }
        markSeen(fresh.map(\.id))
        return fresh
    }

    private func markSeen(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        var seen = seenPostcardIds
        let known = Set(seen)
        seen += ids.filter { !known.contains($0) }
        if seen.count > 200 { seen = Array(seen.suffix(200)) }
        seenPostcardIds = seen
        UserDefaults.standard.set(seen, forKey: Self.seenPostcardIdsKey)
    }

    private func notifyAbout(_ postcards: [FeedItem]) {
        guard notificationsEnabled, !postcards.isEmpty else { return }
        if postcards.count > 3 {
            NotificationManager.shared.notifyNewVisitor(
                postcardId: postcards[0].id,
                feederName: feeders.first?.displayName,
                speciesNames: [],
                thumbnailURL: nil,
                bodyOverride: "\(postcards.count) new visitors at your feeder — open Bird Buddy to see who.")
            return
        }
        for item in postcards {
            let analysis = analyses[item.id]
            let thumbnail = analysis?.medias?
                .first(where: { !$0.isVideo })?.thumbnail
                ?? analysis?.medias?.first?.thumbnail
            NotificationManager.shared.notifyNewVisitor(
                postcardId: item.id,
                feederName: analysis?.feeder?.name ?? feeders.first?.displayName,
                speciesNames: analysis?.speciesNames ?? [],
                thumbnailURL: thumbnail)
        }
    }

    // MARK: - Collections

    func loadCollectionMedia(_ collection: CollectionItem) async {
        guard collectionMedia[collection.id] == nil,
              !loadingCollections.contains(collection.id) else { return }
        loadingCollections.insert(collection.id)
        defer { loadingCollections.remove(collection.id) }
        do {
            collectionMedia[collection.id] =
                try await api.fetchCollectionMedia(collectionId: collection.id)
        } catch {
            handle(error)
        }
    }
}
