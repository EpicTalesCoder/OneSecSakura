import Foundation

// MARK: - AppGroupRepository

/// Thread-safe cross-process repository shared between the Main App and all 9 Extensions
/// (`DeviceActivityMonitorExtension`, `OneSecFocusFilter`, `ShieldAction`, `ShieldConfiguration`,
/// `DeviceActivityReport`, `SafariExtension`, `ShortcutsIntent`, `ReadingList`, `WidgetExtension`).
public final class AppGroupRepository: @unchecked Sendable {
    public static let shared = AppGroupRepository()

    private let primaryStore: SharedStore
    private let reInterventionStore: SharedStore
    private let journalingStore: SharedStore
    private let lock = NSLock()

    public init(
        primaryStore: SharedStore = .primary,
        reInterventionStore: SharedStore = .reintervention,
        journalingStore: SharedStore = .journaling
    ) {
        self.primaryStore = primaryStore
        self.reInterventionStore = reInterventionStore
        self.journalingStore = journalingStore
    }

    // MARK: - Target App Configs

    public func targetAppConfigs() -> [TargetAppConfig] {
        lock.lock()
        defer { lock.unlock() }
        return primaryStore.codable([TargetAppConfig].self, forKey: SharedDefaultsKey.targetAppConfigs) ?? []
    }

    public func targetAppConfig(forAppId appId: String) -> TargetAppConfig? {
        targetAppConfigs().first { $0.id == appId || $0.bundleIdentifier == appId }
    }

    public var configuredAppCount: Int {
        targetAppConfigs().filter { !$0.isHidden }.count
    }

    public func upsertTargetAppConfig(_ config: TargetAppConfig) {
        lock.lock()
        var current = primaryStore.codable([TargetAppConfig].self, forKey: SharedDefaultsKey.targetAppConfigs) ?? []
        var updated = config
        updated.updatedAt = Date()
        if let index = current.firstIndex(where: { $0.id == config.id }) {
            current[index] = updated
        } else {
            current.append(updated)
        }
        primaryStore.setCodable(current, forKey: SharedDefaultsKey.targetAppConfigs)
        primaryStore.set(current.filter(\.isEnabled).map(\.id), forKey: SharedDefaultsKey.activeInterventions)
        writeActiveInterventionsPlistLocked(current)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
    }

    public func removeTargetAppConfig(id: String) {
        lock.lock()
        var current = primaryStore.codable([TargetAppConfig].self, forKey: SharedDefaultsKey.targetAppConfigs) ?? []
        current.removeAll { $0.id == id }
        primaryStore.setCodable(current, forKey: SharedDefaultsKey.targetAppConfigs)
        primaryStore.set(current.filter(\.isEnabled).map(\.id), forKey: SharedDefaultsKey.activeInterventions)
        writeActiveInterventionsPlistLocked(current)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
    }

    // MARK: - Intervention Booster Config, Schedules & Focus Filters

    public var interventionBoosterConfig: InterventionBoosterConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable(InterventionBoosterConfig.self, forKey: SharedDefaultsKey.interventionBoosterConfig)
                ?? InterventionBoosterConfig()
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.interventionBoosterConfig)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
        }
    }

    public var interventionSchedules: [InterventionSchedule] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable([InterventionSchedule].self, forKey: SharedDefaultsKey.interventionSchedules) ?? []
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.interventionSchedules)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
        }
    }

    public var focusFilterRules: [FocusFilterRule] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable([FocusFilterRule].self, forKey: SharedDefaultsKey.focusFilterRules) ?? []
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.focusFilterRules)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
        }
    }

    // MARK: - Block Sessions (Manual up to 200h, Multi-Session, Pause/Resume, Soft vs Strict)

    public func allBlockSessions() -> [BlockSession] {
        lock.lock()
        defer { lock.unlock() }
        return primaryStore.codable([BlockSession].self, forKey: SharedDefaultsKey.activeManualBlockSessions) ?? []
    }

    public func activeBlockSessions(at date: Date = Date()) -> [BlockSession] {
        allBlockSessions().filter { $0.isCurrentlyActive(at: date) }
    }

    public func blockSession(id: UUID) -> BlockSession? {
        allBlockSessions().first { $0.id == id }
    }

    public func saveBlockSession(_ session: BlockSession) {
        lock.lock()
        var sessions = primaryStore.codable([BlockSession].self, forKey: SharedDefaultsKey.activeManualBlockSessions) ?? []
        if let idx = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[idx] = session
        } else {
            sessions.append(session)
        }
        persistBlockSessionsLocked(sessions)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: session.id)
    }

    @discardableResult
    public func pauseBlockSession(id: UUID, at date: Date = Date()) -> BlockSession? {
        lock.lock()
        var sessions = primaryStore.codable([BlockSession].self, forKey: SharedDefaultsKey.activeManualBlockSessions) ?? []
        guard let idx = sessions.firstIndex(where: { $0.id == id }),
              sessions[idx].allowsPause,
              sessions[idx].status == .active else {
            lock.unlock()
            return nil
        }
        sessions[idx].status = .paused
        sessions[idx].pausedAt = date
        let updated = sessions[idx]
        persistBlockSessionsLocked(sessions)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: id)
        return updated
    }

    @discardableResult
    public func resumeBlockSession(id: UUID, at date: Date = Date()) -> BlockSession? {
        lock.lock()
        var sessions = primaryStore.codable([BlockSession].self, forKey: SharedDefaultsKey.activeManualBlockSessions) ?? []
        guard let idx = sessions.firstIndex(where: { $0.id == id }),
              sessions[idx].status == .paused else {
            lock.unlock()
            return nil
        }
        if let pausedAt = sessions[idx].pausedAt, let endsAt = sessions[idx].endsAt {
            let pausedDuration = max(0, date.timeIntervalSince(pausedAt))
            sessions[idx].accumulatedPauseSeconds += pausedDuration
            sessions[idx].endsAt = endsAt.addingTimeInterval(pausedDuration)
        }
        sessions[idx].pausedAt = nil
        sessions[idx].status = .active
        let updated = sessions[idx]
        persistBlockSessionsLocked(sessions)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: id)
        return updated
    }

    public func endBlockSession(id: UUID, at date: Date = Date()) {
        lock.lock()
        var sessions = primaryStore.codable([BlockSession].self, forKey: SharedDefaultsKey.activeManualBlockSessions) ?? []
        if let idx = sessions.firstIndex(where: { $0.id == id }) {
            guard !sessions[idx].isStrict else {
                lock.unlock()
                return
            }
            sessions[idx].status = .completed
            sessions[idx].endsAt = date
        }
        persistBlockSessionsLocked(sessions)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: id)
    }

    public func deleteBlockSession(id: UUID) {
        lock.lock()
        var sessions = primaryStore.codable([BlockSession].self, forKey: SharedDefaultsKey.activeManualBlockSessions) ?? []
        if let existing = sessions.first(where: { $0.id == id }), existing.isStrict && existing.isCurrentlyActive() {
            lock.unlock()
            return
        }
        sessions.removeAll { $0.id == id }
        let deletedCount = primaryStore.integer(forKey: SharedDefaultsKey.deletedSessionsCount) + 1
        primaryStore.set(deletedCount, forKey: SharedDefaultsKey.deletedSessionsCount)
        persistBlockSessionsLocked(sessions)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: id)
    }

    // MARK: - Recurring, Morning, Step Count, Location, NFC & Adult Detox Configs

    public var recurringBlockSchedules: [RecurringBlockSchedule] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable([RecurringBlockSchedule].self, forKey: SharedDefaultsKey.recurringBlockSchedules) ?? []
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.recurringBlockSchedules)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
    }

    public var phoneFreeMorningConfig: PhoneFreeMorningConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable(PhoneFreeMorningConfig.self, forKey: SharedDefaultsKey.phoneFreeMorningConfig)
                ?? PhoneFreeMorningConfig()
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.phoneFreeMorningConfig)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
    }

    public var stepCountBlockConfig: StepCountBlockConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable(StepCountBlockConfig.self, forKey: SharedDefaultsKey.stepCountBlockConfig)
                ?? StepCountBlockConfig()
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.stepCountBlockConfig)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
    }

    public var locationBlockConfigs: [LocationBlockConfig] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable([LocationBlockConfig].self, forKey: SharedDefaultsKey.locationBlockConfigs) ?? []
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.locationBlockConfigs)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
    }

    public var nfcBlockConfigs: [NFCBlockConfig] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable([NFCBlockConfig].self, forKey: SharedDefaultsKey.nfcBlockConfigs) ?? []
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.nfcBlockConfigs)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
    }

    public var adultDetoxConfig: AdultDetoxConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable(AdultDetoxConfig.self, forKey: SharedDefaultsKey.adultDetoxConfig)
                ?? AdultDetoxConfig()
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.adultDetoxConfig)
            primaryStore.set(newValue.additionalBlockedURLs, forKey: SharedDefaultsKey.additionalPornBlockerUrls)
            lock.unlock()
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
    }

    public var muteNotificationsOfBlockedApps: Bool {
        get { primaryStore.bool(forKey: SharedDefaultsKey.muteNotificationsOfBlockedApps, default: false) }
        set { primaryStore.set(newValue, forKey: SharedDefaultsKey.muteNotificationsOfBlockedApps) }
    }

    // MARK: - Blocking Evaluation & Shield Copy

    public func activeBlockingReason(forAppId appId: String, at date: Date = Date()) -> ActiveBlockingReason? {
        for session in activeBlockSessions(at: date) where session.blocks(appId: appId) {
            return .manualBlockSession(
                sessionName: session.name,
                remainingSeconds: session.remainingSeconds(at: date),
                strict: session.isStrict
            )
        }

        for schedule in recurringBlockSchedules where schedule.isActive(at: date) {
            let matches: Bool = schedule.scope == .blockAllWithExemptions
                ? !schedule.exemptAppIds.contains(appId)
                : schedule.targetAppIds.contains(appId)
            if matches {
                return .recurringSchedule(scheduleName: schedule.name, strict: schedule.strictness == .strict)
            }
        }

        let morning = phoneFreeMorningConfig
        if morning.isBlockingActive(at: date),
           (morning.targetAppIds.isEmpty || morning.targetAppIds.contains(appId)),
           let until = morning.activeUntil {
            return .phoneFreeMorning(remainingSeconds: max(0, until.timeIntervalSince(date)))
        }

        let steps = stepCountBlockConfig
        if steps.isBlockingActive, (steps.targetAppIds.isEmpty || steps.targetAppIds.contains(appId)) {
            return .stepCountGoal(currentSteps: steps.currentStepsToday, goalSteps: steps.dailyStepGoal)
        }

        for location in locationBlockConfigs where location.isBlockingActive {
            if location.targetAppIds.isEmpty || location.targetAppIds.contains(appId) {
                return .locationRule(locationName: location.name)
            }
        }

        for nfc in nfcBlockConfigs where nfc.isBlockActive {
            if nfc.targetAppIds.isEmpty || nfc.targetAppIds.contains(appId) {
                return .nfcTag(tagName: nfc.tagName)
            }
        }

        for rule in focusFilterRules where rule.isActive && rule.behavior == .blockCompletely {
            if rule.targetAppIds.isEmpty || rule.targetAppIds.contains(appId) {
                return .focusFilter(focusName: rule.focusName)
            }
        }

        if shouldShowReInterventionShield(forAppId: appId, at: date) {
            let displayName = targetAppConfig(forAppId: appId)?.displayName ?? appId
            return .reInterventionRequired(appName: displayName)
        }

        return nil
    }

    public func isAppCurrentlyBlocked(_ appId: String, at date: Date = Date()) -> Bool {
        activeBlockingReason(forAppId: appId, at: date) != nil
    }

    public func activeBlockingReason(forDomain domain: String, at date: Date = Date()) -> ActiveBlockingReason? {
        let normalized = SafariSiteRule.normalizeHost(domain)

        for session in activeBlockSessions(at: date) where session.blocks(domain: normalized) {
            return .manualBlockSession(
                sessionName: session.name,
                remainingSeconds: session.remainingSeconds(at: date),
                strict: session.isStrict
            )
        }

        for schedule in recurringBlockSchedules where schedule.isActive(at: date) {
            if schedule.blockedDomains.contains(where: { normalized == $0.lowercased() || normalized.hasSuffix("." + $0.lowercased()) }) {
                return .recurringSchedule(scheduleName: schedule.name, strict: schedule.strictness == .strict)
            }
        }

        let adult = adultDetoxConfig
        if adult.isCurrentlyBlocking(at: date),
           adult.additionalBlockedURLs.contains(where: { normalized.contains($0.lowercased()) }) {
            return .adultDetox
        }

        return nil
    }

    public func isDomainCurrentlyBlocked(_ domain: String, at date: Date = Date()) -> Bool {
        activeBlockingReason(forDomain: domain, at: date) != nil
    }

    public func shieldDisplayContent(
        forAppId appId: String,
        localizedAppName: String? = nil,
        at date: Date = Date()
    ) -> ShieldDisplayContent {
        let appName = localizedAppName ?? targetAppConfig(forAppId: appId)?.displayName ?? L10n.tr("shield.default_app_name", defaultValue: "this app")

        if let reason = activeBlockingReason(forAppId: appId, at: date) {
            switch reason {
            case .manualBlockSession(let sessionName, let remaining, let strict):
                return ShieldDisplayContent(
                    title: L10n.Shield.allAppsBlocked,
                    subtitle: L10n.Shield.blockSessionRemaining(
                        sessionName: sessionName,
                        remaining: Self.formatDurationShort(remaining)
                    ),
                    primaryButtonTitle: strict ? L10n.Shield.openOneSec : L10n.Shield.allowPause,
                    secondaryButtonTitle: strict ? nil : L10n.Shield.openOneSec,
                    showsInterventionAction: false,
                    allowsPause: !strict,
                    reason: reason
                )
            case .recurringSchedule(let scheduleName, let strict):
                return ShieldDisplayContent(
                    title: L10n.Shield.allAppsBlocked,
                    subtitle: scheduleName,
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: strict ? nil : L10n.Shield.allowPause,
                    showsInterventionAction: false,
                    allowsPause: !strict,
                    reason: reason
                )
            case .phoneFreeMorning(let remaining):
                return ShieldDisplayContent(
                    title: L10n.Shield.blockedByMorning(appName: appName),
                    subtitle: Self.formatDurationShort(remaining),
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: nil,
                    showsInterventionAction: false,
                    allowsPause: false,
                    reason: reason
                )
            case .stepCountGoal(let current, let goal):
                return ShieldDisplayContent(
                    title: L10n.Shield.blockedByStepGoal,
                    subtitle: L10n.Shield.stepProgressSubtitle(current: current, goal: goal),
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: nil,
                    showsInterventionAction: false,
                    allowsPause: false,
                    reason: reason
                )
            case .locationRule(let locationName):
                return ShieldDisplayContent(
                    title: L10n.Shield.blockedByLocation,
                    subtitle: locationName,
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: nil,
                    showsInterventionAction: false,
                    allowsPause: false,
                    reason: reason
                )
            case .nfcTag(let tagName):
                return ShieldDisplayContent(
                    title: L10n.Shield.blockedByNFC,
                    subtitle: tagName,
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: nil,
                    showsInterventionAction: false,
                    allowsPause: false,
                    reason: reason
                )
            case .focusFilter(let focusName):
                return ShieldDisplayContent(
                    title: L10n.Shield.blockedByFocus,
                    subtitle: focusName,
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: nil,
                    showsInterventionAction: false,
                    allowsPause: false,
                    reason: reason
                )
            case .adultDetox:
                return ShieldDisplayContent(
                    title: L10n.Shield.blockedByAdultDetox,
                    subtitle: L10n.Shield.lessScreentime,
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: nil,
                    showsInterventionAction: false,
                    allowsPause: false,
                    reason: reason
                )
            case .reInterventionRequired, .delayedGraceExpired, .timeLimitExpired:
                return ShieldDisplayContent(
                    title: L10n.Shield.interventionRequired(appName: appName),
                    subtitle: L10n.Shield.reInterventionNeeded(appName: appName),
                    primaryButtonTitle: L10n.Shield.openOneSec,
                    secondaryButtonTitle: L10n.Shield.dontWantToOpen(appName: appName),
                    showsInterventionAction: true,
                    allowsPause: false,
                    reason: reason
                )
            }
        }

        return ShieldDisplayContent(
            title: L10n.Shield.interventionRequired(appName: appName),
            subtitle: L10n.Shield.goThroughIntervention(appName: appName),
            primaryButtonTitle: L10n.Shield.openOneSec,
            secondaryButtonTitle: L10n.Shield.dontWantToOpen(appName: appName),
            showsInterventionAction: true,
            allowsPause: false,
            reason: .reInterventionRequired(appName: appName)
        )
    }

    public func shieldDisplayContent(forDomain domain: String, at date: Date = Date()) -> ShieldDisplayContent {
        shieldDisplayContent(forAppId: SafariSiteRule.normalizeHost(domain), localizedAppName: domain, at: date)
    }

    // MARK: - Safari Site Rules

    public func safariSiteRules() -> [SafariSiteRule] {
        lock.lock()
        defer { lock.unlock() }
        return primaryStore.codable([SafariSiteRule].self, forKey: SharedDefaultsKey.safariSiteRules) ?? []
    }

    public func safariSiteRule(forURL url: URL) -> SafariSiteRule? {
        safariSiteRules().first { $0.isEnabled && $0.matches(url: url) }
    }

    public func upsertSafariSiteRule(_ rule: SafariSiteRule) {
        lock.lock()
        var rules = primaryStore.codable([SafariSiteRule].self, forKey: SharedDefaultsKey.safariSiteRules) ?? []
        if let idx = rules.firstIndex(where: { $0.id == rule.id || $0.host == rule.host }) {
            rules[idx] = rule
        } else {
            rules.append(rule)
        }
        primaryStore.setCodable(rules, forKey: SharedDefaultsKey.safariSiteRules)
        primaryStore.set(rules.filter(\.isEnabled).map(\.host), forKey: SharedDefaultsKey.additionalBlockedHostnames)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.safariRulesDidChange, object: rule.host)
    }

    public func removeSafariSiteRule(id: UUID) {
        lock.lock()
        var rules = primaryStore.codable([SafariSiteRule].self, forKey: SharedDefaultsKey.safariSiteRules) ?? []
        rules.removeAll { $0.id == id }
        primaryStore.setCodable(rules, forKey: SharedDefaultsKey.safariSiteRules)
        primaryStore.set(rules.filter(\.isEnabled).map(\.host), forKey: SharedDefaultsKey.additionalBlockedHostnames)
        lock.unlock()

        NotificationCenter.default.post(name: CrossProcessNotification.safariRulesDidChange, object: nil)
    }

    public func canViewWebsite(_ url: URL, at date: Date = Date()) -> Bool {
        guard let host = url.host else { return true }
        if isDomainCurrentlyBlocked(host, at: date) {
            return false
        }
        guard let rule = safariSiteRule(forURL: url) else {
            return true
        }
        lock.lock()
        let deadlines = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.websiteAllowanceDeadlines) ?? [:]
        lock.unlock()
        guard let deadline = deadlines[rule.host] else {
            return rule.mode == .delayed
        }
        return date < deadline
    }

    public func grantTemporaryWebsiteAccess(forURL url: URL, seconds: TimeInterval, at date: Date = Date()) {
        guard let host = url.host else { return }
        let normalized = SafariSiteRule.normalizeHost(host)
        lock.lock()
        var deadlines = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.websiteAllowanceDeadlines) ?? [:]
        deadlines[normalized] = date.addingTimeInterval(max(15, seconds))
        reInterventionStore.setCodable(deadlines, forKey: SharedDefaultsKey.websiteAllowanceDeadlines)
        lock.unlock()
    }

    @discardableResult
    public func recordSafariOpenAttempt(forURL url: URL, at date: Date = Date()) -> Int {
        guard let host = url.host else { return 0 }
        let normalized = SafariSiteRule.normalizeHost(host)
        lock.lock()
        var rules = primaryStore.codable([SafariSiteRule].self, forKey: SharedDefaultsKey.safariSiteRules) ?? []
        var updatedCount = 1
        if let idx = rules.firstIndex(where: { $0.host == normalized }) {
            rules[idx].openAttemptsLast24h += 1
            rules[idx].lastVisitedAt = date
            updatedCount = rules[idx].openAttemptsLast24h
            primaryStore.setCodable(rules, forKey: SharedDefaultsKey.safariSiteRules)
        }
        lock.unlock()
        recordOpenAttempt(appId: normalized, didContinue: false, durationSeconds: 0, at: date)
        return updatedCount
    }

    public func recordSafariVisibleSeconds(_ deltaSeconds: TimeInterval, forURL url: URL, at date: Date = Date()) {
        guard deltaSeconds > 0, let host = url.host else { return }
        let normalized = SafariSiteRule.normalizeHost(host)

        lock.lock()
        var rules = primaryStore.codable([SafariSiteRule].self, forKey: SharedDefaultsKey.safariSiteRules) ?? []
        if let idx = rules.firstIndex(where: { $0.host == normalized }) {
            rules[idx].consumedVisibleSecondsToday += deltaSeconds
            rules[idx].lastVisitedAt = date
            primaryStore.setCodable(rules, forKey: SharedDefaultsKey.safariSiteRules)
        }
        let totalWebSeconds = reInterventionStore.double(forKey: SharedDefaultsKey.websiteReInterventionConsumedSeconds) + deltaSeconds
        reInterventionStore.set(totalWebSeconds, forKey: SharedDefaultsKey.websiteReInterventionConsumedSeconds)
        lock.unlock()
    }

    // MARK: - 24h Open Attempt Counters & Intentional App Switching

    public func openAttemptsLast24Hours(forAppId appId: String, at date: Date = Date()) -> Int {
        let cutoff = date.addingTimeInterval(-86_400)
        return attemptEvents().filter { $0.appId == appId && $0.timestamp >= cutoff }.count
    }

    public func timeSpentLast24Hours(forAppId appId: String, at date: Date = Date()) -> TimeInterval {
        let cutoff = date.addingTimeInterval(-86_400)
        return attemptEvents()
            .filter { $0.appId == appId && $0.timestamp >= cutoff && $0.didContinue }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    public func lastOpenedDate(forAppId appId: String) -> Date? {
        attemptEvents()
            .filter { $0.appId == appId }
            .max(by: { $0.timestamp < $1.timestamp })?
            .timestamp
    }

    public func recordOpenAttempt(
        appId: String,
        didContinue: Bool,
        durationSeconds: TimeInterval = 0,
        estimatedSecondsSaved: TimeInterval = 180,
        at date: Date = Date()
    ) {
        let event = AttemptEvent(
            appId: appId,
            timestamp: date,
            didContinue: didContinue,
            durationSeconds: durationSeconds,
            estimatedSecondsSaved: estimatedSecondsSaved
        )

        lock.lock()
        var events = primaryStore.codable([AttemptEvent].self, forKey: SharedDefaultsKey.attemptEventsLog) ?? []
        events.append(event)
        // Retain last 30 days of granular events in UserDefaults for fast widget/extension queries.
        let retentionCutoff = date.addingTimeInterval(-30 * 86_400)
        events.removeAll { $0.timestamp < retentionCutoff }
        primaryStore.setCodable(events, forKey: SharedDefaultsKey.attemptEventsLog)

        let totalAttempts = primaryStore.integer(forKey: SharedDefaultsKey.attemptCount) + 1
        primaryStore.set(totalAttempts, forKey: SharedDefaultsKey.attemptCount)
        if didContinue {
            let totalContinued = primaryStore.integer(forKey: SharedDefaultsKey.continueToConsumeCount) + 1
            primaryStore.set(totalContinued, forKey: SharedDefaultsKey.continueToConsumeCount)
        }

        // Update daily metric bucket
        let dayStart = Calendar.current.startOfDay(for: date)
        var metrics = primaryStore.codable([DailyAttemptMetric].self, forKey: SharedDefaultsKey.dailyAttemptMetrics) ?? []
        if let idx = metrics.firstIndex(where: { $0.appId == appId && Calendar.current.isDate($0.date, inSameDayAs: dayStart) }) {
            metrics[idx].openAttempts += 1
            if didContinue {
                metrics[idx].continuedCount += 1
                metrics[idx].actualTimeSpentSeconds += max(0, durationSeconds)
            } else {
                metrics[idx].preventedCount += 1
                metrics[idx].estimatedTimeSavedSeconds += max(0, estimatedSecondsSaved)
            }
        } else {
            metrics.append(DailyAttemptMetric(
                date: dayStart,
                appId: appId,
                openAttempts: 1,
                preventedCount: didContinue ? 0 : 1,
                continuedCount: didContinue ? 1 : 0,
                estimatedTimeSavedSeconds: didContinue ? 0 : max(0, estimatedSecondsSaved),
                actualTimeSpentSeconds: didContinue ? max(0, durationSeconds) : 0
            ))
        }
        primaryStore.setCodable(metrics, forKey: SharedDefaultsKey.dailyAttemptMetrics)
        lock.unlock()
    }

    public func recordPreventedAttempt(appId: String, estimatedSecondsSaved: TimeInterval = 180, at date: Date = Date()) {
        recordOpenAttempt(appId: appId, didContinue: false, durationSeconds: 0, estimatedSecondsSaved: estimatedSecondsSaved, at: date)
    }

    public func recordAppClosed(appId: String, at date: Date = Date()) {
        lock.lock()
        var timestamps = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.intentionalAppCloseTimestamps) ?? [:]
        timestamps[appId] = date
        reInterventionStore.setCodable(timestamps, forKey: SharedDefaultsKey.intentionalAppCloseTimestamps)
        let closes24 = reInterventionStore.integer(forKey: SharedDefaultsKey.closesLast24hrs) + 1
        reInterventionStore.set(closes24, forKey: SharedDefaultsKey.closesLast24hrs)
        lock.unlock()
    }

    public func isWithinIntentionalSwitchingWindow(forAppId appId: String, at date: Date = Date()) -> Bool {
        guard let config = targetAppConfig(forAppId: appId),
              config.interventionMode == .intentionalSwitch || config.intentionalSwitchingWindowSeconds > 0 else {
            return false
        }
        lock.lock()
        let timestamps = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.intentionalAppCloseTimestamps) ?? [:]
        lock.unlock()
        guard let closedAt = timestamps[appId] else { return false }
        return date.timeIntervalSince(closedAt) <= config.intentionalSwitchingWindowSeconds
    }

    // MARK: - Re-Intervention Deadlines & Shield Routing

    public func reInterventionDeadline(forAppId appId: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        let map = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.reInterventionDeadlines) ?? [:]
        return map[appId]
    }

    public func setReInterventionDeadline(_ deadline: Date, forAppId appId: String) {
        lock.lock()
        var map = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.reInterventionDeadlines) ?? [:]
        map[appId] = deadline
        reInterventionStore.setCodable(map, forKey: SharedDefaultsKey.reInterventionDeadlines)
        reInterventionStore.set(Date(), forKey: SharedDefaultsKey.latestReInterventionRequestTimeStamp)
        lock.unlock()
    }

    public func clearReInterventionDeadline(forAppId appId: String) {
        lock.lock()
        var map = reInterventionStore.codable([String: Date].self, forKey: SharedDefaultsKey.reInterventionDeadlines) ?? [:]
        map.removeValue(forKey: appId)
        reInterventionStore.setCodable(map, forKey: SharedDefaultsKey.reInterventionDeadlines)
        lock.unlock()
    }

    public func shouldShowReInterventionShield(forAppId appId: String, at date: Date = Date()) -> Bool {
        guard let deadline = reInterventionDeadline(forAppId: appId) else { return false }
        return date >= deadline
    }

    public var pendingShieldRequestedAppId: String? {
        get { reInterventionStore.string(forKey: SharedDefaultsKey.appIdRequestedInAppInterventionShield) }
        set { reInterventionStore.set(newValue, forKey: SharedDefaultsKey.appIdRequestedInAppInterventionShield) }
    }

    // MARK: - Stats Metrics

    public func dailyMetrics(days: Int = 30, at date: Date = Date()) -> [DailyAttemptMetric] {
        lock.lock()
        let metrics = primaryStore.codable([DailyAttemptMetric].self, forKey: SharedDefaultsKey.dailyAttemptMetrics) ?? []
        lock.unlock()
        let cutoff = Calendar.current.date(byAdding: .day, value: -max(1, days), to: date) ?? date
        return metrics.filter { $0.date >= cutoff }.sorted { $0.date < $1.date }
    }

    public func statsSummary(at date: Date = Date()) -> StatsSummary {
        let metrics = dailyMetrics(days: 365, at: date)
        let events = attemptEvents()
        let cutoff24h = date.addingTimeInterval(-86_400)
        let recentEvents = events.filter { $0.timestamp >= cutoff24h }

        let totalAttempts = metrics.reduce(0) { $0 + $1.openAttempts }
        let totalPrevented = metrics.reduce(0) { $0 + $1.preventedCount }
        let totalContinued = metrics.reduce(0) { $0 + $1.continuedCount }
        let totalSaved = metrics.reduce(0.0) { $0 + $1.estimatedTimeSavedSeconds }
        let last24hTime = recentEvents.filter(\.didContinue).reduce(0.0) { $0 + $1.durationSeconds }

        return StatsSummary(
            totalOpenAttempts: max(totalAttempts, primaryStore.integer(forKey: SharedDefaultsKey.attemptCount)),
            totalPrevented: totalPrevented,
            totalContinued: max(totalContinued, primaryStore.integer(forKey: SharedDefaultsKey.continueToConsumeCount)),
            estimatedTimeSavedSeconds: totalSaved,
            currentStreakDays: primaryStore.integer(forKey: SharedDefaultsKey.currentStreakDays),
            longestStreakDays: primaryStore.integer(forKey: SharedDefaultsKey.longestStreakDays),
            last24HoursAttempts: recentEvents.count,
            last24HoursTimeSpentSeconds: last24hTime,
            lastAppOpenedAt: events.max(by: { $0.timestamp < $1.timestamp })?.timestamp,
            dailyMetrics: metrics
        )
    }

    // MARK: - Active Intentions, Journal Drafts & Healthy Alternatives

    public func recentIntentions(limit: Int = 50) -> [IntentionEntry] {
        lock.lock()
        let entries = journalingStore.codable([IntentionEntry].self, forKey: SharedDefaultsKey.intentionHistoryLog) ?? []
        lock.unlock()
        return Array(entries.sorted { $0.createdAt > $1.createdAt }.prefix(max(1, limit)))
    }

    public func saveIntention(_ entry: IntentionEntry) {
        lock.lock()
        var entries = journalingStore.codable([IntentionEntry].self, forKey: SharedDefaultsKey.intentionHistoryLog) ?? []
        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[idx] = entry
        } else {
            entries.insert(entry, at: 0)
        }
        if entries.count > 250 {
            entries = Array(entries.prefix(250))
        }
        journalingStore.setCodable(entries, forKey: SharedDefaultsKey.intentionHistoryLog)
        lock.unlock()
    }

    public var recentJournalDraft: JournalEntryDraft? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return journalingStore.codable(JournalEntryDraft.self, forKey: SharedDefaultsKey.recentJournalDraft)
        }
        set {
            lock.lock()
            journalingStore.setCodable(newValue, forKey: SharedDefaultsKey.recentJournalDraft)
            lock.unlock()
        }
    }

    public func healthyAlternatives() -> [HealthyAlternativeItem] {
        lock.lock()
        defer { lock.unlock() }
        return primaryStore.codable([HealthyAlternativeItem].self, forKey: SharedDefaultsKey.healthyAlternativesList) ?? []
    }

    public func saveHealthyAlternatives(_ items: [HealthyAlternativeItem]) {
        lock.lock()
        primaryStore.setCodable(items, forKey: SharedDefaultsKey.healthyAlternativesList)
        lock.unlock()
    }

    // MARK: - Cheat Lock, Notifications, App Icon & Onboarding

    public var cheatLockConfig: CheatLockConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable(CheatLockConfig.self, forKey: SharedDefaultsKey.cheatLockConfig) ?? CheatLockConfig()
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.cheatLockConfig)
            lock.unlock()
        }
    }

    public var notificationConfig: NotificationConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return primaryStore.codable(NotificationConfig.self, forKey: SharedDefaultsKey.notificationConfig) ?? NotificationConfig()
        }
        set {
            lock.lock()
            primaryStore.setCodable(newValue, forKey: SharedDefaultsKey.notificationConfig)
            lock.unlock()
        }
    }

    public var selectedAppIcon: AppIconOption {
        get {
            guard let raw = primaryStore.string(forKey: SharedDefaultsKey.selectedAppIcon),
                  let option = AppIconOption(rawValue: raw) else {
                return .sakuraCatFocus
            }
            return option
        }
        set {
            primaryStore.set(newValue.rawValue, forKey: SharedDefaultsKey.selectedAppIcon)
        }
    }

    public var isOnboardingCompleted: Bool {
        get { primaryStore.bool(forKey: SharedDefaultsKey.onboardingCompleted, default: false) }
        set { primaryStore.set(newValue, forKey: SharedDefaultsKey.onboardingCompleted) }
    }

    // MARK: - Private Helpers

    private func attemptEvents() -> [AttemptEvent] {
        lock.lock()
        defer { lock.unlock() }
        return primaryStore.codable([AttemptEvent].self, forKey: SharedDefaultsKey.attemptEventsLog) ?? []
    }

    private func persistBlockSessionsLocked(_ sessions: [BlockSession]) {
        primaryStore.setCodable(sessions, forKey: SharedDefaultsKey.activeManualBlockSessions)
        primaryStore.set(Date(), forKey: SharedDefaultsKey.blockSessionsUpdated)

        let active = sessions.filter { $0.isCurrentlyActive() }
        primaryStore.set(!active.isEmpty, forKey: SharedDefaultsKey.blockedByBlockSession)
        if let first = active.first {
            primaryStore.set(first.id.uuidString, forKey: SharedDefaultsKey.blockSessionId)
            primaryStore.set(first.startedAt, forKey: SharedDefaultsKey.blockSessionStartTimestamp)
            primaryStore.set(first.endsAt, forKey: SharedDefaultsKey.blockSessionEndTimestamp)
            primaryStore.set(first.isStrict, forKey: SharedDefaultsKey.blockingNoMercy)
            primaryStore.set(first.allowsPause, forKey: SharedDefaultsKey.allowsPause)
        }
        writeBlockSessionsMetadataPlistLocked(sessions)
    }

    private func writeActiveInterventionsPlistLocked(_ configs: [TargetAppConfig]) {
        guard let groupURL = AppGroupID.primary.containerURL else { return }
        let fileURL = groupURL.appendingPathComponent(AppGroupFile.activeInterventionsPlist)
        let payload: [[String: Any]] = configs.map { cfg in
            [
                "id": cfg.id,
                "displayName": cfg.displayName,
                "mode": cfg.interventionMode.rawValue,
                "enabled": cfg.isEnabled
            ]
        }
        if let data = try? PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func writeBlockSessionsMetadataPlistLocked(_ sessions: [BlockSession]) {
        guard let groupURL = AppGroupID.primary.containerURL else { return }
        let fileURL = groupURL.appendingPathComponent(AppGroupFile.blockSessionsMetadataPlist)
        let payload: [[String: Any]] = sessions.map { s in
            [
                "id": s.id.uuidString,
                "name": s.name,
                "status": s.status.rawValue,
                "strict": s.isStrict,
                "endsAt": s.endsAt?.timeIntervalSince1970 ?? 0
            ]
        }
        if let data = try? PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private static func formatDurationShort(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(max(1, minutes))m"
    }
}
