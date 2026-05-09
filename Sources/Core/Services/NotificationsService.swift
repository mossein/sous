import Foundation
import UserNotifications

enum NotificationsService {
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    @discardableResult
    static func scheduleCookReminder(
        title: String,
        fireAt: Date,
        leadMinutes: Int
    ) -> String {
        let id = UUID().uuidString

        let content = UNMutableNotificationContent()
        content.title = "Time to cook \(title.capitalized)"
        content.body = "Tap to open the recipe — about \(leadMinutes) min until mealtime."
        content.sound = .default
        content.userInfo = [
            "kind": "cookReminder",
            "mealTitle": title
        ]

        let triggerDate = fireAt.addingTimeInterval(-Double(leadMinutes * 60))
        let comps = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: triggerDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(req)
        return id
    }

    static func cancel(id: String?) {
        guard let id else { return }
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [id])
    }
}
