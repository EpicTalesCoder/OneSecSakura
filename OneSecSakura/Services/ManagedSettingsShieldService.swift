import Combine
import Foundation
import SharedKit

#if canImport(ManagedSettings)
import ManagedSettings
#endif
#if canImport(FamilyControls)
import FamilyControls
#endif

// MARK: - ManagedSettingsShieldService

@MainActor
public final class ManagedSettingsShieldService: ObservableObject {
    @Published public private(set) var activeBlockingReasons: [ActiveBlockingReason] = []
    @Published public private(set) var shieldedAppIdentifiers: Set<String> = []
    @Published public private(set) var shieldedDomains: Set<String> = []
    @Published public private(set) var isAdultContentFilterEnabled: Bool = false
    @Published public private(set) var isUninstallLockApplied: Bool = false
    @Published public private(set) var lastSyncedAt: Date?

    private let repository: AppGroupRepository
    private let familyControls: FamilyControlsManager
    private let store: SharedStore
    private var cancellables = Set<AnyCancellable>()

    private enum StoreName {
        static let blockSessions = "wtf.onesecsakura.store.blockSessions"
        static let recurring = "wtf.onesecsakura.store.recurring"
        static let phoneFreeMorning = "wtf.onesecsakura.store.phoneFreeMorning"
        static let stepCount = "wtf.onesecsakura.store.stepCount"
        static let location = "wtf.onesecsakura.store.location"
        static let nfc = "wtf.onesecsakura.store.nfc"
        static let adultDetox = "wtf.onesecsakura.store.adultDetox"
        static let reIntervention = "wtf.onesecsakura.store.reIntervention"
        static let focusFilter = "wtf.onesecsakura.store.focusFilter"
        static let cheatLock = "wtf.onesecsakura.store.cheatLock"
    }

    public init(
        repository: AppGroupRepository = .shared,
        familyControls: FamilyControlsManager,
        store: SharedStore = .primary
    ) {
        self.repository = repository
        self.familyControls = familyControls
        self.store = store
        observeStateChanges()
    }

    // MARK: - Full Sync

    public func syncAllShields(at date: Date = Date()) {
        var reasons: [ActiveBlockingReason] = []
        var apps = Set<String>()
        var domains = Set<String>()

        applyManualBlockSessionsShields(at: date, reasons: &reasons, apps: &apps, domains: &domains)
        applyRecurringScheduleShields(at: date, reasons: &reasons, apps: &apps, domains: &domains)
        applyPhoneFreeMorningShields(at: date, reasons: &reasons, apps: &apps, domains: &domains)
        applyStepCountShields(reasons: &reasons, apps: &apps, domains: &domains)
        applyLocationShields(reasons: &reasons, apps: &apps, domains: &domains)
        applyNFCShields(reasons: &reasons, apps: &apps, domains: &domains)
        applyFocusFilterShields(reasons: &reasons, apps: &apps, domains: &domains)
        applyAdultDetoxShields(at: date, reasons: &reasons, domains: &domains)
        applyReInterventionShields(at: date, reasons: &reasons, apps: &apps)
        applyCheatLockProtections(at: date)

        activeBlockingReasons = reasons
        shieldedAppIdentifiers = apps
        shieldedDomains = domains
        lastSyncedAt = date

        store.set(Array(apps).sorted(), forKey: SharedDefaultsKey.blockedAppIdentifiers)
        store.set(Array(domains).sorted(), forKey: SharedDefaultsKey.additionalBlockedHostnames)
        familyControls.refreshStrictBlockState(at: date)
    }

    public func clearAllNonStrictShields(at date: Date = Date()) {
        let strictActive = familyControls.refreshStrictBlockState(at: date)
        guard !strictActive else {
            syncAllShields(at: date)
            return
        }
        clearStore(named: StoreName.blockSessions)
        clearStore(named: StoreName.recurring)
        clearStore(named: StoreName.phoneFreeMorning)
        clearStore(named: StoreName.stepCount)
        clearStore(named: StoreName.location)
        clearStore(named: StoreName.nfc)
        clearStore(named: StoreName.reIntervention)
        clearStore(named: StoreName.focusFilter)
        if !repository.adultDetoxConfig.isCurrentlyBlocking(at: date) {
            clearStore(named: StoreName.adultDetox)
            isAdultContentFilterEnabled = false
        }
        syncAllShields(at: date)
    }

    // MARK: - Targeted Operations

    public func shieldForReIntervention(appId: String, deadline: Date = Date()) {
        repository.setReInterventionDeadline(deadline, forAppId: appId)
        syncAllShields(at: max(Date(), deadline))
    }

    public func grantReInterventionTimeSlice(forAppId appId: String, minutes: Int, from date: Date = Date()) {
        let newDeadline = date.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        repository.setReInterventionDeadline(newDeadline, forAppId: appId)
        syncAllShields(at: date)
    }

    public func clearReInterventionShield(forAppId appId: String) {
        repository.clearReInterventionDeadline(forAppId: appId)
        syncAllShields()
    }

    public func updateAdultDetoxCustomURLs(_ rawURLs: [String]) {
        var config = repository.adultDetoxConfig
        let normalized = rawURLs
            .map { SafariSiteRule.normalizeHost($0) }
            .filter { !$0.isEmpty }
        var unique: [String] = []
        for host in normalized where !unique.contains(host) {
            unique.append(host)
            if unique.count >= AdultDetoxConfig.maxCustomURLs { break }
        }
        config.additionalBlockedURLs = unique
        repository.adultDetoxConfig = config
        syncAllShields()
    }

    public func temporarilyPauseAdultDetox(minutes: Int, at date: Date = Date()) -> Bool {
        var config = repository.adultDetoxConfig
        guard !config.isLocked(at: date), config.strictness == .soft else {
            return false
        }
        config.isTemporarilyPaused = true
        config.pausedUntil = date.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        repository.adultDetoxConfig = config
        syncAllShields(at: date)
        return true
    }

    // MARK: - Individual Store Applications

    private func applyManualBlockSessionsShields(
        at date: Date,
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let activeSessions = repository.activeBlockSessions(at: date)
        guard !activeSessions.isEmpty else {
            clearStore(named: StoreName.blockSessions)
            return
        }

        for session in activeSessions {
            reasons.append(.manualBlockSession(
                sessionName: session.name,
                remainingSeconds: session.remainingSeconds(at: date),
                strict: session.isStrict
            ))
            apps.formUnion(session.targetAppIds)
            domains.formUnion(session.blockedDomains)
        }

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.blockSessions))
            var selectedApps = Set<ApplicationToken>()
            var selectedCategories = Set<ActivityCategoryToken>()
            var selectedDomains = Set<WebDomainToken>()
            var exemptApps = Set<ApplicationToken>()
            var exemptDomains = Set<WebDomainToken>()
            var usesBlockAll = false

            for session in activeSessions {
                let sessionSelection = familyControls.selection(for: .blockSession(sessionId: session.id))
                let targetSelection = familyControls.combinedSelection(forTargetAppIds: session.targetAppIds)
                switch session.scope {
                case .blockSelected:
                    selectedApps.formUnion(sessionSelection.applicationTokens)
                    selectedApps.formUnion(targetSelection.applicationTokens)
                    selectedCategories.formUnion(sessionSelection.categoryTokens)
                    selectedCategories.formUnion(targetSelection.categoryTokens)
                    selectedDomains.formUnion(sessionSelection.webDomainTokens)
                    selectedDomains.formUnion(targetSelection.webDomainTokens)
                case .blockAllWithExemptions:
                    usesBlockAll = true
                    exemptApps.formUnion(sessionSelection.applicationTokens)
                    let exemptTargetSelection = familyControls.combinedSelection(forTargetAppIds: session.exemptAppIds)
                    exemptApps.formUnion(exemptTargetSelection.applicationTokens)
                    exemptDomains.formUnion(sessionSelection.webDomainTokens)
                }
            }

            if usesBlockAll {
                managedStore.shield.applications = nil
                managedStore.shield.applicationCategories = .all(except: exemptApps)
                managedStore.shield.webDomains = nil
                managedStore.shield.webDomainCategories = .all(except: exemptDomains)
            } else {
                managedStore.shield.applications = selectedApps.isEmpty ? nil : selectedApps
                managedStore.shield.applicationCategories = selectedCategories.isEmpty ? nil : .specific(selectedCategories)
                managedStore.shield.webDomains = selectedDomains.isEmpty ? nil : selectedDomains
                managedStore.shield.webDomainCategories = nil
            }
        }
        #endif
    }

    private func applyRecurringScheduleShields(
        at date: Date,
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let activeSchedules = repository.recurringBlockSchedules.filter { $0.isActive(at: date) }
        guard !activeSchedules.isEmpty else {
            clearStore(named: StoreName.recurring)
            return
        }

        for schedule in activeSchedules {
            reasons.append(.recurringSchedule(
                scheduleName: schedule.name,
                strict: schedule.strictness == .strict
            ))
            apps.formUnion(schedule.targetAppIds)
            domains.formUnion(schedule.blockedDomains)
        }

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.recurring))
            var selectedApps = Set<ApplicationToken>()
            var selectedCategories = Set<ActivityCategoryToken>()
            var selectedDomains = Set<WebDomainToken>()
            var exemptApps = Set<ApplicationToken>()
            var usesBlockAll = false

            for schedule in activeSchedules {
                let scheduleSelection = familyControls.selection(for: .recurringSchedule(scheduleId: schedule.id))
                let targetSelection = familyControls.combinedSelection(forTargetAppIds: schedule.targetAppIds)
                switch schedule.scope {
                case .blockSelected:
                    selectedApps.formUnion(scheduleSelection.applicationTokens)
                    selectedApps.formUnion(targetSelection.applicationTokens)
                    selectedCategories.formUnion(scheduleSelection.categoryTokens)
                    selectedDomains.formUnion(scheduleSelection.webDomainTokens)
                case .blockAllWithExemptions:
                    usesBlockAll = true
                    exemptApps.formUnion(scheduleSelection.applicationTokens)
                    exemptApps.formUnion(familyControls.combinedSelection(forTargetAppIds: schedule.exemptAppIds).applicationTokens)
                }
            }

            if usesBlockAll {
                managedStore.shield.applications = nil
                managedStore.shield.applicationCategories = .all(except: exemptApps)
                managedStore.shield.webDomainCategories = .all()
            } else {
                managedStore.shield.applications = selectedApps.isEmpty ? nil : selectedApps
                managedStore.shield.applicationCategories = selectedCategories.isEmpty ? nil : .specific(selectedCategories)
                managedStore.shield.webDomains = selectedDomains.isEmpty ? nil : selectedDomains
                managedStore.shield.webDomainCategories = nil
            }
        }
        #endif
    }

    private func applyPhoneFreeMorningShields(
        at date: Date,
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let morning = repository.phoneFreeMorningConfig
        guard morning.isBlockingActive(at: date), let until = morning.activeUntil else {
            clearStore(named: StoreName.phoneFreeMorning)
            return
        }

        reasons.append(.phoneFreeMorning(remainingSeconds: max(0, until.timeIntervalSince(date))))
        apps.formUnion(morning.targetAppIds)
        domains.formUnion(morning.blockedDomains)

        applySelectionShield(
            storeName: StoreName.phoneFreeMorning,
            scope: .phoneFreeMorning,
            fallbackAppIds: morning.targetAppIds
        )
    }

    private func applyStepCountShields(
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let steps = repository.stepCountBlockConfig
        guard steps.isBlockingActive else {
            clearStore(named: StoreName.stepCount)
            return
        }

        reasons.append(.stepCountGoal(currentSteps: steps.currentStepsToday, goalSteps: steps.dailyStepGoal))
        apps.formUnion(steps.targetAppIds)
        domains.formUnion(steps.blockedDomains)

        applySelectionShield(
            storeName: StoreName.stepCount,
            scope: .stepCountGoal,
            fallbackAppIds: steps.targetAppIds
        )
    }

    private func applyLocationShields(
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let activeLocations = repository.locationBlockConfigs.filter(\.isBlockingActive)
        guard !activeLocations.isEmpty else {
            clearStore(named: StoreName.location)
            return
        }

        for location in activeLocations {
            reasons.append(.locationRule(locationName: location.name))
            apps.formUnion(location.targetAppIds)
            domains.formUnion(location.blockedDomains)
        }

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.location))
            var combined = FamilyActivitySelection()
            for location in activeLocations {
                let s1 = familyControls.selection(for: .locationBlock(locationId: location.id))
                let s2 = familyControls.combinedSelection(forTargetAppIds: location.targetAppIds)
                combined.applicationTokens.formUnion(s1.applicationTokens)
                combined.applicationTokens.formUnion(s2.applicationTokens)
                combined.categoryTokens.formUnion(s1.categoryTokens)
                combined.categoryTokens.formUnion(s2.categoryTokens)
                combined.webDomainTokens.formUnion(s1.webDomainTokens)
                combined.webDomainTokens.formUnion(s2.webDomainTokens)
            }
            applySelection(combined, to: managedStore)
        }
        #endif
    }

    private func applyNFCShields(
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let activeNFC = repository.nfcBlockConfigs.filter(\.isBlockActive)
        guard !activeNFC.isEmpty else {
            clearStore(named: StoreName.nfc)
            return
        }

        for nfc in activeNFC {
            reasons.append(.nfcTag(tagName: nfc.tagName))
            apps.formUnion(nfc.targetAppIds)
            domains.formUnion(nfc.blockedDomains)
        }

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.nfc))
            var combined = FamilyActivitySelection()
            for nfc in activeNFC {
                let s1 = familyControls.selection(for: .nfcBlock(nfcId: nfc.id))
                let s2 = familyControls.combinedSelection(forTargetAppIds: nfc.targetAppIds)
                combined.applicationTokens.formUnion(s1.applicationTokens)
                combined.applicationTokens.formUnion(s2.applicationTokens)
                combined.categoryTokens.formUnion(s1.categoryTokens)
                combined.categoryTokens.formUnion(s2.categoryTokens)
                combined.webDomainTokens.formUnion(s1.webDomainTokens)
                combined.webDomainTokens.formUnion(s2.webDomainTokens)
            }
            applySelection(combined, to: managedStore)
        }
        #endif
    }

    private func applyFocusFilterShields(
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>,
        domains: inout Set<String>
    ) {
        let blockingRules = repository.focusFilterRules.filter {
            $0.isActive && $0.behavior == .blockCompletely
        }
        guard !blockingRules.isEmpty else {
            clearStore(named: StoreName.focusFilter)
            return
        }

        for rule in blockingRules {
            reasons.append(.focusFilter(focusName: rule.focusName))
            apps.formUnion(rule.targetAppIds)
        }

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.focusFilter))
            var combined = FamilyActivitySelection()
            for rule in blockingRules {
                let s1 = familyControls.selection(for: .focusFilter(ruleId: rule.id))
                let s2 = familyControls.combinedSelection(forTargetAppIds: rule.targetAppIds)
                combined.applicationTokens.formUnion(s1.applicationTokens)
                combined.applicationTokens.formUnion(s2.applicationTokens)
                combined.categoryTokens.formUnion(s1.categoryTokens)
                combined.webDomainTokens.formUnion(s1.webDomainTokens)
            }
            applySelection(combined, to: managedStore)
        }
        #endif
        _ = domains
    }

    private func applyAdultDetoxShields(
        at date: Date,
        reasons: inout [ActiveBlockingReason],
        domains: inout Set<String>
    ) {
        let detox = repository.adultDetoxConfig
        guard detox.isCurrentlyBlocking(at: date) else {
            clearStore(named: StoreName.adultDetox)
            isAdultContentFilterEnabled = false
            return
        }

        reasons.append(.adultDetox)
        let customDomains = Array(detox.additionalBlockedURLs.prefix(AdultDetoxConfig.maxCustomURLs))
        domains.formUnion(customDomains)
        isAdultContentFilterEnabled = true

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.adultDetox))
            let detoxSelection = familyControls.selection(for: .adultDetox)
            // System-wide adult content filter across Safari, third-party browsers, and in-app WebViews
            let customWebDomains = Set(customDomains.compactMap { raw -> WebDomain? in
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                let host = URL(string: trimmed)?.host ?? trimmed
                return WebDomain(domain: host)
            })
            managedStore.webContent.blockedByFilter = .auto(customWebDomains)
            managedStore.shield.webDomains = detoxSelection.webDomainTokens.isEmpty ? nil : detoxSelection.webDomainTokens
            managedStore.shield.applications = detoxSelection.applicationTokens.isEmpty ? nil : detoxSelection.applicationTokens
        }
        #endif
    }

    private func applyReInterventionShields(
        at date: Date,
        reasons: inout [ActiveBlockingReason],
        apps: inout Set<String>
    ) {
        let targets = repository.targetAppConfigs().filter(\.isEnabled)
        var dueAppIds: [String] = []

        for config in targets where repository.shouldShowReInterventionShield(forAppId: config.id, at: date) {
            dueAppIds.append(config.id)
            apps.insert(config.id)
            reasons.append(.reInterventionRequired(appName: config.displayName))
        }

        guard !dueAppIds.isEmpty else {
            clearStore(named: StoreName.reIntervention)
            return
        }

        #if canImport(ManagedSettings) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.reIntervention))
            var combined = FamilyActivitySelection()
            for appId in dueAppIds {
                let reSelection = familyControls.selection(for: .reIntervention(appId: appId))
                let targetSelection = familyControls.selection(for: .targetApp(appId: appId))
                combined.applicationTokens.formUnion(reSelection.applicationTokens)
                combined.applicationTokens.formUnion(targetSelection.applicationTokens)
                combined.categoryTokens.formUnion(reSelection.categoryTokens)
                combined.webDomainTokens.formUnion(reSelection.webDomainTokens)
            }
            applySelection(combined, to: managedStore)
        }
        #endif
    }

    private func applyCheatLockProtections(at date: Date) {
        let cheatLock = repository.cheatLockConfig
        let strictActive = familyControls.refreshStrictBlockState(at: date)
        let shouldDenyRemoval = strictActive || cheatLock.uninstallLockEnabled
        isUninstallLockApplied = shouldDenyRemoval

        #if canImport(ManagedSettings)
        if familyControls.hasSystemAuthorization {
            let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(StoreName.cheatLock))
            managedStore.application.denyAppRemoval = shouldDenyRemoval
            managedStore.dateAndTime.requireAutomaticDateAndTime = strictActive
        }
        #endif
    }

    // MARK: - Helpers

    private func applySelectionShield(storeName: String, scope: FamilySelectionScope, fallbackAppIds: [String]) {
        #if canImport(ManagedSettings) && canImport(FamilyControls)
        guard familyControls.hasSystemAuthorization else { return }
        let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(storeName))
        var selection = familyControls.selection(for: scope)
        if !fallbackAppIds.isEmpty {
            let fallback = familyControls.combinedSelection(forTargetAppIds: fallbackAppIds)
            selection.applicationTokens.formUnion(fallback.applicationTokens)
            selection.categoryTokens.formUnion(fallback.categoryTokens)
            selection.webDomainTokens.formUnion(fallback.webDomainTokens)
        }
        applySelection(selection, to: managedStore)
        #endif
    }

    #if canImport(ManagedSettings) && canImport(FamilyControls)
    private func applySelection(_ selection: FamilyActivitySelection, to managedStore: ManagedSettingsStore) {
        managedStore.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        managedStore.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        managedStore.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        managedStore.shield.webDomainCategories = nil
    }
    #endif

    private func clearStore(named name: String) {
        #if canImport(ManagedSettings)
        guard familyControls.hasSystemAuthorization else { return }
        let managedStore = ManagedSettingsStore(named: ManagedSettingsStore.Name(name))
        managedStore.clearAllSettings()
        #endif
    }

    private func observeStateChanges() {
        NotificationCenter.default.publisher(for: CrossProcessNotification.blockSessionsDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncAllShields()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: CrossProcessNotification.sharedStateDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncAllShields()
            }
            .store(in: &cancellables)
    }
}
