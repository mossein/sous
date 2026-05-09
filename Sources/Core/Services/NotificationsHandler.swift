import Foundation
import UIKit
import UserNotifications
import Observation

/// Holds the most recently tapped notification's payload so SwiftUI can react.
@MainActor
@Observable
final class NotificationRouter {
    static let shared = NotificationRouter()
    var pendingMealTitle: String?
}

/// Lives for the lifetime of the app; sets itself as the UNUserNotificationCenter delegate
/// so we can show banners while the app is foregrounded and deep-link on tap.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // Show banners even when the app is in the foreground.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    // Tap handler — extract the meal title from userInfo and stash it for the UI to pick up.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        guard let title = info["mealTitle"] as? String else { return }
        await MainActor.run {
            NotificationRouter.shared.pendingMealTitle = title
        }
    }
}
