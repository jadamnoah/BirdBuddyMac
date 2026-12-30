import AppKit
import SwiftUI

@main
struct BirdBuddyMacApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Bird Buddy", id: "main") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1100, height: 750)

        MenuBarExtra {
            MenuBarView()
                .environmentObject(state)
        } label: {
            Image(systemName: "bird.fill")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Menu bar (system tray) popover: feeder status at a glance.
struct MenuBarView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "bird.fill").foregroundStyle(.teal)
                Text("Bird Buddy").font(.headline)
                Spacer()
                if let updated = state.lastUpdated {
                    Text(updated.formatted(date: .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if state.phase != .signedIn {
                Text("Not signed in — open the app to sign in.")
                    .foregroundStyle(.secondary)
            } else if let feeder = state.feeders.first {
                Text(feeder.displayName).font(.callout.bold())
                if let pct = feeder.battery?.percentage {
                    Label("Battery \(pct)%\(feeder.battery?.charging == true ? " (charging)" : "")",
                          systemImage: "battery.75percent")
                }
                if let food = feeder.food?.state {
                    Label("Food: \(food.lowercased())", systemImage: "leaf")
                }
                if let latest = state.feedItems.first {
                    let names = state.analyses[latest.id]?.speciesNames ?? latest.speciesNames
                    if !names.isEmpty {
                        Label("Latest visitor: \(names.joined(separator: ", "))",
                              systemImage: "bird")
                    }
                }
                let newCount = state.feedItems.filter(\.isNewPostcard).count
                if newCount > 0 {
                    Label("\(newCount) new postcard\(newCount == 1 ? "" : "s") to collect",
                          systemImage: "tray.and.arrow.down")
                }
            } else {
                Text("No feeder found.").foregroundStyle(.secondary)
            }
            Divider()
            Toggle("New-visitor notifications", isOn: Binding(
                get: { state.notificationsEnabled },
                set: { state.setNotificationsEnabled($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            HStack {
                Button("Open Bird Buddy") {
                    openWindow(id: "main")
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                Button("Refresh") {
                    Task { await state.refreshAll() }
                }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 300)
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
