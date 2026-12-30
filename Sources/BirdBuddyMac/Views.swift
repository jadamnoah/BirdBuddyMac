import SwiftUI

/// Observable holder used instead of @State: with Command Line Tools only
/// (no Xcode), the SwiftUIMacros plugin that @State expands to in recent
/// SDKs is unavailable, so local view state lives in @StateObject models.
final class ViewState<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}

final class LoginForm: ObservableObject {
    @Published var email = ""
    @Published var password = ""
}

// MARK: - Login

struct LoginView: View {
    @EnvironmentObject var state: AppState
    @StateObject private var form = LoginForm()

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "bird.fill")
                .font(.system(size: 56))
                .foregroundStyle(.teal)
            Text("Bird Buddy for Mac")
                .font(.largeTitle.bold())
            Text("Sign in with the email and password from your Bird Buddy account.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                TextField("Email", text: $form.email)
                    .textContentType(.emailAddress)
                    .autocorrectionDisabled()
                SecureField("Password", text: $form.password)
                    .textContentType(.password)
                    .onSubmit { signIn() }
            }
            .textFieldStyle(.roundedBorder)
            .frame(width: 320)

            if let error = state.errorMessage {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .frame(width: 380)
            }

            Button(action: signIn) {
                if state.isSigningIn {
                    ProgressView().controlSize(.small)
                } else {
                    Text("Sign In").frame(width: 120)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(form.email.isEmpty || form.password.isEmpty || state.isSigningIn)

            Text("Your password is sent only to Bird Buddy and never stored. Only a refresh token is kept, in your Mac's Keychain.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 380)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func signIn() {
        Task { await state.signIn(email: form.email, password: form.password) }
    }
}

// MARK: - Main

enum AppSection: String, CaseIterable, Identifiable {
    case feed = "Feed"
    case live = "Live"
    case collections = "Collections"
    case feeder = "Feeder"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .feed: return "rectangle.stack"
        case .live: return "video.fill"
        case .collections: return "square.grid.2x2"
        case .feeder: return "antenna.radiowaves.left.and.right"
        }
    }
}

struct MainView: View {
    @EnvironmentObject var state: AppState
    @StateObject private var selection = ViewState<AppSection?>(.feed)

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(AppSection.allCases) { section in
                    Button {
                        if selection.value == .live && section != .live {
                            state.live.stop()
                        }
                        selection.value = section
                    } label: {
                        Label(section.rawValue, systemImage: section.icon)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                selection.value == section
                                    ? Color.accentColor.opacity(0.18)
                                    : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 2) {
                    if let name = state.user?.name {
                        Text(name).font(.callout.bold())
                    }
                    if let email = state.user?.email {
                        Text(email).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
            }
            .padding(10)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            Group {
                switch selection.value ?? .feed {
                case .feed: FeedView()
                case .live: LiveView(live: state.live)
                case .collections: CollectionsView()
                case .feeder: FeederView()
                }
            }
            .toolbar {
                ToolbarItemGroup {
                    if let updated = state.lastUpdated {
                        Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        state.setNotificationsEnabled(!state.notificationsEnabled)
                    } label: {
                        Image(systemName: state.notificationsEnabled
                            ? "bell.fill" : "bell.slash")
                    }
                    .help(state.notificationsEnabled
                        ? "New-visitor notifications on — click to mute"
                        : "New-visitor notifications off — click to enable")
                    Button {
                        Task { await state.refreshAll() }
                    } label: {
                        if state.isRefreshing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .keyboardShortcut("r", modifiers: .command)
                    .help("Refresh (⌘R)")
                    Menu {
                        Button("Sign Out") { state.signOut() }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { state.errorMessage != nil && state.phase == .signedIn },
            set: { if !$0 { state.errorMessage = nil } }
        )) {
            Button("OK") { state.errorMessage = nil }
        } message: {
            Text(state.errorMessage ?? "")
        }
    }
}

// MARK: - Feed

struct FeedView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if state.feedItems.isEmpty && !state.isRefreshing {
                    ContentUnavailableView(
                        "No visits yet",
                        systemImage: "bird",
                        description: Text("When birds visit your feeder, their postcards will show up here."))
                        .padding(.top, 60)
                }
                ForEach(state.feedItems) { item in
                    FeedCard(item: item)
                }
                if state.feedHasNextPage {
                    Button("Load older") {
                        Task { await state.loadMoreFeed() }
                    }
                    .padding(.vertical, 8)
                }
            }
            .padding()
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Feed")
    }
}

struct FeedCard: View {
    @EnvironmentObject var state: AppState
    var item: FeedItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var header: some View {
        HStack {
            Text(title).font(.headline)
            if item.hasNewSpecies == true {
                badge("New species!", color: .orange)
            }
            if item.hasMysteryVisitor == true {
                badge("Mystery visitor", color: .purple)
            }
            Spacer()
            if let date = item.createdDate {
                Text(date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.bold())
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundStyle(color)
    }

    private var title: String {
        if item.isNewPostcard {
            let names = state.analyses[item.id]?.speciesNames ?? []
            return names.isEmpty ? "New visitor" : names.joined(separator: ", ")
        }
        if item.isCollectedPostcard {
            return item.speciesNames.isEmpty
                ? "Collected postcard"
                : item.speciesNames.joined(separator: ", ")
        }
        switch item.typename {
        case "FeedItemSpeciesUnlocked":
            return "Unlocked: \(item.collection?.displayName ?? "new species")"
        case "FeedItemSpeciesSighting":
            return item.collection?.displayName ?? "Sighting"
        case "FeedItemMysteryVisitorNotRecognized":
            return "Mystery visitor"
        case "FeedItemMysteryVisitorResolved":
            return "Mystery visitor identified"
        case "FeedItemMediaLiked":
            return "Someone liked a photo"
        case "FeedItemFeederInvitationConfirmed":
            return "\(item.approvedByUsername ?? "Someone") joined \(item.feeder?.name ?? "your feeder")"
        case "FeedItemFeederInvitationDeclined":
            return "\(item.declinedByUsername ?? "Someone") declined an invitation"
        case "FeedItemFeederMemberDeleted":
            return "\(item.removedByUsername ?? "A member") was removed"
        default:
            return "Bird Buddy update"
        }
    }

    @ViewBuilder private var content: some View {
        if item.isNewPostcard {
            if let analysis = state.analyses[item.id] {
                if analysis.speciesNames.isEmpty {
                    Text("Bird Buddy couldn't identify this visitor yet.")
                        .foregroundStyle(.secondary)
                }
                if let medias = analysis.medias, !medias.isEmpty {
                    MediaStrip(medias: medias, title: title)
                }
                HStack {
                    Button {
                        Task { await state.collect(item) }
                    } label: {
                        if state.collecting.contains(item.id) {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Collect", systemImage: "tray.and.arrow.down")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.collecting.contains(item.id))
                    Text("Adds this visit to your collections.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if state.identifying.contains(item.id) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Identifying visitor…").foregroundStyle(.secondary)
                }
            } else {
                Button("Identify this visitor") {
                    Task { await state.identify(item) }
                }
            }
        } else if let medias = item.medias, !medias.isEmpty {
            MediaStrip(medias: medias, title: title)
        } else if let media = item.media {
            MediaStrip(medias: [media], title: title)
        }
    }
}

// MARK: - Live

struct LiveView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var live: LiveStreamController
    @StateObject private var selectedFeederId = ViewState<String?>(nil)

    private var feeder: Feeder? {
        if let id = selectedFeederId.value,
           let match = state.feeders.first(where: { $0.id == id }) {
            return match
        }
        return state.feeders.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                if state.feeders.count > 1 {
                    Picker("Feeder", selection: Binding(
                        get: { selectedFeederId.value ?? state.feeders.first?.id },
                        set: { selectedFeederId.value = $0 }
                    )) {
                        ForEach(state.feeders) { feeder in
                            Text(feeder.displayName).tag(feeder.id as String?)
                        }
                    }
                    .frame(maxWidth: 260)
                    .disabled(live.isActive)
                } else if let feeder {
                    Text(feeder.displayName).font(.headline)
                }
                Spacer()
                if live.isActive {
                    Button(role: .destructive) {
                        live.stop()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(live.phase == .stopping)
                } else {
                    Button {
                        if let feeder { live.start(feeder: feeder) }
                    } label: {
                        Label("Start live stream", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(feeder == nil
                        || feeder.flatMap { LiveStreamController.nonStreamableReason(for: $0) } != nil)
                }
            }

            videoArea

            statusArea

            Text("Bird Buddy allows one live session per account — close the phone app if the stream won't start. The feeder doesn't record postcards while streaming, and streaming uses battery, so it stops automatically after 5 minutes.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle("Live")
        .onDisappear { live.stop() }
    }

    @ViewBuilder private var videoArea: some View {
        ZStack {
            Color.black
            if let url = live.streamURL {
                VideoPlayerView(url: url)
            } else {
                VStack(spacing: 12) {
                    if live.phase == .starting || live.phase == .stopping {
                        ProgressView()
                            .controlSize(.large)
                            .colorInvert()
                    } else {
                        Image(systemName: "video.slash")
                            .font(.system(size: 44))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Text(placeholderText)
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }
            if live.phase == .streaming {
                VStack {
                    HStack {
                        Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.red, in: Capsule())
                            .foregroundStyle(.white)
                        Spacer()
                        if let remaining = live.secondsRemaining {
                            Text("Auto-off in \(remaining / 60):\(String(format: "%02d", remaining % 60))")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.65), in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                    Spacer()
                }
                .padding(12)
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .frame(maxHeight: 560)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var placeholderText: String {
        switch live.phase {
        case .starting:
            return live.statusText
        case .stopping:
            return "Stopping…"
        case .error:
            return "Stream not running."
        case .idle, .streaming:
            if state.feeders.isEmpty {
                return "No feeder found on this account."
            }
            if let feeder,
               let reason = LiveStreamController.nonStreamableReason(for: feeder) {
                return reason
            }
            return "Press Start live stream to watch your feeder live."
        }
    }

    @ViewBuilder private var statusArea: some View {
        switch live.phase {
        case .error(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        case .streaming:
            Label("Live\(live.feederName.map { " — \($0)" } ?? "")",
                  systemImage: "dot.radiowaves.left.and.right")
                .foregroundStyle(.green)
        case .starting, .stopping:
            Text(live.statusText).foregroundStyle(.secondary)
        case .idle:
            Text(live.statusText).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Collections

struct CollectionsView: View {
    @EnvironmentObject var state: AppState
    private let columns = [GridItem(.adaptive(minimum: 190), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if state.collections.isEmpty && !state.isRefreshing {
                    ContentUnavailableView(
                        "No collections yet",
                        systemImage: "square.grid.2x2",
                        description: Text("Collect postcards from the feed and species will appear here."))
                        .padding(.top, 60)
                }
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(state.collections) { collection in
                        NavigationLink(value: collection.id) {
                            CollectionCard(collection: collection)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Collections")
            .navigationDestination(for: String.self) { id in
                if let collection = state.collections.first(where: { $0.id == id }) {
                    CollectionDetailView(collection: collection)
                }
            }
        }
    }
}

struct CollectionCard: View {
    var collection: CollectionItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: collection.cover?.thumbnail) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: "bird").foregroundStyle(.secondary)
                }
            }
            .frame(height: 140)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12))

            HStack {
                Text(collection.displayName)
                    .font(.headline)
                    .lineLimit(1)
                if collection.markedAsNew == true {
                    Text("NEW")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.orange.opacity(0.25), in: Capsule())
                        .foregroundStyle(.orange)
                }
            }
            Text("\(collection.visitsAllTime ?? 0) visits")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let last = collection.lastVisit {
                Text("Last seen \(last.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct CollectionDetailView: View {
    @EnvironmentObject var state: AppState
    var collection: CollectionItem
    @StateObject private var selected = ViewState<MediaItem?>(nil)
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        ScrollView {
            if state.loadingCollections.contains(collection.id) {
                ProgressView().padding(.top, 60)
            } else if let medias = state.collectionMedia[collection.id] {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(medias.sorted { ($0.media?.isVideo ?? false) && !($1.media?.isVideo ?? false) }) { entry in
                        if let media = entry.media {
                            MediaThumbnail(media: media, size: 150) {
                                selected.value = media
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle(collection.displayName)
        .task { await state.loadCollectionMedia(collection) }
        .sheet(item: $selected.value) { media in
            MediaViewer(media: media, title: collection.displayName)
        }
    }
}

// MARK: - Feeder

struct FeederView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if state.feeders.isEmpty {
                    ContentUnavailableView(
                        "No feeder found",
                        systemImage: "antenna.radiowaves.left.and.right",
                        description: Text("No Bird Buddy feeder is associated with this account."))
                        .padding(.top, 60)
                }
                ForEach(state.feeders) { feeder in
                    FeederCard(feeder: feeder)
                }
            }
            .padding()
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Feeder")
    }
}

struct FeederCard: View {
    var feeder: Feeder

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "bird.fill").foregroundStyle(.teal)
                Text(feeder.displayName).font(.title3.bold())
                Spacer()
                Text(pretty(feeder.state))
                    .font(.callout.bold())
                    .foregroundStyle(feeder.state == "OFFLINE" ? .red : .green)
            }
            if let location = feeder.locationText {
                Label(location, systemImage: "mappin.and.ellipse")
                    .foregroundStyle(.secondary)
            }
            if feeder.isPending {
                Text("Invitation pending — waiting for the feeder owner to approve access.")
                    .foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                    GridRow {
                        metric("Battery", batteryText, icon: "battery.75percent")
                        metric("Food", pretty(feeder.food?.state), icon: "leaf")
                    }
                    GridRow {
                        metric("Wi-Fi signal", signalText, icon: "wifi")
                        metric("Temperature", temperatureText, icon: "thermometer.medium")
                    }
                    GridRow {
                        metric("Audio in videos",
                               feeder.audioEnabled.map { $0 ? "On" : "Off" } ?? "—",
                               icon: "speaker.wave.2")
                        metric("Power profile", pretty(feeder.powerProfile), icon: "bolt")
                    }
                }
                if let percentage = feeder.battery?.percentage {
                    ProgressView(value: Double(percentage), total: 100)
                        .tint(percentage <= 20 ? .red : .green)
                }
                if let firmware = feeder.firmwareVersion {
                    Text("Firmware \(firmware)"
                         + (feeder.availableFirmwareVersion != nil
                            && feeder.availableFirmwareVersion != firmware
                            ? " — update to \(feeder.availableFirmwareVersion!) available in the phone app"
                            : ""))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func metric(_ label: String, _ value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(label, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value).font(.body.bold())
        }
    }

    private var batteryText: String {
        guard let battery = feeder.battery, let percentage = battery.percentage else {
            return "—"
        }
        return "\(percentage)%\(battery.charging == true ? " (charging)" : "")"
    }

    private var signalText: String {
        var parts: [String] = []
        if feeder.signal?.state != nil { parts.append(pretty(feeder.signal?.state)) }
        if let value = feeder.signal?.value { parts.append("\(value) dBm") }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private var temperatureText: String {
        guard let value = feeder.temperature?.value else { return "—" }
        return "\(value)°"
    }

    /// READY_TO_STREAM -> "Ready to stream", HIGH -> "High"
    private func pretty(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "—" }
        let words = raw.lowercased().split(separator: "_").map(String.init)
        guard let first = words.first else { return raw }
        return ([first.capitalized] + words.dropFirst()).joined(separator: " ")
    }
}
