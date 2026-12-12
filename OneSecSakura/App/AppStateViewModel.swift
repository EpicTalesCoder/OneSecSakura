import Combine
import CoreData
import Foundation
import SharedKit
import SwiftUI
import UIKit

// MARK: - Top-Level Navigation & Routing Models

public enum MainTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview
    case block
    case customize
    case stats
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overview: return L10n.Tabs.overview
        case .block: return L10n.Tabs.block
        case .customize: return L10n.Tabs.customize
        case .stats: return L10n.Tabs.stats
        case .settings: return L10n.Tabs.settings
        }
    }

    public var systemImage: String {
        switch self {
        case .overview: return "sparkles.rectangle.stack"
        case .block: return "hand.raised.shield.fill"
        case .customize: return "slider.horizontal.3"
        case .stats: return "chart.bar.xaxis"
        case .settings: return "gearshape.fill"
        }
    }
}

public enum CustomizeSectionTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case interventions
    case journaling
    case healthyAlternatives
    case tips
    case safariExtension

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .interventions: return L10n.tr("customize.section.interventions", defaultValue: "Interventions")
        case .journaling: return L10n.tr("customize.section.journaling", defaultValue: "Journaling")
        case .healthyAlternatives: return L10n.tr("healthy.title", defaultValue: "Healthy Alternatives")
        case .tips: return L10n.Tabs.tips
        case .safariExtension: return L10n.tr("customize.section.safari", defaultValue: "Safari Web")
        }
    }

    public var systemImage: String {
        switch self {
        case .interventions: return "wind"
        case .journaling: return "book.pages.fill"
        case .healthyAlternatives: return "heart.circle.fill"
        case .tips: return "lightbulb.fill"
        case .safariExtension: return "safari.fill"
        }
    }
}

public struct InterventionLaunchRequest: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let targetApp: TargetAppConfig
    public let mode: InterventionMode
    public let forcedExercise: InterventionExerciseType?

    public init(
        id: UUID = UUID(),
        targetApp: TargetAppConfig,
        mode: InterventionMode? = nil,
        forcedExercise: InterventionExerciseType? = nil
    ) {
        self.id = id
        self.targetApp = targetApp
        self.mode = mode ?? targetApp.interventionMode
        self.forcedExercise = forcedExercise
    }
}

public struct CatalogAppTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let bundleIdentifier: String
    public let urlScheme: String
    public let category: TargetAppCategory
    public let systemIcon: String
    public let accentHex: String

    public static let popularCatalog: [CatalogAppTemplate] = [
        CatalogAppTemplate(id: "com.burbn.instagram", displayName: "Instagram", bundleIdentifier: "com.burbn.instagram", urlScheme: "instagram://", category: .socialMedia, systemIcon: "camera.aperture", accentHex: "#E1306C"),
        CatalogAppTemplate(id: "com.zhiliaoapp.musically", displayName: "TikTok", bundleIdentifier: "com.zhiliaoapp.musically", urlScheme: "tiktok://", category: .video, systemIcon: "music.note", accentHex: "#00F2EA"),
        CatalogAppTemplate(id: "com.google.ios.youtube", displayName: "YouTube", bundleIdentifier: "com.google.ios.youtube", urlScheme: "youtube://", category: .video, systemIcon: "play.rectangle.fill", accentHex: "#FF0000"),
        CatalogAppTemplate(id: "com.atebits.Tweetie2", displayName: "X (Twitter)", bundleIdentifier: "com.atebits.Tweetie2", urlScheme: "twitter://", category: .socialMedia, systemIcon: "bubble.left.and.text.bubble.right.fill", accentHex: "#1DA1F2"),
        CatalogAppTemplate(id: "com.reddit.Reddit", displayName: "Reddit", bundleIdentifier: "com.reddit.Reddit", urlScheme: "reddit://", category: .socialMedia, systemIcon: "text.bubble.fill", accentHex: "#FF4500"),
        CatalogAppTemplate(id: "com.facebook.Facebook", displayName: "Facebook", bundleIdentifier: "com.facebook.Facebook", urlScheme: "fb://", category: .socialMedia, systemIcon: "person.2.fill", accentHex: "#1877F2"),
        CatalogAppTemplate(id: "com.burbn.barcelona", displayName: "Threads", bundleIdentifier: "com.burbn.barcelona", urlScheme: "barcelona://", category: .socialMedia, systemIcon: "at", accentHex: "#111111"),
        CatalogAppTemplate(id: "com.toyopagroup.picaboo", displayName: "Snapchat", bundleIdentifier: "com.toyopagroup.picaboo", urlScheme: "snapchat://", category: .socialMedia, systemIcon: "bolt.circle.fill", accentHex: "#FFFC00"),
        CatalogAppTemplate(id: "tv.twitch", displayName: "Twitch", bundleIdentifier: "tv.twitch", urlScheme: "twitch://", category: .video, systemIcon: "tv.fill", accentHex: "#9146FF"),
        CatalogAppTemplate(id: "com.cardify.tinder", displayName: "Tinder", bundleIdentifier: "com.cardify.tinder", urlScheme: "tinder://", category: .dating, systemIcon: "flame.fill", accentHex: "#FE3C72")
    ]
}

// MARK: - AppStateViewModel

@MainActor
public final class AppStateViewModel: ObservableObject {
    public static let shared = AppStateViewModel()

    // MARK: Navigation & Modal Presentation
    @Published public var selectedTab: MainTab = .overview
    @Published public var customizeSection: CustomizeSectionTab = .interventions
    @Published public var activeIntervention: InterventionLaunchRequest?
    @Published public var isPaywallPresented: Bool = false
    @Published public var paywallHighlightFeature: ProFeature?
    @Published public var selectedBlockSessionID: UUID?
    @Published public var isMorningJournalSheetPresented: Bool = false
    @Published public var isLengoIntegrationSheetPresented: Bool = false
    @Published public var isGAADHighlightSheetPresented: Bool = false
    @Published public var isYearInReviewPresented: Bool = false
    @Published public var isTipsSheetPresented: Bool = false
    @Published public var isShowAutomationDiagnosticsInOverview: Bool = true
    @Published public var studyChallengeOptedIn: Bool = false
    @Published public var statusBannerMessage: String?

    // MARK: Core Persisted State
    @Published public var isOnboardingCompleted: Bool
    @Published public var targetApps: [TargetAppConfig] = []
    @Published public var blockSessions: [BlockSession] = []
    @Published public var recurringSchedules: [RecurringBlockSchedule] = []
    @Published public var phoneFreeMorning: PhoneFreeMorningConfig = PhoneFreeMorningConfig()
    @Published public var stepCountBlock: StepCountBlockConfig = StepCountBlockConfig()
    @Published public var locationBlocks: [LocationBlockConfig] = []
    @Published public var nfcBlocks: [NFCBlockConfig] = []
    @Published public var adultDetox: AdultDetoxConfig = AdultDetoxConfig()
    @Published public var muteNotificationsOfBlockedApps: Bool = false
    @Published public var safariRules: [SafariSiteRule] = []
    @Published public var interventionSchedules: [InterventionSchedule] = []
    @Published public var focusFilterRules: [FocusFilterRule] = []
    @Published public var boosterConfig: InterventionBoosterConfig = InterventionBoosterConfig()
    @Published public var cheatLock: CheatLockConfig = CheatLockConfig()
    @Published public var notificationConfig: NotificationConfig = NotificationConfig()
    @Published public var healthyAlternatives: [HealthyAlternativeItem] = []
    @Published public var intentions: [IntentionEntry] = []
    @Published public var statsSummary: StatsSummary = StatsSummary()
    @Published public var dailyMetrics: [DailyAttemptMetric] = []
    @Published public var selectedAppIcon: AppIconOption = .sakuraCatFocus
    @Published public var selectedLanguage: AppLanguage = .system
    @Published public var languageRefreshToken: UUID = UUID()

    // MARK: Theme & Accessibility Environment Preferences
    @AppStorage("sakura.darkInterface") public var darkInterface: Bool = false
    @AppStorage("sakura.useSystemAppearance") public var useSystemAppearance: Bool = true
    @AppStorage("sakura.sufficientContrast") public var sufficientContrast: Bool = false
    @AppStorage("sakura.reducedMotion") public var reducedMotion: Bool = false
    @AppStorage("sakura.openDyslexicFont") public var openDyslexicFont: Bool = false
    @AppStorage("sakura.accessibilityFontScale") public var accessibilityFontScale: Double = 1.0
    @AppStorage("sakura.studyChallengeOptedIn") private var persistedStudyOptIn: Bool = false
    @AppStorage("sakura.showAutomationDiagnostics") private var persistedDiagnosticsFlag: Bool = true

    // MARK: Integration Preferences
    @AppStorage("sakura.integration.lengo.enabled") public var lengoIntegrationEnabled: Bool = false
    @AppStorage("sakura.integration.lengo.language") public var lengoTargetLanguage: String = "Japanese"
    @AppStorage("sakura.integration.lengo.cardsCount") public var lengoRequiredFlashcards: Int = 5
    @AppStorage("sakura.integration.structured.enabled") public var structuredIntegrationEnabled: Bool = false
    @AppStorage("sakura.integration.stoic.enabled") public var stoicSyncEnabled: Bool = false
    @AppStorage("sakura.integration.reflective.enabled") public var reflectiveSyncEnabled: Bool = false

    private let repository: AppGroupRepository
    private var cancellables: Set<AnyCancellable> = []

    public init(repository: AppGroupRepository = .shared) {
        self.repository = repository
        self.isOnboardingCompleted = repository.isOnboardingCompleted
        self.selectedAppIcon = repository.selectedAppIcon
        self.selectedLanguage = L10n.currentLanguage
        self.studyChallengeOptedIn = UserDefaults.standard.bool(forKey: "sakura.studyChallengeOptedIn")
        self.isShowAutomationDiagnosticsInOverview = UserDefaults.standard.object(forKey: "sakura.showAutomationDiagnostics") as? Bool ?? true

        seedDefaultsIfNeeded()
        reloadAllState()
        observeCrossProcessNotifications()
    }

    // MARK: - Reloading

    public func reloadAllState() {
        targetApps = repository.targetAppConfigs()
        blockSessions = repository.allBlockSessions()
        recurringSchedules = repository.recurringBlockSchedules
        phoneFreeMorning = repository.phoneFreeMorningConfig
        stepCountBlock = repository.stepCountBlockConfig
        locationBlocks = repository.locationBlockConfigs
        nfcBlocks = repository.nfcBlockConfigs
        adultDetox = repository.adultDetoxConfig
        muteNotificationsOfBlockedApps = repository.muteNotificationsOfBlockedApps
        safariRules = repository.safariSiteRules()
        interventionSchedules = repository.interventionSchedules
        focusFilterRules = repository.focusFilterRules
        boosterConfig = repository.interventionBoosterConfig
        cheatLock = repository.cheatLockConfig
        notificationConfig = repository.notificationConfig
        healthyAlternatives = repository.healthyAlternatives()
        intentions = repository.recentIntentions(limit: 100)
        statsSummary = repository.statsSummary()
        dailyMetrics = repository.dailyMetrics(days: 30)
        selectedAppIcon = repository.selectedAppIcon
        isOnboardingCompleted = repository.isOnboardingCompleted
    }

    private func observeCrossProcessNotifications() {
        let names: [Notification.Name] = [
            CrossProcessNotification.sharedStateDidChange,
            CrossProcessNotification.blockSessionsDidChange,
            CrossProcessNotification.safariRulesDidChange,
            CrossProcessNotification.reInterventionTriggered,
            CrossProcessNotification.proEntitlementDidChange
        ]
        for name in names {
            NotificationCenter.default.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.reloadAllState()
                }
                .store(in: &cancellables)
        }
    }

    private func seedDefaultsIfNeeded() {
        if repository.healthyAlternatives().isEmpty {
            let defaults: [HealthyAlternativeItem] = [
                HealthyAlternativeItem(title: "Brew warm tea & breathe", subtitle: "5 min mindfulness break", emoji: "🍵", category: .activity, durationEstimateMinutes: 5, priority: 10),
                HealthyAlternativeItem(title: "Take a short walk outside", subtitle: "Fresh air reset", emoji: "🌿", category: .activity, durationEstimateMinutes: 10, priority: 9),
                HealthyAlternativeItem(title: "Write 3 lines in Morning Journal", subtitle: "Check in with your mood", emoji: "📓", category: .journaling, durationEstimateMinutes: 3, priority: 8),
                HealthyAlternativeItem(title: "Read saved articles", subtitle: "one sec Reading List", emoji: "📚", category: .readingList, durationEstimateMinutes: 8, priority: 7)
            ]
            repository.saveHealthyAlternatives(defaults)
        }
    }

    // MARK: - Active Blocking Banner Helpers

    public var bannerVisibleBlockSessions: [BlockSession] {
        let now = Date()
        return blockSessions.filter { session in
            session.status == .paused || session.isCurrentlyActive(at: now)
        }
    }

    public var hasAnyActiveSmartBlock: Bool {
        let now = Date()
        if phoneFreeMorning.isBlockingActive(at: now) { return true }
        if stepCountBlock.isBlockingActive { return true }
        if locationBlocks.contains(where: { $0.isBlockingActive }) { return true }
        if nfcBlocks.contains(where: { $0.isBlockActive }) { return true }
        return false
    }

    // MARK: - Target App CRUD & Metrics

    public func attemptsLast24h(for appId: String) -> Int {
        repository.openAttemptsLast24Hours(forAppId: appId)
    }

    public func timeSpentLast24h(for appId: String) -> TimeInterval {
        repository.timeSpentLast24Hours(forAppId: appId)
    }

    public func lastOpenedDate(for appId: String) -> Date? {
        repository.lastOpenedDate(forAppId: appId)
    }

    public func addTargetAppFromTemplate(_ template: CatalogAppTemplate) {
        if !StoreKitManager.shared.canAddTargetApp(currentCount: targetApps.count) &&
            !targetApps.contains(where: { $0.id == template.id }) {
            presentPaywall(for: .unlimitedApps)
            return
        }
        let config = TargetAppConfig(
            id: template.id,
            displayName: template.displayName,
            bundleIdentifier: template.bundleIdentifier,
            urlScheme: template.urlScheme,
            category: template.category
        )
        upsertTargetApp(config)
    }

    public func addCustomTargetApp(name: String, urlScheme: String, category: TargetAppCategory) {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { return }
        if !StoreKitManager.shared.canAddTargetApp(currentCount: targetApps.count) {
            presentPaywall(for: .unlimitedApps)
            return
        }
        var normalizedScheme = urlScheme.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normalizedScheme.isEmpty && !normalizedScheme.contains("://") {
            normalizedScheme += "://"
        }
        let id = "custom.\(cleanedName.lowercased().replacingOccurrences(of: " ", with: "-")).\(Int(Date().timeIntervalSince1970))"
        let config = TargetAppConfig(
            id: id,
            displayName: cleanedName,
            bundleIdentifier: nil,
            urlScheme: normalizedScheme.isEmpty ? nil : normalizedScheme,
            category: category
        )
        upsertTargetApp(config)
    }

    public func upsertTargetApp(_ config: TargetAppConfig) {
        repository.upsertTargetAppConfig(config)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func removeTargetApp(id: String) {
        repository.removeTargetAppConfig(id: id)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    // MARK: - Block Sessions & Smart Block Actions

    public func startManualBlock(
        name: String,
        durationSeconds: TimeInterval,
        scope: BlockScope,
        strictness: BlockStrictness,
        targetAppIds: [String],
        exemptAppIds: [String],
        blockedDomains: [String],
        muteNotifications: Bool
    ) {
        if strictness == .strict && !StoreKitManager.shared.isUnlocked(.strictBlocking) {
            presentPaywall(for: .strictBlocking)
            return
        }
        let now = Date()
        let session = BlockSession(
            name: name.isEmpty ? L10n.tr("block.kind.manual", defaultValue: "Manual Block") : name,
            kind: .manual,
            scope: scope,
            strictness: strictness,
            status: .active,
            durationSeconds: durationSeconds,
            startedAt: now,
            endsAt: now.addingTimeInterval(min(BlockSession.maxManualDurationSeconds, max(60, durationSeconds))),
            targetAppIds: targetAppIds,
            blockedDomains: blockedDomains,
            exemptAppIds: exemptAppIds,
            muteNotificationsOfBlockedApps: muteNotifications,
            displayTimerOnShield: true,
            liveActivityEnabled: true
        )
        repository.saveBlockSession(session)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func pauseBlockSession(id: UUID) {
        _ = repository.pauseBlockSession(id: id)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func resumeBlockSession(id: UUID) {
        _ = repository.resumeBlockSession(id: id)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func endBlockSession(id: UUID) {
        repository.endBlockSession(id: id)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func deleteBlockSession(id: UUID) {
        repository.deleteBlockSession(id: id)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func saveRecurringSchedules(_ schedules: [RecurringBlockSchedule]) {
        repository.recurringBlockSchedules = schedules
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func savePhoneFreeMorning(_ config: PhoneFreeMorningConfig) {
        repository.phoneFreeMorningConfig = config
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func saveStepCountBlock(_ config: StepCountBlockConfig) {
        repository.stepCountBlockConfig = config
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func saveLocationBlocks(_ configs: [LocationBlockConfig]) {
        repository.locationBlockConfigs = configs
        AppServicesContainer.shared.location.syncGeofences(with: configs)
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func saveNFCBlocks(_ configs: [NFCBlockConfig]) {
        repository.nfcBlockConfigs = configs
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func saveAdultDetox(_ config: AdultDetoxConfig) {
        repository.adultDetoxConfig = config
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func setMuteNotificationsOfBlockedApps(_ muted: Bool) {
        repository.muteNotificationsOfBlockedApps = muted
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    // MARK: - Safari, Boosters, Schedules, Focus, Healthy Alternatives & Settings

    public func upsertSafariRule(_ rule: SafariSiteRule) {
        repository.upsertSafariSiteRule(rule)
        reloadAllState()
    }

    public func removeSafariRule(id: UUID) {
        repository.removeSafariSiteRule(id: id)
        reloadAllState()
    }

    public func saveBoosterConfig(_ config: InterventionBoosterConfig) {
        repository.interventionBoosterConfig = config
        reloadAllState()
    }

    public func saveInterventionSchedules(_ schedules: [InterventionSchedule]) {
        repository.interventionSchedules = schedules
        reloadAllState()
    }

    public func saveFocusFilterRules(_ rules: [FocusFilterRule]) {
        repository.focusFilterRules = rules
        reloadAllState()
    }

    public func saveHealthyAlternatives(_ items: [HealthyAlternativeItem]) {
        repository.saveHealthyAlternatives(items)
        reloadAllState()
    }

    public func saveCheatLock(_ config: CheatLockConfig) {
        repository.cheatLockConfig = config
        reloadAllState()
    }

    public func saveNotificationConfig(_ config: NotificationConfig) {
        repository.notificationConfig = config
        reloadAllState()
    }

    public func setLanguage(_ language: AppLanguage) {
        L10n.currentLanguage = language
        selectedLanguage = language
        languageRefreshToken = UUID()
    }

    public func setStudyChallengeOptIn(_ optedIn: Bool) {
        studyChallengeOptedIn = optedIn
        persistedStudyOptIn = optedIn
    }

    public func setShowDiagnosticsInOverview(_ show: Bool) {
        isShowAutomationDiagnosticsInOverview = show
        persistedDiagnosticsFlag = show
    }

    public func completeOnboarding() {
        repository.isOnboardingCompleted = true
        isOnboardingCompleted = true
    }

    public func resetOnboarding() {
        repository.isOnboardingCompleted = false
        isOnboardingCompleted = false
    }

    // MARK: - App Icon Switching

    public func selectAppIcon(_ option: AppIconOption, completion: ((String?) -> Void)? = nil) {
        if option.isPro && !StoreKitManager.shared.isAppIconUnlocked(option) {
            presentPaywall(for: .alternateAppIcons)
            completion?(nil)
            return
        }
        repository.selectedAppIcon = option
        selectedAppIcon = option

        guard UIApplication.shared.supportsAlternateIcons else {
            completion?(nil)
            return
        }
        UIApplication.shared.setAlternateIconName(option.alternateIconName) { error in
            Task { @MainActor in
                completion?(error?.localizedDescription)
            }
        }
    }

    // MARK: - Intervention Launching & Deep Links

    public func launchIntervention(
        for targetApp: TargetAppConfig,
        mode: InterventionMode? = nil,
        forcedExercise: InterventionExerciseType? = nil
    ) {
        activeIntervention = InterventionLaunchRequest(
            targetApp: targetApp,
            mode: mode ?? targetApp.interventionMode,
            forcedExercise: forcedExercise
        )
    }

    public func launchTestIntervention(exercise: InterventionExerciseType? = nil) {
        let sample = targetApps.first ?? TargetAppConfig(
            id: CatalogAppTemplate.popularCatalog[0].id,
            displayName: CatalogAppTemplate.popularCatalog[0].displayName,
            bundleIdentifier: CatalogAppTemplate.popularCatalog[0].bundleIdentifier,
            urlScheme: CatalogAppTemplate.popularCatalog[0].urlScheme,
            category: .socialMedia
        )
        launchIntervention(for: sample, mode: .immediate, forcedExercise: exercise)
    }

    public func handleDeepLink(_ url: URL) {
        guard let route = DeepLinkRoute.parse(url) else { return }
        switch route {
        case .intervene(let appId), .shieldAction(let appId):
            let app = targetApps.first(where: { $0.id == appId || $0.bundleIdentifier == appId })
                ?? TargetAppConfig(id: appId, displayName: appId, bundleIdentifier: appId)
            launchIntervention(for: app)
        case .safariIntervene(let targetURL):
            let host = SafariSiteRule.normalizeHost(targetURL.host ?? targetURL.absoluteString)
            let siteApp = TargetAppConfig(
                id: host,
                displayName: host,
                category: .website,
                isWebsite: true,
                websiteHost: host
            )
            launchIntervention(for: siteApp)
        case .showBlockSession(let id):
            selectedTab = .block
            selectedBlockSessionID = id
        case .integrationsLengo:
            selectedTab = .customize
            customizeSection = .interventions
            isLengoIntegrationSheetPresented = true
        case .gaad2023:
            selectedTab = .settings
            isGAADHighlightSheetPresented = true
        case .addReadingList(let targetURL):
            addReadingListItem(url: targetURL)
            selectedTab = .customize
            customizeSection = .healthyAlternatives
        case .morningJournal:
            selectedTab = .customize
            customizeSection = .journaling
            isMorningJournalSheetPresented = true
        }
    }

    public func addReadingListItem(url: URL, title: String? = nil) {
        let context = PersistenceController.shared.viewContext
        let item = CDReadingListItem(context: context)
        item.title = title ?? (url.host ?? url.absoluteString)
        item.url = url
        item.addedDate = Date()
        item.readingDurationEstimate = 180
        try? PersistenceController.shared.saveContextIfNeeded(context)

        var alternatives = repository.healthyAlternatives()
        let entry = HealthyAlternativeItem(
            title: item.title ?? url.absoluteString,
            subtitle: url.host ?? "Reading List",
            emoji: "📖",
            category: .readingList,
            urlSchemeOrIdentifier: url.absoluteString,
            durationEstimateMinutes: 3
        )
        alternatives.insert(entry, at: 0)
        repository.saveHealthyAlternatives(alternatives)
        reloadAllState()
    }

    public func saveBlockAndRefreshServices() {
        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
        reloadAllState()
    }

    public func handleInterventionCompletion(
        _ outcome: InterventionOutcome,
        for targetApp: TargetAppConfig,
        startedAt: Date
    ) {
        AppServicesContainer.shared.recordCompletedIntervention(
            forApp: targetApp,
            didProceed: outcome.didProceed,
            chosenDurationMinutes: outcome.selectedDurationMinutes,
            intention: outcome.selectedIntention,
            startedAt: startedAt,
            endedAt: Date()
        )

        if let mood = outcome.moodAfter ?? outcome.moodBefore {
            let context = PersistenceController.shared.viewContext
            let entry = CDMoodEntry(context: context)
            entry.assignedDate = Date()
            entry.emoji = mood.defaultEmoji
            try? PersistenceController.shared.saveContextIfNeeded(context)
        }

        activeIntervention = nil
        reloadAllState()
    }

    public func presentPaywall(for feature: ProFeature? = nil) {
        paywallHighlightFeature = feature
        isPaywallPresented = true
    }

    // MARK: - Journal & CoreData Helpers

    public func saveJournalEntry(
        kind: String,
        prompts: [String],
        answers: [String],
        bodyText: String,
        emotions: [String]
    ) {
        let context = PersistenceController.shared.viewContext
        let entry = CDJournalEntry(context: context)
        entry.type = kind
        entry.prompts = prompts
        entry.textsForPrompts = answers
        entry.text = bodyText
        entry.selectedEmotions = emotions
        entry.creationDate = Date()
        entry.lastEditDate = Date()
        try? PersistenceController.shared.saveContextIfNeeded(context)

        repository.recentJournalDraft = JournalEntryDraft(
            kind: kind,
            prompts: prompts,
            answers: answers,
            bodyText: bodyText,
            selectedEmotions: emotions
        )
        reloadAllState()
    }

    public func fetchJournalEntries() -> [CDJournalEntry] {
        let request = CDJournalEntry.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return (try? PersistenceController.shared.viewContext.fetch(request)) ?? []
    }

    public func fetchReadingListItems() -> [CDReadingListItem] {
        let request = CDReadingListItem.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "addedDate", ascending: false)]
        return (try? PersistenceController.shared.viewContext.fetch(request)) ?? []
    }
}
