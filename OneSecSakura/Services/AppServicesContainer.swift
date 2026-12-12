import Combine
import Foundation
import SharedKit
import UIKit

// MARK: - InterventionEntryDecision

public enum InterventionEntryDecision: Equatable, Sendable {
    case proceedImmediately(reason: String)
    case showShield(ActiveBlockingReason)
    case requireIntervention(TargetAppConfig)
}

// MARK: - AppServicesContainer

@MainActor
public final class AppServicesContainer: ObservableObject {
    public static let shared = AppServicesContainer()

    // Core SharedKit Stores
    public let repository: AppGroupRepository
    public let persistence: PersistenceController
    public let storeKit: StoreKitManager

    // Screen Time & System Services
    public let familyControls: FamilyControlsManager
    public let shieldService: ManagedSettingsShieldService
    public let deviceActivity: DeviceActivityScheduler
    public let healthKit: HealthKitService
    public let notifications: NotificationScheduler
    public let deepLinkRouter: DeepLinkRouter

    // Hardware, Sensor & Media Services
    public let nfc: NFCReaderService
    public let location: LocationGeofenceService
    public let audioCoach: AudioBreathingCoachService
    public let haptics: HapticFeedbackService
    public let touchGrass: CoreMLTouchGrassService
    public let rotateMotion: CoreMotionRotateService
    public let mirrorCamera: FrontCameraMirrorService

    // Integrations, Backup & Background Services
    public let backup: CloudBackupService
    public let structured: StructuredSyncService
    public let lengo: LENGOService
    public let shortcutsSetup: ShortcutsSetupService
    public let bgTasks: BGTaskCoordinator
    public let accountability: AccountabilityService

    @Published public private(set) var isBootstrapped: Bool = false

    private var cancellables = Set<AnyCancellable>()

    public init(
        repository: AppGroupRepository = .shared,
        persistence: PersistenceController = .shared,
        storeKit: StoreKitManager = .shared
    ) {
        self.repository = repository
        self.persistence = persistence
        self.storeKit = storeKit

        let familyControls = FamilyControlsManager(repository: repository)
        let shieldService = ManagedSettingsShieldService(repository: repository, familyControls: familyControls)
        let deviceActivity = DeviceActivityScheduler(repository: repository, familyControls: familyControls)
        let healthKit = HealthKitService(repository: repository)
        let notifications = NotificationScheduler(repository: repository)
        let deepLinkRouter = DeepLinkRouter(repository: repository)

        let nfc = NFCReaderService(repository: repository)
        let location = LocationGeofenceService(repository: repository)
        let audioCoach = AudioBreathingCoachService()
        let haptics = HapticFeedbackService()
        let touchGrass = CoreMLTouchGrassService()
        let rotateMotion = CoreMotionRotateService()
        let mirrorCamera = FrontCameraMirrorService()

        let backup = CloudBackupService(repository: repository, persistence: persistence)
        let structured = StructuredSyncService()
        let lengo = LENGOService()
        let shortcutsSetup = ShortcutsSetupService()
        let bgTasks = BGTaskCoordinator(repository: repository, persistence: persistence)
        let accountability = AccountabilityService(repository: repository, notifications: notifications)

        self.familyControls = familyControls
        self.shieldService = shieldService
        self.deviceActivity = deviceActivity
        self.healthKit = healthKit
        self.notifications = notifications
        self.deepLinkRouter = deepLinkRouter
        self.nfc = nfc
        self.location = location
        self.audioCoach = audioCoach
        self.haptics = haptics
        self.touchGrass = touchGrass
        self.rotateMotion = rotateMotion
        self.mirrorCamera = mirrorCamera
        self.backup = backup
        self.structured = structured
        self.lengo = lengo
        self.shortcutsSetup = shortcutsSetup
        self.bgTasks = bgTasks
        self.accountability = accountability

        wireCrossServiceHooks()
    }

    // MARK: - App Lifecycle Coordination

    public func bootstrap() {
        bgTasks.registerAllTasks()
        notifications.registerCategories()
        refreshAllBlockingAndSchedules()
        location.syncGeofences()
        isBootstrapped = true
    }

    public func handleAppDidBecomeActive() {
        familyControls.refreshAuthorizationStatus()
        refreshAllBlockingAndSchedules()
        Task {
            await healthKit.refreshTodayMindfulMinutes()
            if repository.phoneFreeMorningConfig.isEnabled {
                _ = await healthKit.detectLatestWakeUp()
            }
            if repository.stepCountBlockConfig.isEnabled {
                _ = await healthKit.syncStepCountGoalBlock()
            }
            shieldService.syncAllShields()
        }
    }

    public func handleAppDidEnterBackground() {
        _ = try? persistence.saveContextIfNeeded()
        bgTasks.scheduleDefaultBackgroundTasks()
    }

    public func refreshAllBlockingAndSchedules(at date: Date = Date()) {
        familyControls.refreshStrictBlockState(at: date)
        shieldService.syncAllShields(at: date)
        deviceActivity.syncAllSchedules()
    }

    // MARK: - Intervention & Target App Lifecycle

    public func evaluateInterventionEntry(forAppId appId: String, at date: Date = Date()) -> InterventionEntryDecision {
        let config = deepLinkRouter.resolveTargetApp(forAppId: appId)

        // 1. Hard blocking reasons take precedence over interventions
        if let blockingReason = repository.activeBlockingReason(forAppId: config.id, at: date) {
            return .showShield(blockingReason)
        }

        // 2. Structured unfinished task block
        if structured.shouldBlockDistractions(at: date) {
            return .showShield(.focusFilter(focusName: structured.activeUnfinishedTask(at: date)?.title ?? "Structured"))
        }

        // 3. Focus Filter allow-without-intervention bypass
        let activeFocusRules = repository.focusFilterRules.filter {
            $0.isActive && ($0.targetAppIds.isEmpty || $0.targetAppIds.contains(config.id))
        }
        if activeFocusRules.contains(where: { $0.behavior == .allowWithoutIntervention }) {
            return .proceedImmediately(reason: "Focus Filter allowWithoutIntervention")
        }

        // 4. Intervention Schedule bypass (if user defined schedules for this app and none are active right now)
        let matchingSchedules = repository.interventionSchedules.filter {
            $0.isEnabled && ($0.targetAppIds.isEmpty || $0.targetAppIds.contains(config.id))
        }
        if !matchingSchedules.isEmpty,
           !matchingSchedules.contains(where: { $0.isActive(at: date, forAppId: config.id) }) {
            return .proceedImmediately(reason: "Outside configured Intervention Schedule")
        }

        // 5. Intentional App Switching grace window
        if repository.isWithinIntentionalSwitchingWindow(forAppId: config.id, at: date) {
            return .proceedImmediately(reason: "Within Intentional App Switching window")
        }

        // 6. Delayed mode initial grace allowance
        if config.interventionMode == .delayed {
            deviceActivity.scheduleDelayedIntervention(forAppId: config.id, graceMinutes: config.delayedGraceMinutes)
            return .proceedImmediately(reason: "Delayed Intervention grace period started")
        }

        return .requireIntervention(config)
    }

    public func recordCompletedIntervention(
        forApp target: TargetAppConfig,
        didProceed: Bool,
        chosenDurationMinutes: Int?,
        intention: IntentionEntry?,
        startedAt: Date,
        endedAt: Date = Date()
    ) {
        let elapsedSeconds = max(1, endedAt.timeIntervalSince(startedAt))
        let estimatedSaved: TimeInterval = didProceed ? 0 : 180
        let plannedDurationSeconds = TimeInterval((chosenDurationMinutes ?? 0) * 60)

        repository.recordOpenAttempt(
            appId: target.id,
            didContinue: didProceed,
            durationSeconds: didProceed ? plannedDurationSeconds : 0,
            estimatedSecondsSaved: estimatedSaved,
            at: endedAt
        )

        if let intention {
            repository.saveIntention(intention)
            if didProceed {
                notifications.scheduleIntentionReminder(entry: intention)
            }
        }

        Task {
            _ = await healthKit.recordMindfulSession(startDate: startedAt, endDate: endedAt)
        }

        if didProceed {
            let reInterventionMinutes = chosenDurationMinutes ?? target.reInterventionIntervalMinutes
            if target.reInterventionEnabled || target.interventionMode == .alwaysAsk || target.interventionMode == .reIntervention {
                deviceActivity.scheduleReIntervention(forAppId: target.id, intervalMinutes: reInterventionMinutes)
                notifications.scheduleReInterventionAlert(
                    forAppId: target.id,
                    appName: target.displayName,
                    delaySeconds: TimeInterval(reInterventionMinutes * 60)
                )
            }

            notifications.scheduleDontGetLostNotifications(
                forAppId: target.id,
                appName: target.displayName,
                chosenDurationMinutes: chosenDurationMinutes
            )

            launchTargetAppIfPossible(target)
        } else {
            notifications.dismissDontGetLostNotifications(forAppId: target.id)
            _ = elapsedSeconds
        }
    }

    public func handleTargetAppClosed(appId: String, at date: Date = Date()) {
        repository.recordAppClosed(appId: appId, at: date)
        notifications.handleTargetAppClosed(appId: appId)
    }

    public func launchTargetAppIfPossible(_ target: TargetAppConfig) {
        if target.isWebsite,
           let host = target.websiteHost,
           let url = URL(string: "https://\(host)") {
            repository.grantTemporaryWebsiteAccess(forURL: url, seconds: TimeInterval(target.reInterventionIntervalMinutes * 60))
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            }
            return
        }

        if let rawScheme = target.urlScheme, !rawScheme.isEmpty {
            let normalized = rawScheme.contains("://") ? rawScheme : "\(rawScheme)://"
            if let url = URL(string: normalized), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            }
        }
    }

    // MARK: - Cross-Service Wiring

    private func wireCrossServiceHooks() {
        bgTasks.setTaskHook { [weak self] identifier in
            guard let self else { return }
            switch identifier {
            case BGTaskID.scheduleShieldActivation:
                self.shieldService.syncAllShields()
            case BGTaskID.sendAccountabilityMessage:
                _ = self.accountability.generateBuddyCheckInReport()
            default:
                break
            }
        }

        location.$triggeredInterventionLocation
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] locationRule in
                guard let self, let firstAppId = locationRule.targetAppIds.first else { return }
                self.deepLinkRouter.handle(.intervene(appId: firstAppId))
            }
            .store(in: &cancellables)
    }
}
