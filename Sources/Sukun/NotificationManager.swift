import Foundation
import SukunCore
@preconcurrency import UserNotifications

@MainActor
public final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    public static let categoryID = "STRETCH_NUDGE"
    public static let startActionID = "START_STRETCH"
    public static let snoozeActionID = "SNOOZE_5"
    public static let skipActionID = "SKIP_BREAK"

    public static let prayerCategoryID = "PRAYER_REMINDER"
    public static let markPrayedActionID = "MARK_PRAYED"
    public static let pauseForPrayerActionID = "PAUSE_FOR_PRAYER"
    public static let snoozePrayerActionID = "SNOOZE_PRAYER_5"

    public var onAction: ((String) -> Void)?
    public var onPrayerAction: ((String, PrayerName?) -> Void)?
    private var isConfigured = false

    private var hasValidBundleIdentifier: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    public func configureIfPossible() {
        guard !isConfigured, hasValidBundleIdentifier else { return }
        isConfigured = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let startAction = UNNotificationAction(identifier: Self.startActionID, title: "Start Break", options: [.foreground])
        let snoozeAction = UNNotificationAction(identifier: Self.snoozeActionID, title: "Snooze 5 min", options: [])
        let skipAction = UNNotificationAction(identifier: Self.skipActionID, title: "Skip", options: [.destructive])

        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [startAction, snoozeAction, skipAction],
            intentIdentifiers: [],
            options: []
        )

        let markPrayedAction = UNNotificationAction(identifier: Self.markPrayedActionID, title: "Mark Prayed", options: [])
        let pauseForPrayerAction = UNNotificationAction(identifier: Self.pauseForPrayerActionID, title: "Pause Stretches 15m", options: [])
        let snoozePrayerAction = UNNotificationAction(identifier: Self.snoozePrayerActionID, title: "Remind in 5 min", options: [])

        let prayerCategory = UNNotificationCategory(
            identifier: Self.prayerCategoryID,
            actions: [markPrayedAction, pauseForPrayerAction, snoozePrayerAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([category, prayerCategory])
    }

    public func requestPermissionIfPossible() async {
        configureIfPossible()
        guard hasValidBundleIdentifier else { return }
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    public func postNudgeNotification(title: String, body: String, withSystemSound: Bool) {
        configureIfPossible()
        guard hasValidBundleIdentifier else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = Self.categoryID
        content.interruptionLevel = .timeSensitive
        if withSystemSound {
            content.sound = .default
        }
        let request = UNNotificationRequest(identifier: "stretch-nudge-active", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    public func postPrayerNotification(event: PrayerNotificationEvent, withSystemSound: Bool) {
        configureIfPossible()
        guard hasValidBundleIdentifier else { return }
        let content = UNMutableNotificationContent()
        content.title = event.headline
        content.body = event.detail
        content.categoryIdentifier = Self.prayerCategoryID
        content.userInfo = ["prayer": event.prayer.rawValue]
        content.interruptionLevel = event.alertKind == .windowClosingUrgent ? .timeSensitive : .active
        if withSystemSound {
            content.sound = .default
        }
        let request = UNNotificationRequest(
            identifier: "prayer-reminder-\(event.prayer.rawValue)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    public func clearPendingNotifications() {
        guard hasValidBundleIdentifier else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["stretch-nudge-active"])
    }

    public func clearPrayerNotifications(for prayer: PrayerName? = nil) {
        guard hasValidBundleIdentifier else { return }
        if let prayer {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["prayer-reminder-\(prayer.rawValue)"])
        } else {
            let ids = PrayerName.obligatoryPrayers.map { "prayer-reminder-\($0.rawValue)" }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let actionID = response.actionIdentifier
        let categoryID = response.notification.request.content.categoryIdentifier
        let prayerRaw = response.notification.request.content.userInfo["prayer"] as? String
        await MainActor.run {
            if categoryID == Self.prayerCategoryID {
                self.onPrayerAction?(actionID, prayerRaw.flatMap(PrayerName.init(rawValue:)))
            } else {
                self.onAction?(actionID)
            }
        }
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner]
    }
}
