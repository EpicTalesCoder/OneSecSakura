import Foundation
import SharedKit
import UserNotifications

#if canImport(ManagedSettings)
import ManagedSettings
#endif

/// Handles primary and secondary button taps on Screen Time Shields,
/// routing users into `onesec://intervene` or `onesec://shield-action` and managing pauses/emergency bypass.
@available(iOS 16.0, *)
public final class ShieldActionExtension: ShieldActionDelegate {
    private let repository = AppGroupRepository.shared
    private let reInterventionStore = SharedStore.reintervention

    public override init() {
        super.init()
    }

    public override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        let appId = resolveAppId(for: application)
        let appName = repository.targetAppConfig(forAppId: appId)?.displayName
        handleShieldAction(action, appId: appId, appName: appName, isDomain: false, completionHandler: completionHandler)
    }

    public override func handle(
        action: ShieldAction,
        for webDomain: WebDomainToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        let domainId = "web.\(webDomain.hashValue)"
        handleShieldAction(action, appId: domainId, appName: nil, isDomain: true, completionHandler: completionHandler)
    }

    public override func handle(
        action: ShieldAction,
        for category: ActivityCategoryToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        let categoryId = "category.\(category.hashValue)"
        handleShieldAction(action, appId: categoryId, appName: nil, isDomain: false, completionHandler: completionHandler)
    }

    // MARK: - Core Action Routing

    private func handleShieldAction(
        _ action: ShieldAction,
        appId: String,
        appName: String?,
        isDomain: Bool,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        let content = repository.shieldDisplayContent(forAppId: appId, localizedAppName: appName)

        switch action {
        case .primaryButtonPressed:
            if content.allowsPause, let softSession = matchingSoftBlockSession(forAppId: appId, isDomain: isDomain) {
                repository.pauseBlockSession(id: softSession.id)
                clearPauseableShield(sessionId: softSession.id)
                completionHandler(.defer)
                return
            }

            if content.showsInterventionAction {
                repository.pendingShieldRequestedAppId = appId
                reInterventionStore.set(Date(), forKey: SharedDefaultsKey.latestReInterventionRequestTimeStamp)
                let deepLink = DeepLinkRoute.intervene(appId: appId).url()
                dispatchInterventionNotification(appId: appId, appName: appName ?? appId, deepLink: deepLink)
                completionHandler(.defer)
                return
            }

            // Active strict/scheduled block: offer emergency bypass if eligible, or route to shield-action sheet in main app
            if attemptEmergencyBypassIfReady(forAppId: appId) {
                completionHandler(.defer)
                return
            }

            let shieldURL = DeepLinkRoute.shieldAction(appId: appId).url()
            repository.pendingShieldRequestedAppId = appId
            dispatchInterventionNotification(appId: appId, appName: appName ?? appId, deepLink: shieldURL)
            completionHandler(.defer)

        case .secondaryButtonPressed:
            if !content.showsInterventionAction && content.allowsPause,
               let softSession = matchingSoftBlockSession(forAppId: appId, isDomain: isDomain) {
                // Secondary button on recurring soft block ("Allow Pause")
                repository.pauseBlockSession(id: softSession.id)
                clearPauseableShield(sessionId: softSession.id)
                completionHandler(.defer)
                return
            }

            // "I don't want to open <App>" -> log prevented open attempt + intentional close
            repository.recordPreventedAttempt(appId: appId)
            repository.recordAppClosed(appId: appId)
            completionHandler(.close)

        @unknown default:
            completionHandler(.close)
        }
    }

    private func matchingSoftBlockSession(forAppId appId: String, isDomain: Bool) -> BlockSession? {
        repository.activeBlockSessions().first { session in
            guard session.allowsPause else { return false }
            return isDomain ? session.blocks(domain: appId) : session.blocks(appId: appId)
        }
    }

    private func clearPauseableShield(sessionId: UUID) {
        #if canImport(ManagedSettings)
        let store = ManagedSettingsStore(named: .init("block.\(sessionId.uuidString)"))
        store.clearAllSettings()
        #endif
    }

    private func attemptEmergencyBypassIfReady(forAppId appId: String) -> Bool {
        var cheatLock = repository.cheatLockConfig
        guard cheatLock.emergencyBypassAvailable else { return false }

        let now = Date()
        if let last = cheatLock.lastEmergencyBypassAt {
            let cooldown = TimeInterval(cheatLock.emergencyBypassCooldownMinutes * 60)
            guard now.timeIntervalSince(last) >= cooldown else {
                return false
            }
        }

        // Only auto-trigger emergency bypass if explicitly requested via pending flag;
        // otherwise route to main app (`onesec://shield-action?appId=...`) for confirmation.
        let requestedBypass = reInterventionStore.bool(forKey: SharedDefaultsKey.latestReInterventionWorkaround, default: false)
        guard requestedBypass else { return false }

        reInterventionStore.set(false, forKey: SharedDefaultsKey.latestReInterventionWorkaround)
        reInterventionStore.set(now, forKey: SharedDefaultsKey.latestReInterventionWorkaroundTimeStamp)
        cheatLock.lastEmergencyBypassAt = now
        repository.cheatLockConfig = cheatLock
        repository.clearReInterventionDeadline(forAppId: appId)

        #if canImport(ManagedSettings)
        ManagedSettingsStore(named: .init("reintervention.\(appId)")).clearAllSettings()
        #endif
        return true
    }

    private func resolveAppId(for token: ApplicationToken) -> String {
        for cfg in repository.targetAppConfigs() {
            if let data = cfg.screenTimeTokenData,
               let decoded = (try? JSONDecoder().decode(ApplicationToken.self, from: data))
                ?? (try? PropertyListDecoder().decode(ApplicationToken.self, from: data)),
               decoded == token {
                return cfg.id
            }
        }
        return repository.pendingShieldRequestedAppId ?? "app.\(token.hashValue)"
    }

    private func dispatchInterventionNotification(appId: String, appName: String, deepLink: URL?) {
        let content = UNMutableNotificationContent()
        content.title = L10n.Branding.appTitle
        content.body = L10n.Notifications.tapToContinue + " — " + appName
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryID.reInterventionPrompt
        if let deepLink {
            content.userInfo = ["deepLink": deepLink.absoluteString, "appId": appId]
        }
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        let request = UNNotificationRequest(
            identifier: "shield-action-\(appId)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }
}
