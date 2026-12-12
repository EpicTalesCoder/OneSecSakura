import Foundation
import SafariServices
import SharedKit

/// Native message bridge between the Safari Web Extension (`background.js` / `one-sec.js` / `popup.js`)
/// and `AppGroupRepository.shared`.
public final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private let repository = AppGroupRepository.shared
    private let reInterventionStore = SharedStore.reintervention
    private static let lastAttemptDebounceKey = "safariLastAttemptDebounceTimestamps"

    public func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let rawMessage = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        let payload = (rawMessage["request"] as? [String: Any]) ?? rawMessage

        let responseDict = handle(payload: payload)

        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: responseDict]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    private func handle(payload: [String: Any]) -> [String: Any] {
        let now = Date()

        if let urlString = payload["didOpenUrl"] as? String, let url = URL(string: urlString), let host = url.host {
            return handleDidOpenURL(url, host: host, now: now)
        }

        if let permissionGranted = payload["permission"] as? Bool,
           let urlString = payload["url"] as? String,
           let url = URL(string: urlString),
           let host = url.host {
            let normalized = SafariSiteRule.normalizeHost(host)
            var rule = repository.safariSiteRule(forURL: url) ?? SafariSiteRule(host: normalized)
            rule.isEnabled = permissionGranted
            repository.upsertSafariSiteRule(rule)
            return ["ok": true, "enabled": permissionGranted]
        }

        if let urlString = payload["requestingBreathingExerciseForURL"] as? String,
           let url = URL(string: urlString) {
            if let host = url.host {
                repository.pendingShieldRequestedAppId = SafariSiteRule.normalizeHost(host)
            }
            let deepLink = DeepLinkRoute.safariIntervene(url: url).url()?.absoluteString ?? "onesec://safari-intervene"
            return ["deepLink": deepLink]
        }

        if let delta = payload["websiteVisibleSecondsDelta"] as? Double,
           let urlString = payload["url"] as? String,
           let url = URL(string: urlString) {
            repository.recordSafariVisibleSeconds(delta, forURL: url, at: now)
            let allowed = repository.canViewWebsite(url, at: now)
            return ["ok": true, "allowedToViewWebsite": allowed]
        }

        if let urlString = payload["keepAlive"] as? String, let url = URL(string: urlString) {
            return ["allowedToViewWebsite": repository.canViewWebsite(url, at: now)]
        }

        if let urlString = payload["didCloseUrl"] as? String,
           let url = URL(string: urlString),
           let host = url.host {
            let normalized = SafariSiteRule.normalizeHost(host)
            repository.recordAppClosed(appId: normalized, at: now)
            return ["ok": true]
        }

        if let isHidden = payload["handleVisibilityChange"] as? Bool {
            return ["ok": true, "hidden": isHidden]
        }

        if let urlString = payload["isSetUpForUrl"] as? String,
           let url = URL(string: urlString),
           let host = url.host {
            let normalized = SafariSiteRule.normalizeHost(host)
            let isSetUp = repository.safariSiteRule(forURL: url) != nil || repository.isDomainCurrentlyBlocked(normalized, at: now)
            let stats = repository.statsSummary(at: now)
            return [
                "isSetUp": isSetUp,
                "url": normalized,
                "timeSaved": formatDuration(stats.estimatedTimeSavedSeconds)
            ]
        }

        if let urlString = payload["addWebsite"] as? String,
           let url = URL(string: urlString),
           let host = url.host {
            let normalized = SafariSiteRule.normalizeHost(host)
            let existing = repository.safariSiteRules().first { $0.host == normalized }
            var rule = existing ?? SafariSiteRule(host: normalized, isEnabled: true)
            rule.isEnabled = true
            repository.upsertSafariSiteRule(rule)
            return ["websiteAdded": true, "url": normalized]
        }

        if payload["openOneSec"] != nil {
            return ["deepLink": "\(URLScheme.primary)://"]
        }

        return ["ok": true]
    }

    private func handleDidOpenURL(_ url: URL, host: String, now: Date) -> [String: Any] {
        let normalized = SafariSiteRule.normalizeHost(host)

        if repository.isDomainCurrentlyBlocked(normalized, at: now) {
            let attempts = debouncedAttemptCount(forURL: url, normalizedHost: normalized, now: now)
            return [
                "allowedToViewWebsite": false,
                "openAttemptsLast24h": attempts,
                "showReInterventionShield": false,
                "blockedBySession": true
            ]
        }

        guard let rule = repository.safariSiteRule(forURL: url) else {
            return ["allowedToViewWebsite": true]
        }

        if repository.canViewWebsite(url, at: now) {
            return ["allowedToViewWebsite": true]
        }

        let deadlines = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.websiteAllowanceDeadlines) ?? [:]
        let showReIntervention = rule.reInterventionEnabled && deadlines[normalized] != nil && (deadlines[normalized] ?? .distantFuture) <= now
        let attempts = debouncedAttemptCount(forURL: url, normalizedHost: normalized, now: now)

        return [
            "allowedToViewWebsite": false,
            "openAttemptsLast24h": max(1, attempts),
            "showReInterventionShield": showReIntervention
        ]
    }

    private func debouncedAttemptCount(forURL url: URL, normalizedHost: String, now: Date) -> Int {
        var debounceMap = reInterventionStore.codable([String: Date].self, forKey: Self.lastAttemptDebounceKey) ?? [:]
        let lastRecorded = debounceMap[normalizedHost]
        if lastRecorded == nil || now.timeIntervalSince(lastRecorded!) >= 20 {
            debounceMap[normalizedHost] = now
            reInterventionStore.setCodable(debounceMap, forKey: Self.lastAttemptDebounceKey)
            return repository.recordSafariOpenAttempt(forURL: url, at: now)
        }
        return max(1, repository.openAttemptsLast24Hours(forAppId: normalizedHost, at: now))
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(0, Int(seconds) / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}
