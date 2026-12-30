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

    private let api = BirdBuddyAPI { token in
        Keychain.saveRefreshToken(token)
    }
    private var pollTask: Task<Void, Never>?

    init() {
        Task { await restore() }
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
        Keychain.deleteRefreshToken()
        Task { await api.signOut() }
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
            feedItems = feed.items
            feedHasNextPage = feed.hasNextPage
            feedEndCursor = feed.endCursor
            collections = cols.sorted {
                ($0.lastVisit ?? .distantPast) > ($1.lastVisit ?? .distantPast)
            }
            lastUpdated = Date()
            errorMessage = nil
            await identifyNewPostcards(limit: 10)
        } catch {
            handle(error)
        }
    }

    func loadMoreFeed() async {
        guard feedHasNextPage, let cursor = feedEndCursor else { return }
        do {
            let page = try await api.fetchFeed(first: 30, after: cursor)
            let known = Set(feedItems.map(\.id))
            feedItems += page.items.filter { !known.contains($0.id) }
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
