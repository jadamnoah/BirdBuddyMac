import Foundation

enum BirdBuddyError: LocalizedError {
    case invalidCredentials
    case sessionExpired
    case network(String)
    case http(Int)
    case graphql(String)
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Sign-in failed. Check your email and password — this app needs the email + password you use in the Bird Buddy app (Apple/Google sign-in won't work here)."
        case .sessionExpired:
            return "Your session expired. Please sign in again."
        case .network(let message):
            return "Network problem: \(message)"
        case .http(let code):
            return "Bird Buddy's server returned HTTP \(code). Try again in a bit."
        case .graphql(let message):
            return "Bird Buddy API error: \(message)"
        case .unexpectedResponse:
            return "Unexpected response from Bird Buddy. The unofficial API may have changed."
        }
    }
}

/// Minimal JSON value for GraphQL variables.
enum JSONValue: Encodable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case object([String: JSONValue])

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

private struct GraphQLRequest: Encodable {
    var query: String
    var variables: [String: JSONValue]
}

private struct GraphQLResponse<Data: Decodable>: Decodable {
    var data: Data?
    var errors: [GraphQLError]?
}

private struct GraphQLError: Decodable {
    var message: String?
    var extensions: Extensions?
    struct Extensions: Decodable { var code: String? }
}

/// Client for Bird Buddy's unofficial GraphQL API, mirroring pybirdbuddy:
/// emailSignIn -> access/refresh tokens, refresh-token exchange, Bearer +
/// Accept-Language headers, one retry after AUTH_TOKEN_EXPIRED_ERROR.
actor BirdBuddyAPI {
    private let endpoint = URL(string: "https://graphql.app-api.prod.aws.mybirdbuddy.com/graphql")!
    private var accessToken: String?
    private var refreshToken: String?
    /// Called whenever a (rotated) refresh token arrives, so the app can
    /// persist it to the Keychain. The password is never persisted.
    private let onRefreshToken: @Sendable (String) -> Void

    init(onRefreshToken: @escaping @Sendable (String) -> Void) {
        self.onRefreshToken = onRefreshToken
    }

    // MARK: - Auth

    private struct SignInData: Decodable {
        var authEmailSignIn: Result
        struct Result: Decodable {
            var typename: String?
            var accessToken: String?
            var refreshToken: String?
            var me: MePayload?
            var items: [ProblemItem]?
            enum CodingKeys: String, CodingKey {
                case accessToken, refreshToken, me, items
                case typename = "__typename"
            }
        }
        struct ProblemItem: Decodable {
            var field: String?
            var kind: String?
        }
    }

    func signIn(email: String, password: String) async throws -> MePayload {
        let data: SignInData = try await execute(
            query: Queries.signIn,
            variables: ["emailSignInInput": .object([
                "email": .string(email),
                "password": .string(password),
            ])],
            authenticated: false
        )
        let result = data.authEmailSignIn
        guard result.typename == "Auth",
              let access = result.accessToken,
              let refresh = result.refreshToken else {
            throw BirdBuddyError.invalidCredentials
        }
        accessToken = access
        refreshToken = refresh
        onRefreshToken(refresh)
        return result.me ?? MePayload(user: nil, feeders: nil)
    }

    /// Restore a session from a Keychain refresh token, then load profile.
    func restoreSession(refreshToken token: String) async throws -> MePayload {
        refreshToken = token
        accessToken = nil
        do {
            try await refreshAccessToken()
        } catch {
            throw BirdBuddyError.sessionExpired
        }
        return try await fetchMe()
    }

    func signOut() {
        accessToken = nil
        refreshToken = nil
    }

    private struct RefreshData: Decodable {
        var authRefreshToken: Tokens
        struct Tokens: Decodable {
            var accessToken: String?
            var refreshToken: String?
        }
    }

    private func refreshAccessToken() async throws {
        guard let token = refreshToken else { throw BirdBuddyError.sessionExpired }
        let data: RefreshData = try await execute(
            query: Queries.refreshAuthToken,
            variables: ["refreshTokenInput": .object(["token": .string(token)])],
            authenticated: false
        )
        guard let access = data.authRefreshToken.accessToken else {
            throw BirdBuddyError.sessionExpired
        }
        accessToken = access
        if let rotated = data.authRefreshToken.refreshToken {
            refreshToken = rotated
            onRefreshToken(rotated)
        }
    }

    // MARK: - Queries

    private struct MeData: Decodable { var me: MePayload }

    func fetchMe() async throws -> MePayload {
        let data: MeData = try await execute(query: Queries.me)
        return data.me
    }

    struct FeedPage {
        var items: [FeedItem]
        var hasNextPage: Bool
        var endCursor: String?
    }

    private struct FeedData: Decodable {
        var me: MeFeed
        struct MeFeed: Decodable { var feed: Connection }
        struct Connection: Decodable {
            var edges: [Edge]?
            var pageInfo: PageInfo?
        }
        struct Edge: Decodable { var cursor: String?; var node: FeedItem }
        struct PageInfo: Decodable {
            var hasNextPage: Bool?
            var endCursor: String?
        }
    }

    func fetchFeed(first: Int = 30, after: String? = nil) async throws -> FeedPage {
        var variables: [String: JSONValue] = ["first": .int(min(max(first, 1), 100))]
        if let after { variables["after"] = .string(after) }
        let data: FeedData = try await execute(query: Queries.feed, variables: variables)
        let connection = data.me.feed
        return FeedPage(
            items: (connection.edges ?? []).map(\.node),
            hasNextPage: connection.pageInfo?.hasNextPage ?? false,
            endCursor: connection.pageInfo?.endCursor
        )
    }

    private struct CollectionsData: Decodable {
        var me: MeCollections
        struct MeCollections: Decodable { var collections: [CollectionItem]? }
    }

    func fetchCollections() async throws -> [CollectionItem] {
        let data: CollectionsData = try await execute(query: Queries.collections)
        return data.me.collections ?? []
    }

    private struct CollectionMediaData: Decodable {
        var collection: CollectionNode?
        struct CollectionNode: Decodable { var media: Connection? }
        struct Connection: Decodable {
            var edges: [Edge]?
            var pageInfo: PageInfo?
        }
        struct Edge: Decodable { var node: CollectionMedia }
        struct PageInfo: Decodable {
            var hasNextPage: Bool?
            var endCursor: String?
        }
    }

    /// All media in a collection, following pagination (capped at 5 pages).
    func fetchCollectionMedia(collectionId: String) async throws -> [CollectionMedia] {
        var results: [CollectionMedia] = []
        var after: String?
        for _ in 0..<5 {
            var variables: [String: JSONValue] = [
                "collectionId": .string(collectionId),
                "first": .int(50),
            ]
            if let after { variables["after"] = .string(after) }
            let data: CollectionMediaData = try await execute(
                query: Queries.collectionsMedia, variables: variables)
            guard let connection = data.collection?.media else { break }
            results += (connection.edges ?? []).map(\.node)
            guard connection.pageInfo?.hasNextPage == true,
                  let cursor = connection.pageInfo?.endCursor else { break }
            after = cursor
        }
        return results
    }

    private struct IdentifyData: Decodable {
        var inferenceExternalPostcardReanalyze: Payload
        struct Payload: Decodable { var updatedFeedItem: PostcardAnalysis? }
    }

    /// Identify a new postcard's visitor (species + media) without collecting.
    func identifyPostcard(id: String) async throws -> PostcardAnalysis {
        let data: IdentifyData = try await execute(
            query: Queries.postcardReanalyze,
            variables: ["feedItemId": .string(id)]
        )
        guard let analysis = data.inferenceExternalPostcardReanalyze.updatedFeedItem else {
            throw BirdBuddyError.unexpectedResponse
        }
        return analysis
    }

    private struct CollectData: Decodable {
        var postcardCollect: Payload
        struct Payload: Decodable { var collectedPostcard: FeedItem? }
    }

    /// Collect a postcard. Like pybirdbuddy, identify first (idempotent),
    /// then collect with share=false.
    func collectPostcard(id: String) async throws -> FeedItem {
        _ = try? await identifyPostcard(id: id)
        let data: CollectData = try await execute(
            query: Queries.postcardCollect,
            variables: [
                "feedItemId": .string(id),
                "postcardCollectInput": .object(["share": .bool(false)]),
            ]
        )
        guard let collected = data.postcardCollect.collectedPostcard else {
            throw BirdBuddyError.unexpectedResponse
        }
        return collected
    }

    // MARK: - Livestream (watching session)

    private struct WatchingStartData: Decodable { var watchingStartV2: WatchingResult }
    private struct WatchingCheckData: Decodable { var watchingStartCheck: WatchingResult }
    private struct WatchingKeepData: Decodable { var watchingActiveKeep: WatchingSession? }
    private struct WatchingStopData: Decodable { var watchingActiveStop: WatchingSession? }
    private struct WatchingCooldownData: Decodable {
        var watchingCooldown: Result
        struct Result: Decodable {
            var typename: String?
            var success: Bool?
            enum CodingKeys: String, CodingKey {
                case success
                case typename = "__typename"
            }
        }
    }

    /// Start a livestream session for a feeder. One session per account.
    func watchingStart(feederId: String) async throws -> WatchingResult {
        let data: WatchingStartData = try await execute(
            query: Queries.watchingStart,
            variables: ["startWatchingInput": .object(["feederId": .string(feederId)])])
        return data.watchingStartV2
    }

    /// Poll while the feeder wakes up / the stream warms up.
    func watchingStartCheck(feederId: String) async throws -> WatchingResult {
        let data: WatchingCheckData = try await execute(
            query: Queries.watchingStartCheck,
            variables: ["startWatchingInput": .object(["feederId": .string(feederId)])])
        return data.watchingStartCheck
    }

    /// Keepalive; the server drops the session after ~30s without it.
    func watchingKeep() async throws -> WatchingSession? {
        let data: WatchingKeepData = try await execute(query: Queries.watchingKeep)
        return data.watchingActiveKeep
    }

    func watchingStop() async throws -> WatchingSession? {
        let data: WatchingStopData = try await execute(query: Queries.watchingStop)
        return data.watchingActiveStop
    }

    /// Release the session slot after stopping/failing so the next start
    /// (here or in the phone app) is not blocked.
    func watchingCooldown() async throws {
        let _: WatchingCooldownData = try await execute(query: Queries.watchingCooldown)
    }

    // MARK: - Transport

    private func execute<T: Decodable>(
        query: String,
        variables: [String: JSONValue] = [:],
        authenticated: Bool = true,
        isRetry: Bool = false
    ) async throws -> T {
        if authenticated && accessToken == nil {
            try await refreshAccessToken()
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if authenticated, let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("en", forHTTPHeaderField: "Accept-Language")
        }
        request.httpBody = try JSONEncoder().encode(
            GraphQLRequest(query: query, variables: variables))

        let body: Data
        let response: URLResponse
        do {
            (body, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw BirdBuddyError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw BirdBuddyError.http(http.statusCode)
        }

        let decoded: GraphQLResponse<T>
        do {
            decoded = try JSONDecoder().decode(GraphQLResponse<T>.self, from: body)
        } catch {
            // Maybe it's an errors-only payload with a different data shape.
            if let errorsOnly = try? JSONDecoder().decode(
                GraphQLResponse<EmptyData>.self, from: body),
               let errors = errorsOnly.errors, !errors.isEmpty {
                return try await handleErrors(
                    errors, query: query, variables: variables,
                    authenticated: authenticated, isRetry: isRetry)
            }
            throw BirdBuddyError.unexpectedResponse
        }
        if let errors = decoded.errors, !errors.isEmpty {
            return try await handleErrors(
                errors, query: query, variables: variables,
                authenticated: authenticated, isRetry: isRetry)
        }
        guard let data = decoded.data else { throw BirdBuddyError.unexpectedResponse }
        return data
    }

    private struct EmptyData: Decodable {}

    private func handleErrors<T: Decodable>(
        _ errors: [GraphQLError],
        query: String,
        variables: [String: JSONValue],
        authenticated: Bool,
        isRetry: Bool
    ) async throws -> T {
        if errors.contains(where: { $0.extensions?.code == "AUTH_TOKEN_EXPIRED_ERROR" }) {
            guard authenticated, !isRetry else { throw BirdBuddyError.sessionExpired }
            accessToken = nil
            do {
                try await refreshAccessToken()
            } catch {
                throw BirdBuddyError.sessionExpired
            }
            return try await execute(
                query: query, variables: variables,
                authenticated: authenticated, isRetry: true)
        }
        let message = errors.compactMap(\.message).joined(separator: "; ")
        throw BirdBuddyError.graphql(message.isEmpty ? "unknown error" : message)
    }
}
