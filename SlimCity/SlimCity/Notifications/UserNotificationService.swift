import Foundation
import SlimCityCore
#if canImport(UserNotifications)
import UserNotifications

/// The live notification service. It never asks permission by itself: the ask
/// is a drawer the player sees once (R16.8). `schedule` does nothing until the
/// player has allowed notifications.
///
/// Not verified headless: needs a device or simulator with notifications.
public final class UserNotificationService: NotificationService, @unchecked Sendable {
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func schedule(_ kind: NotificationKind) async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let content = UNMutableNotificationContent()
        switch kind {
        case .buildReady:
            content.title = "A build is ready"
            content.body = "Open Slim City and cut the ribbon."
        case .foodShort:
            content.title = "Your people are hungry"
            content.body = "Food ran short. Get moving or build a farm."
        case .dockOffer:
            content.title = "A city sent you an offer"
            content.body = "Open the Dock to accept, decline or counter."
        case .contractEnded:
            content.title = "A Dock contract ended"
            content.body = "Open Slim City to see what you received."
        }
        let request = UNNotificationRequest(
            identifier: "slimcity.\(kind.rawValue)", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        try? await center.add(request)
    }
}
#endif
