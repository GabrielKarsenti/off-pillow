import UIKit
import UserNotifications

/// A tap selects a task. It never counts as completing a task or answering
/// the follow-up. A stale follow-up must not select a later morning.
struct ReminderRoute: Sendable {
    let habit: UUID
    let visit: String?

    init?(_ request: UNNotificationRequest) {
        let data = request.content.userInfo
        guard let raw = data["routine"] as? String, let id = UUID(uuidString: raw) else { return nil }
        habit = id
        visit = data["visit"] as? String
        guard (request.identifier == "morning.followUp") == (visit != nil) else { return nil }
    }

    // Cold launches can receive the response before BrushRoot is listening.
    @MainActor static var pending: Self?
    @MainActor func enqueue() {
        Self.pending = self
        NotificationCenter.default.post(name: .morningOpened, object: nil)
    }
}

final class ReminderDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if OffPillowDevice.isSupported { UNUserNotificationCenter.current().delegate = self }
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
            let route = ReminderRoute(response.notification.request)
        else { return }
        await route.enqueue()
    }
}
