import Foundation

/// Live-stream ("watching") session controller.
///
/// Protocol (from barloew/birdbuddy-livestream, MIT): watchingStartV2,
/// then poll watchingStartCheck every 3s until WatchingActiveResult
/// carries an HLS streamUrl; watchingActiveKeep every 25s or the server
/// drops the session (~30s timeout); watchingActiveStop +
/// watchingCooldown to release the one-session-per-account slot.
/// The feeder does not record postcards while streaming, and streaming
/// drains the battery, so sessions auto-stop after 5 minutes.
@MainActor
final class LiveStreamController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case starting
        case streaming
        case stopping
        case error(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var statusText = "Not streaming."
    @Published private(set) var streamURL: URL?
    @Published private(set) var feederName: String?
    /// Seconds until the 5-minute auto-off, while streaming.
    @Published private(set) var secondsRemaining: Int?

    private let api: BirdBuddyAPI
    private var startTask: Task<Void, Never>?
    private var keepaliveTask: Task<Void, Never>?
    private var tickerTask: Task<Void, Never>?
    /// Bumped on every start/stop so stale async work can bail out.
    private var generation = 0

    static let autoOffSeconds = 300
    private static let startTimeoutSeconds = 90
    private static let activeWithoutURLLimit = 4
    private static let keepaliveMissesBeforeLost = 3

    /// Feeder states that genuinely rule out a livestream.
    static let nonStreamableStates: Set<String> = [
        "DEEP_SLEEP", "OFFLINE", "FIRMWARE_UPDATE",
        "FACTORY_RESET", "PENDING_FACTORY_RESET", "PENDING_REMOVAL",
    ]

    init(api: BirdBuddyAPI) {
        self.api = api
    }

    var isActive: Bool {
        phase == .starting || phase == .streaming || phase == .stopping
    }

    /// Why this feeder can't stream right now, or nil if worth trying.
    static func nonStreamableReason(for feeder: Feeder) -> String? {
        guard let state = feeder.state,
              nonStreamableStates.contains(state) else { return nil }
        switch state {
        case "DEEP_SLEEP":
            return "Your feeder is asleep (deep sleep) right now, so it can't stream. It should wake on its own — try again in a bit."
        case "OFFLINE":
            return "Your feeder is offline, so it can't stream. Check its Wi-Fi and battery in the phone app."
        case "FIRMWARE_UPDATE":
            return "Your feeder is updating its firmware. Wait for that to finish, then try again."
        case "FACTORY_RESET", "PENDING_FACTORY_RESET":
            return "Your feeder is being factory-reset, so it can't stream right now."
        case "PENDING_REMOVAL":
            return "This feeder is pending removal from your account, so it can't stream."
        default:
            return "Your feeder can't stream right now (\(state))."
        }
    }

    // MARK: - Start

    func start(feeder: Feeder) {
        guard !isActive else { return }
        if let reason = Self.nonStreamableReason(for: feeder) {
            phase = .error(reason)
            statusText = reason
            return
        }
        generation += 1
        let gen = generation
        feederName = feeder.displayName
        streamURL = nil
        secondsRemaining = nil
        phase = .starting
        statusText = "Waking your feeder…"
        startTask = Task { [weak self] in
            await self?.runStart(feederId: feeder.id, generation: gen)
        }
    }

    private func runStart(feederId: String, generation gen: Int) async {
        var activeWithoutURL = 0
        let deadline = Date().addingTimeInterval(TimeInterval(Self.startTimeoutSeconds))
        var result: WatchingResult?
        do {
            result = try await api.watchingStart(feederId: feederId)
            while true {
                guard gen == generation, !Task.isCancelled else { return }
                guard let current = result else { break }

                if current.isFailed {
                    await fail(
                        message: failureMessage(reason: current.failedReason),
                        generation: gen)
                    return
                }
                if current.isActive {
                    if let url = current.watching?.streamURL {
                        beginStreaming(url: url, generation: gen)
                        return
                    }
                    activeWithoutURL += 1
                    if activeWithoutURL >= Self.activeWithoutURLLimit {
                        await fail(
                            message: "Bird Buddy says a stream is running but won't hand over its address — the phone app may be holding the session. Close the Bird Buddy phone app completely, wait a moment, and try again.",
                            generation: gen)
                        return
                    }
                    statusText = "Stream is starting…"
                } else {
                    // In progress (or an unrecognized result): keep polling.
                    statusText = "Waking your feeder… this can take up to a minute."
                }

                if Date() >= deadline {
                    await fail(
                        message: "The feeder didn't start streaming in time. It may be asleep or have a weak Wi-Fi signal — try again in a bit.",
                        generation: gen)
                    return
                }
                try await Task.sleep(for: .seconds(3))
                guard gen == generation, !Task.isCancelled else { return }
                result = try await api.watchingStartCheck(feederId: feederId)
            }
        } catch is CancellationError {
            return
        } catch {
            guard gen == generation else { return }
            await fail(
                message: "Couldn't start the live stream: \(describe(error))",
                generation: gen)
        }
    }

    private func failureMessage(reason: String?) -> String {
        var message = "The feeder couldn't start streaming."
        if let reason, !reason.isEmpty {
            let pretty = reason.lowercased().replacingOccurrences(of: "_", with: " ")
            message += " Bird Buddy reported: \(pretty)."
        }
        message += " A weak Wi-Fi signal at the feeder is the usual cause — check the signal on the Feeder tab and try again."
        return message
    }

    private func beginStreaming(url: URL, generation gen: Int) {
        guard gen == generation else { return }
        streamURL = url
        phase = .streaming
        statusText = "Live"
        secondsRemaining = Self.autoOffSeconds
        startKeepalive(generation: gen)
        startTicker(generation: gen)
    }

    // MARK: - Keepalive + auto-off

    private func startKeepalive(generation gen: Int) {
        keepaliveTask?.cancel()
        keepaliveTask = Task { [weak self] in
            var statelessMisses = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled, let self, gen == self.generation else { return }
                do {
                    let session = try await self.api.watchingKeep()
                    guard gen == self.generation else { return }
                    if let state = session?.state {
                        if state != "ACTIVE" {
                            self.sessionLost(generation: gen)
                            return
                        }
                        statelessMisses = 0
                    } else {
                        statelessMisses += 1
                        if statelessMisses >= Self.keepaliveMissesBeforeLost {
                            self.sessionLost(generation: gen)
                            return
                        }
                    }
                } catch {
                    guard gen == self.generation else { return }
                    statelessMisses += 1
                    if statelessMisses >= Self.keepaliveMissesBeforeLost {
                        self.sessionLost(generation: gen)
                        return
                    }
                }
            }
        }
    }

    private func startTicker(generation gen: Int) {
        tickerTask?.cancel()
        tickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, gen == self.generation else { return }
                guard let remaining = self.secondsRemaining else { return }
                if remaining <= 1 {
                    self.secondsRemaining = 0
                    await self.stopNow(
                        note: "Stopped automatically after 5 minutes to save the feeder's battery. Start it again any time.")
                    return
                }
                self.secondsRemaining = remaining - 1
            }
        }
    }

    private func sessionLost(generation gen: Int) {
        guard gen == generation else { return }
        generation += 1
        keepaliveTask?.cancel()
        tickerTask?.cancel()
        streamURL = nil
        secondsRemaining = nil
        let message = "The live stream ended — the session was lost (the phone app may have taken over, or the feeder's connection dropped). You can start it again."
        phase = .error(message)
        statusText = message
        let api = self.api
        Task {
            _ = try? await api.watchingStop()
            try? await api.watchingCooldown()
        }
    }

    // MARK: - Stop

    /// Fire-and-forget stop (leaving the Live tab, auto-off handled
    /// internally, sign-out goes through stopNow for ordering).
    func stop() {
        guard isActive else { return }
        Task { await stopNow(note: "Not streaming.") }
    }

    func stopNow(note: String = "Not streaming.") async {
        guard isActive else { return }
        generation += 1
        startTask?.cancel()
        keepaliveTask?.cancel()
        tickerTask?.cancel()
        startTask = nil
        keepaliveTask = nil
        tickerTask = nil
        phase = .stopping
        statusText = "Stopping…"
        streamURL = nil
        secondsRemaining = nil
        _ = try? await api.watchingStop()
        try? await api.watchingCooldown()
        phase = .idle
        statusText = note
    }

    private func fail(message: String, generation gen: Int) async {
        guard gen == generation else { return }
        generation += 1
        keepaliveTask?.cancel()
        tickerTask?.cancel()
        streamURL = nil
        secondsRemaining = nil
        phase = .error(message)
        statusText = message
        // Best effort: release the session slot for the next attempt.
        _ = try? await api.watchingStop()
        try? await api.watchingCooldown()
    }

    private func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
