import Foundation
import OSLog
import UserNotifications

@MainActor
final class AppNotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AppNotificationCenterDelegate()

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender", category: "NotificationDelegate")

    func configure(center: UNUserNotificationCenter = .current()) {
        center.delegate = self
        logger.info("UNUserNotificationCenter delegate configured.")
        print("[Reminders] notification delegate configured")
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let requestID = notification.request.identifier
        logger.info("Will present notification in foreground: \(requestID, privacy: .public)")
        print("[Reminders] willPresent id=\(requestID)")
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let requestID = response.notification.request.identifier
        logger.info("Notification tapped: \(requestID, privacy: .public)")
        print("[Reminders] didReceive id=\(requestID)")
    }
}
