import AppKit
import Foundation
import UserNotifications

/// New-visitor notifications via UserNotifications. Best-effort by
/// design: authorization denial, a failed thumbnail download, or a
/// missing attachment never blocks or breaks anything else.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private var didRequestAuthorization = false

    /// nil when running unbundled (`swift run`): UserNotifications
    /// requires an app bundle and would crash without one.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    private override init() {
        super.init()
        center?.delegate = self
    }

    /// Ask once per launch (macOS only prompts the first time ever;
    /// after a denial this is a no-op and notifications just don't show).
    func requestAuthorizationIfNeeded() {
        guard !didRequestAuthorization else { return }
        didRequestAuthorization = true
        center?.requestAuthorization(
            options: [.alert, .sound]
        ) { _, _ in }
    }

    func notifyNewVisitor(
        postcardId: String,
        feederName: String?,
        speciesNames: [String],
        thumbnailURL: URL?,
        bodyOverride: String? = nil
    ) {
        let content = UNMutableNotificationContent()
        content.title = feederName.map { "New visitor at \($0)" } ?? "New visitor"
        content.body = bodyOverride ?? (speciesNames.isEmpty
            ? "A bird just visited your feeder — open Bird Buddy to see who."
            : "\(speciesNames.joined(separator: ", ")) just visited your feeder.")
        content.sound = .default

        let identifier = "postcard-\(postcardId)"
        guard let thumbnailURL else {
            deliver(identifier: identifier, content: content)
            return
        }
        // Download the thumbnail to a temp file for the attachment;
        // deliver without it if anything goes wrong.
        Task {
            if let attachment = await Self.makeAttachment(from: thumbnailURL) {
                content.attachments = [attachment]
            }
            deliver(identifier: identifier, content: content)
        }
    }

    private func deliver(identifier: String, content: UNMutableNotificationContent) {
        let request = UNNotificationRequest(
            identifier: identifier, content: content, trigger: nil)
        center?.add(request) { _ in }
    }

    private static func makeAttachment(from url: URL) async -> UNNotificationAttachment? {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("birdbuddy-\(UUID().uuidString).\(ext)")
            try data.write(to: fileURL)
            return try UNNotificationAttachment(
                identifier: "thumbnail", url: fileURL, options: nil)
        } catch {
            return nil
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Show the banner even while the app is frontmost.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    /// Clicking a notification brings the app to the front.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        DispatchQueue.main.async {
            NSApplication.shared.activate(ignoringOtherApps: true)
            for window in NSApplication.shared.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
        completionHandler()
    }
}
