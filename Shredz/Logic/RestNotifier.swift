import Foundation
import UserNotifications

enum RestNotifier {
    private static let requestID = "rest-timer"
    private static let foregroundPresenter = ForegroundPresenter()

    /// iOS hides notifications while the app is open unless a delegate opts in,
    /// so install one that shows the rest alert as a banner even in the foreground.
    static func configure() {
        UNUserNotificationCenter.current().delegate = foregroundPresenter
    }

    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func update(for state: SessionState?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [requestID])

        guard let state else {
            // Workout ended: also clear any "Rest over" alert left in Notification Center.
            center.removeDeliveredNotifications(withIdentifiers: [requestID])
            return
        }
        guard state.pausedAt == nil, let restEndsAt = state.restEndsAt else { return }
        let interval = restEndsAt.timeIntervalSinceNow
        guard interval >= 1 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        content.body = state.restAlertText ?? "Time for your next set."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: requestID, content: content, trigger: trigger))
    }
}

private final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
