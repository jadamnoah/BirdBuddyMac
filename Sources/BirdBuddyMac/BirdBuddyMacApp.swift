import SwiftUI

@main
struct BirdBuddyMacApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Bird Buddy") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1100, height: 750)
    }
}

struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        switch state.phase {
        case .restoring:
            VStack(spacing: 12) {
                ProgressView()
                Text("Connecting to Bird Buddy…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .signedOut:
            LoginView()
        case .signedIn:
            MainView()
        }
    }
}
