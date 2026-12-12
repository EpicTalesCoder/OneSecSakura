import Combine
import Foundation
import SharedKit
import UserNotifications

// MARK: - NotificationAuthorizationState

public enum NotificationAuthorizationState: String, Sendable {
    case notDetermined
    case denied
    case authorized
    case provisional
}

// MARK: - NotificationScheduler

@MainActor
public final class NotificationScheduler: ObservableObject {
    @Published public private(set) var authorizationState: NotificationAuthorizationState = .notDetermined
    @Published public private(set) var lastScheduledIdentifiers: [String] = []

    private let center: UNUserNotificationCenter
    private let repository: AppGroupRepository

    public init(
        center: UNUserNotificationCenter = .current(),
        repository: AppGroupRepository = .shared
    ) {
        self.center = center
        self.repository = repository
        registerCategories()
        Task { await refreshAuthorizationStatus() }
    }

    // MARK: - Categories & Authorization

    public func registerCategories() {
        let startInterventionAction = UNNotificationAction(
            identifier: NotificationActionID.startIntervention,
            title: L10n.Shield.openOneSec,
            options: [.foreground]
        )
        let dismissShieldAction = UNNotificationAction(
            identifier: NotificationActionID.dismissShield,
            title: L10n.tr("notifications.action.dismiss", defaultValue: "Dismiss"),
            options: [.destructive]
        )
        let closeTargetAppAction = UNNotificationAction(
            identifier: NotificationActionID.closeTargetApp,
            title: L10n.tr("notifications.action.close_app", defaultValue: "Close App"),
            options: [.foreground]
        )
        let extendTimeAction = UNNotificationAction(
            identifier: NotificationActionID.extendTime,
            title: L10n.tr("notifications.action.extend_time", defaultValue: "Extend Time"),
            options: [.foreground]
        )
        let openMorningJournalAction = UNNotificationAction(
            identifier: NotificationActionID.openMorningJournal,
            title: L10n.tr("notifications.action.morning_journal", defaultValue: "Open Morning Journal"),
            options: [.foreground]
        )
        let confirmIntentionAction = UNNotificationAction(
            identifier: NotificationActionID.confirmIntention,
            title: L10n.tr("notifications.action.confirm_intention", defaultValue: "Still On Track"),
            options: []
        )
        let emergencyBypassAction = UNNotificationAction(
            identifier: NotificationActionID.triggerEmergencyBypass,
            title: L10n.tr("notifications.action.emergency_bypass", defaultValue: "Emergency Bypass"),
            options: [.foreground, .destructive]
        )

        let reInterventionCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.reInterventionPrompt,
            actions: [startInterventionAction, closeTargetAppAction],
            intentIdentifiers: [],
            options: []
        )

        let dontGetLostCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.dontGetLost,
            actions: [confirmIntentionAction, closeTargetAppAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        let halfwayCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.dontGetLostHalfway,
            actions: [extendTimeAction, closeTargetAppAction],
            intentIdentifiers: [],
            options: []
        )

        let morningCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.phoneFreeMorning,
            actions: [openMorningJournalAction, dismissShieldAction],
            intentIdentifiers: [],
            options: []
        )

        let intentionCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.intentionReminder,
            actions: [confirmIntentionAction, closeTargetAppAction],
            intentIdentifiers: [],
            options: []
        )

        let accountabilityCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.accountabilityCheckIn,
            actions: [startInterventionAction],
            intentIdentifiers: [],
            options: []
        )

        let emergencyCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.emergencyBypass,
            actions: [emergencyBypassAction],
            intentIdentifiers: [],
            options: []
        )

        let onboardingCategory = UNNotificationCategory(
            identifier: NotificationCategoryID.onboardingReminder,
            actions: [startInterventionAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([
            reInterventionCategory,
            dontGetLostCategory,
            halfwayCategory,
            morningCategory,
            intentionCategory,
            accountabilityCategory,
            emergencyCategory,
            onboardingCategory
        ])
    }

    public func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            authorizationState = .notDetermined
        case .denied:
            authorizationState = .denied
        case .authorized:
            authorizationState = .authorized
        case .provisional:
            authorizationState = .provisional
        case .ephemeral:
            authorizationState = .authorized
        @unknown default:
            authorizationState = .notDetermined
        }
    }

    @discardableResult
    public func requestAuthorization() async -> Bool {
        do {
            let options: UNAuthorizationOptions = [.alert, .sound, .badge]
            let granted = try await center.requestAuthorization(options: options)
            await refreshAuthorizationStatus()
            return granted
        } catch {
            await refreshAuthorizationStatus()
            return false
        }
    }

    // MARK: - "Don't Get Lost!" Timed Reminders & 50% Time-Left Warning

    public func scheduleDontGetLostNotifications(
        forAppId appId: String,
        appName: String,
        chosenDurationMinutes: Int? = nil
    ) {
        let config = repository.notificationConfig
        dismissDontGetLostNotifications(forAppId: appId)

        guard config.dontGetLostEnabled else { return }

        let delayMinutes = max(1, config.dontGetLostDelayMinutes)
        let delaySeconds = TimeInterval(delayMinutes * 60)
        let durationFormatted = Self.formatDuration(minutes: delayMinutes)

        let body = config.renderDontGetLostMessage(appName: appName, durationFormatted: durationFormatted)
        let content = makeContent(
            title: L10n.Notifications.dontGetLostTitle,
            body: body,
            categoryIdentifier: NotificationCategoryID.dontGetLost,
            bypassFocusMode: config.bypassFocusMode,
            userInfo: [
                "appId": appId,
                "appName": appName,
                "route": DeepLinkRoute.intervene(appId: appId).url()?.absoluteString ?? ""
            ]
        )

        let mainID = dontGetLostIdentifier(appId: appId, suffix: "main")
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: delaySeconds,
            repeats: config.persistentBannerMode
        )
        enqueueRequest(identifier: mainID, content: content, trigger: trigger)

        if config.fiftyPercentTimeLeftWarningEnabled,
           let totalMinutes = chosenDurationMinutes,
           totalMinutes >= 2 {
            let halfwaySeconds = max(30, TimeInterval(totalMinutes * 60) / 2.0)
            let remainingFormatted = Self.formatDuration(minutes: max(1, totalMinutes / 2))
            let halfwayContent = makeContent(
                title: appName,
                body: L10n.Notifications.fiftyPercentWarning(remaining: remainingFormatted),
                categoryIdentifier: NotificationCategoryID.dontGetLostHalfway,
                bypassFocusMode: config.bypassFocusMode,
                userInfo: [
                    "appId": appId,
                    "appName": appName,
                    "route": DeepLinkRoute.intervene(appId: appId).url()?.absoluteString ?? ""
                ]
            )
            let halfwayID = dontGetLostIdentifier(appId: appId, suffix: "halfway")
            let halfwayTrigger = UNTimeIntervalNotificationTrigger(timeInterval: halfwaySeconds, repeats: false)
            enqueueRequest(identifier: halfwayID, content: halfwayContent, trigger: halfwayTrigger)
        }
    }

    public func dismissDontGetLostNotifications(forAppId appId: String) {
        let ids = [
            dontGetLostIdentifier(appId: appId, suffix: "main"),
            dontGetLostIdentifier(appId: appId, suffix: "halfway"),
            intentionIdentifier(appId: appId)
        ]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        lastScheduledIdentifiers.removeAll { ids.contains($0) }
    }

    public func handleTargetAppClosed(appId: String) {
        if repository.notificationConfig.autoDismissOnAppClose {
            dismissDontGetLostNotifications(forAppId: appId)
        }
    }

    // MARK: - Intention Reminder Notifications

    public func scheduleIntentionReminder(
        entry: IntentionEntry,
        delaySeconds: TimeInterval = 180
    ) {
        let config = repository.notificationConfig
        guard config.intentionReminderEnabled else { return }

        let appName = entry.originatingAppName ?? entry.originatingAppId
        let content = makeContent(
            title: "\(entry.emoji) \(entry.intentionText)",
            body: "\(L10n.Notifications.stillFollowingIntention) (\(appName))",
            categoryIdentifier: NotificationCategoryID.intentionReminder,
            bypassFocusMode: config.bypassFocusMode,
            userInfo: [
                "appId": entry.originatingAppId,
                "intentionId": entry.id.uuidString
            ]
        )

        let id = intentionIdentifier(appId: entry.originatingAppId)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(30, delaySeconds), repeats: false)
        enqueueRequest(identifier: id, content: content, trigger: trigger)
    }

    // MARK: - Re-Intervention Alerts

    public func scheduleReInterventionAlert(
        forAppId appId: String,
        appName: String,
        delaySeconds: TimeInterval
    ) {
        let config = repository.notificationConfig
        let content = makeContent(
            title: L10n.Shield.interventionRequired(appName: appName),
            body: "\(L10n.Shield.reInterventionNeeded(appName: appName)) \(L10n.Notifications.tapToContinue)",
            categoryIdentifier: NotificationCategoryID.reInterventionPrompt,
            bypassFocusMode: true,
            userInfo: [
                "appId": appId,
                "route": DeepLinkRoute.intervene(appId: appId).url()?.absoluteString ?? ""
            ]
        )

        let id = "reintervention.\(appId)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(10, delaySeconds), repeats: false)
        enqueueRequest(identifier: id, content: content, trigger: trigger)
    }

    public func cancelReInterventionAlert(forAppId appId: String) {
        let id = "reintervention.\(appId)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    // MARK: - Phone-Free Morning & Onboarding Reminders

    public func schedulePhoneFreeMorningSummary(until date: Date) {
        let remaining = max(60, date.timeIntervalSinceNow)
        let content = makeContent(
            title: L10n.Branding.appTitle,
            body: L10n.tr(
                "notifications.morning.active",
                defaultValue: "Phone-Free Morning is active. Start your morning journal when ready."
            ),
            categoryIdentifier: NotificationCategoryID.phoneFreeMorning,
            bypassFocusMode: false,
            userInfo: [
                "route": DeepLinkRoute.morningJournal.url()?.absoluteString ?? ""
            ]
        )
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: min(remaining, 120), repeats: false)
        enqueueRequest(identifier: "phoneFreeMorning.prompt", content: content, trigger: trigger)
    }

    public func scheduleOnboardingReminder(afterHours hours: Double = 24) {
        let content = makeContent(
            title: L10n.Branding.appTitle,
            body: L10n.tr(
                "notifications.onboarding.reminder",
                defaultValue: "Finish connecting your distraction apps to build calmer digital habits."
            ),
            categoryIdentifier: NotificationCategoryID.onboardingReminder,
            bypassFocusMode: false,
            userInfo: [:]
        )
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(300, hours * 3600), repeats: false)
        enqueueRequest(identifier: "onboarding.reminder", content: content, trigger: trigger)
    }

    // MARK: - Notification Tap Routing

    public func route(for response: UNNotificationResponse) -> DeepLinkRoute? {
        let userInfo = response.notification.request.content.userInfo
        switch response.actionIdentifier {
        case NotificationActionID.openMorningJournal:
            return .morningJournal
        case NotificationActionID.startIntervention, NotificationActionID.extendTime:
            if let appId = userInfo["appId"] as? String {
                return .intervene(appId: appId)
            }
        case NotificationActionID.closeTargetApp:
            if let appId = userInfo["appId"] as? String {
                repository.recordAppClosed(appId: appId)
                handleTargetAppClosed(appId: appId)
            }
            return nil
        default:
            break
        }

        if let routeString = userInfo["route"] as? String,
           let url = URL(string: routeString),
           let parsed = DeepLinkRoute.parse(url) {
            return parsed
        }

        if let appId = userInfo["appId"] as? String {
            return .intervene(appId: appId)
        }
        return nil
    }

    // MARK: - Private Helpers

    private func makeContent(
        title: String,
        body: String,
        categoryIdentifier: String,
        bypassFocusMode: Bool,
        userInfo: [AnyHashable: Any]
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = userInfo
        content.interruptionLevel = bypassFocusMode ? .timeSensitive : .active
        return content
    }

    private func enqueueRequest(
        identifier: String,
        content: UNMutableNotificationContent,
        trigger: UNNotificationTrigger
    ) {
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request)
        if !lastScheduledIdentifiers.contains(identifier) {
            lastScheduledIdentifiers.append(identifier)
        }
    }

    private func dontGetLostIdentifier(appId: String, suffix: String) -> String {
        "dontGetLost.\(appId).\(suffix)"
    }

    private func intentionIdentifier(appId: String) -> String {
        "intentionReminder.\(appId)"
    }

    private static func formatDuration(minutes: Int) -> String {
        if minutes >= 60 {
            let hours = minutes / 60
            let mins = minutes % 60
            return mins > 0 ? "\(hours)h \(mins)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }
}
