import Foundation
import SharedKit
import UserNotifications

#if canImport(DeviceActivity)
import DeviceActivity
#endif

#if canImport(ManagedSettings)
import ManagedSettings
#endif

#if canImport(FamilyControls)
import FamilyControls
#endif

/// Monitors Screen Time `DeviceActivitySchedule` intervals and usage threshold events
/// for Delayed, AlwaysAsk, Re-Intervention, Recurring Block, Phone-Free Morning, and Intervention Schedules.
@available(iOS 16.0, *)
public final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let repository = AppGroupRepository.shared
    private let reInterventionStore = SharedStore.reintervention
    private let primaryStore = SharedStore.primary

    public override init() {
        super.init()
    }

    public override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        let raw = activity.rawValue
        let now = Date()

        if raw.hasPrefix("recurring.") {
            let idString = String(raw.dropFirst("recurring.".count))
            if let uuid = UUID(uuidString: idString),
               let schedule = repository.recurringBlockSchedules.first(where: { $0.id == uuid }),
               schedule.isEnabled {
                applyRecurringScheduleShields(schedule)
            }
        } else if raw == "phoneFreeMorning" || raw == "morning" {
            var morning = repository.phoneFreeMorningConfig
            if morning.isEnabled {
                if morning.activeUntil == nil || (morning.activeUntil ?? now) <= now {
                    morning.activeUntil = now.addingTimeInterval(TimeInterval(morning.blockDurationMinutes * 60))
                    repository.phoneFreeMorningConfig = morning
                }
                applyMorningShields(morning)
            }
        } else if raw.hasPrefix("block.") {
            let idString = String(raw.dropFirst("block.".count))
            if let uuid = UUID(uuidString: idString),
               let session = repository.blockSession(id: uuid),
               session.isCurrentlyActive(at: now) {
                applyBlockSessionShields(session)
            }
        } else if raw.hasPrefix("schedule.") {
            let idString = String(raw.dropFirst("schedule.".count))
            if let uuid = UUID(uuidString: idString),
               let schedule = repository.interventionSchedules.first(where: { $0.id == uuid }),
               schedule.isEnabled {
                applyInterventionScheduleMetadata(schedule, active: true)
            }
        } else if raw.hasPrefix("delayed.") {
            let appId = String(raw.dropFirst("delayed.".count))
            repository.clearReInterventionDeadline(forAppId: appId)
        } else if raw.hasPrefix("alwaysAsk.") {
            let appId = String(raw.dropFirst("alwaysAsk.".count))
            repository.setReInterventionDeadline(now, forAppId: appId)
            applyShieldForApp(appId: appId)
        }

        reInterventionStore.set(now, forKey: SharedDefaultsKey.latestReInterventionRequestTimeStamp)
        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: raw)
    }

    public override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        let raw = activity.rawValue
        let now = Date()

        if raw.hasPrefix("recurring.") {
            let idString = String(raw.dropFirst("recurring.".count))
            clearManagedStore(named: "recurring.\(idString)")
        } else if raw == "phoneFreeMorning" || raw == "morning" {
            var morning = repository.phoneFreeMorningConfig
            morning.activeUntil = nil
            repository.phoneFreeMorningConfig = morning
            clearManagedStore(named: "phoneFreeMorning")

            if morning.promptMorningJournalOnUnlock {
                scheduleMorningJournalNotification()
            }
        } else if raw.hasPrefix("block.") {
            let idString = String(raw.dropFirst("block.".count))
            if let uuid = UUID(uuidString: idString),
               let session = repository.blockSession(id: uuid),
               !session.isStrict {
                repository.endBlockSession(id: uuid, at: now)
            }
            clearManagedStore(named: "block.\(idString)")
        } else if raw.hasPrefix("schedule.") {
            let idString = String(raw.dropFirst("schedule.".count))
            if let uuid = UUID(uuidString: idString),
               let schedule = repository.interventionSchedules.first(where: { $0.id == uuid }) {
                applyInterventionScheduleMetadata(schedule, active: false)
            }
        } else if raw.hasPrefix("reintervention.") {
            let appId = String(raw.dropFirst("reintervention.".count))
            repository.clearReInterventionDeadline(forAppId: appId)
            clearManagedStore(named: "reintervention.\(appId)")
        }

        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: raw)
    }

    public override func eventDidReachThreshold(
        _ event: DeviceActivityEvent.Name,
        activity: DeviceActivityName
    ) {
        super.eventDidReachThreshold(event, activity: activity)
        let now = Date()
        let eventRaw = event.rawValue
        let activityRaw = activity.rawValue

        if let appId = extractAppIdentifier(eventRaw: eventRaw, activityRaw: activityRaw) {
            if eventRaw.hasPrefix("halfway.") || eventRaw.contains("fiftyPercent") {
                scheduleFiftyPercentWarningNotification(forAppId: appId)
                return
            }

            if eventRaw.hasPrefix("dontGetLost.") {
                scheduleDontGetLostNotification(forAppId: appId)
                return
            }

            // Re-Intervention, Delayed grace expiration, or Daily Time Limit reached -> engage Shield!
            repository.setReInterventionDeadline(now, forAppId: appId)
            repository.pendingShieldRequestedAppId = appId
            reInterventionStore.set(true, forKey: SharedDefaultsKey.requiresReIntervention)
            reInterventionStore.set(now, forKey: SharedDefaultsKey.latestReInterventionRequestTimeStamp)

            applyShieldForApp(appId: appId)
            scheduleReInterventionNotification(forAppId: appId)

            NotificationCenter.default.post(
                name: CrossProcessNotification.reInterventionTriggered,
                object: appId
            )
        }
    }

    public override func intervalWillStartWarning(for activity: DeviceActivityName) {
        super.intervalWillStartWarning(for: activity)
    }

    public override func intervalWillEndWarning(for activity: DeviceActivityName) {
        super.intervalWillEndWarning(for: activity)
    }

    // MARK: - ManagedSettings Helpers

    private func applyShieldForApp(appId: String) {
        #if canImport(ManagedSettings) && canImport(FamilyControls)
        guard let config = repository.targetAppConfig(forAppId: appId),
              let token = decodeApplicationToken(from: config.screenTimeTokenData) else {
            return
        }
        let store = ManagedSettingsStore(named: .init("reintervention.\(appId)"))
        var apps = store.shield.applications ?? Set<ApplicationToken>()
        apps.insert(token)
        store.shield.applications = apps
        #endif
    }

    private func applyRecurringScheduleShields(_ schedule: RecurringBlockSchedule) {
        #if canImport(ManagedSettings) && canImport(FamilyControls)
        let store = ManagedSettingsStore(named: .init("recurring.\(schedule.id.uuidString)"))
        let tokens = resolveApplicationTokens(forAppIds: schedule.targetAppIds)
        if !tokens.isEmpty {
            store.shield.applications = tokens
        }
        if !schedule.blockedDomains.isEmpty {
            let webDomains = Set(schedule.blockedDomains.map { WebDomain(domain: $0) })
            store.webContent.blockedByFilter = .specific(webDomains)
        }
        primaryStore.set(true, forKey: SharedDefaultsKey.blockedByBlockSchedule)
        #endif
    }

    private func applyMorningShields(_ config: PhoneFreeMorningConfig) {
        #if canImport(ManagedSettings) && canImport(FamilyControls)
        let store = ManagedSettingsStore(named: .init("phoneFreeMorning"))
        let tokens = resolveApplicationTokens(forAppIds: config.targetAppIds)
        if !tokens.isEmpty {
            store.shield.applications = tokens
        } else {
            store.shield.applicationCategories = .all()
        }
        if !config.blockedDomains.isEmpty {
            let domains = Set(config.blockedDomains.map { WebDomain(domain: $0) })
            store.webContent.blockedByFilter = .specific(domains)
        }
        #endif
    }

    private func applyBlockSessionShields(_ session: BlockSession) {
        #if canImport(ManagedSettings) && canImport(FamilyControls)
        let store = ManagedSettingsStore(named: .init("block.\(session.id.uuidString)"))
        switch session.scope {
        case .blockSelected:
            let tokens = resolveApplicationTokens(forAppIds: session.targetAppIds)
            if !tokens.isEmpty {
                store.shield.applications = tokens
            }
        case .blockAllWithExemptions:
            let exemptTokens = resolveApplicationTokens(forAppIds: session.exemptAppIds)
            store.shield.applicationCategories = .all(except: exemptTokens)
        }
        if !session.blockedDomains.isEmpty {
            let domains = Set(session.blockedDomains.map { WebDomain(domain: $0) })
            store.webContent.blockedByFilter = .specific(domains)
        }
        #endif
    }

    private func clearManagedStore(named storeName: String) {
        #if canImport(ManagedSettings)
        let store = ManagedSettingsStore(named: .init(storeName))
        store.clearAllSettings()
        #endif
    }

    private func applyInterventionScheduleMetadata(_ schedule: InterventionSchedule, active: Bool) {
        var activeRules = primaryStore.stringArray(forKey: SharedDefaultsKey.activeBlockRuleIdentifiers)
        let token = "schedule:\(schedule.id.uuidString)"
        if active {
            if !activeRules.contains(token) {
                activeRules.append(token)
            }
        } else {
            activeRules.removeAll { $0 == token }
        }
        primaryStore.set(activeRules, forKey: SharedDefaultsKey.activeBlockRuleIdentifiers)
    }

    #if canImport(FamilyControls) && canImport(ManagedSettings)
    private func resolveApplicationTokens(forAppIds appIds: [String]) -> Set<ApplicationToken> {
        let configs = repository.targetAppConfigs()
        var tokens = Set<ApplicationToken>()
        for id in appIds {
            if let cfg = configs.first(where: { $0.id == id || $0.bundleIdentifier == id }),
               let token = decodeApplicationToken(from: cfg.screenTimeTokenData) {
                tokens.insert(token)
            }
        }
        return tokens
    }

    private func decodeApplicationToken(from data: Data?) -> ApplicationToken? {
        guard let data else { return nil }
        if let decoded = try? JSONDecoder().decode(ApplicationToken.self, from: data) {
            return decoded
        }
        return try? PropertyListDecoder().decode(ApplicationToken.self, from: data)
    }
    #endif

    private func extractAppIdentifier(eventRaw: String, activityRaw: String) -> String? {
        let prefixes = ["reintervention.", "delayed.", "alwaysAsk.", "halfway.", "dontGetLost.", "timeBudget."]
        for prefix in prefixes where eventRaw.hasPrefix(prefix) {
            return String(eventRaw.dropFirst(prefix.count))
        }
        for prefix in prefixes where activityRaw.hasPrefix(prefix) {
            return String(activityRaw.dropFirst(prefix.count))
        }
        return eventRaw.isEmpty ? nil : eventRaw
    }

    // MARK: - Local Notifications

    private func scheduleReInterventionNotification(forAppId appId: String) {
        let appName = repository.targetAppConfig(forAppId: appId)?.displayName ?? appId
        let content = UNMutableNotificationContent()
        content.title = L10n.Shield.youAgain
        content.body = L10n.Shield.reInterventionNeeded(appName: appName)
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryID.reInterventionPrompt
        if let deepLink = DeepLinkRoute.intervene(appId: appId).url()?.absoluteString {
            content.userInfo = ["deepLink": deepLink, "appId": appId]
        }
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        let request = UNNotificationRequest(
            identifier: "reintervention-\(appId)-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func scheduleDontGetLostNotification(forAppId appId: String) {
        let notifConfig = repository.notificationConfig
        guard notifConfig.dontGetLostEnabled else { return }
        let appName = repository.targetAppConfig(forAppId: appId)?.displayName ?? appId
        let durationFormatted = "\(notifConfig.dontGetLostDelayMinutes)m"

        let content = UNMutableNotificationContent()
        content.title = L10n.Notifications.dontGetLostTitle
        content.body = notifConfig.renderDontGetLostMessage(appName: appName, durationFormatted: durationFormatted)
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryID.dontGetLost
        if let deepLink = DeepLinkRoute.intervene(appId: appId).url()?.absoluteString {
            content.userInfo = ["deepLink": deepLink, "appId": appId]
        }
        if #available(iOS 15.0, *), notifConfig.bypassFocusMode {
            content.interruptionLevel = .timeSensitive
        }

        let request = UNNotificationRequest(
            identifier: "dontgetlost-\(appId)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func scheduleFiftyPercentWarningNotification(forAppId appId: String) {
        let notifConfig = repository.notificationConfig
        guard notifConfig.fiftyPercentTimeLeftWarningEnabled else { return }
        let remainingMinutes = max(1, (repository.targetAppConfig(forAppId: appId)?.reInterventionIntervalMinutes ?? 6) / 2)

        let content = UNMutableNotificationContent()
        content.title = L10n.Notifications.stillFollowingIntention
        content.body = L10n.Notifications.fiftyPercentWarning(remaining: "\(remainingMinutes)m")
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryID.dontGetLostHalfway

        let request = UNNotificationRequest(
            identifier: "halfway-\(appId)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func scheduleMorningJournalNotification() {
        let content = UNMutableNotificationContent()
        content.title = L10n.Branding.appTitle
        content.body = L10n.tr("morning.journal.ready", defaultValue: "Phone-Free Morning complete! Tap to write your morning journal.")
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryID.phoneFreeMorning
        if let deepLink = DeepLinkRoute.morningJournal.url()?.absoluteString {
            content.userInfo = ["deepLink": deepLink]
        }

        let request = UNNotificationRequest(
            identifier: "morning-journal-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }
}
