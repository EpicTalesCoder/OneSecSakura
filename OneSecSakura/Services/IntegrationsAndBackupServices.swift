import BackgroundTasks
import Combine
import CoreData
import CryptoKit
import Foundation
import SharedKit
import UIKit

// MARK: - 1. BGTaskCoordinator (All 12 BGTaskIDs)

@MainActor
public final class BGTaskCoordinator: ObservableObject {
    @Published public private(set) var isRegistered: Bool = false
    @Published public private(set) var lastExecutedTaskID: String?
    @Published public private(set) var lastExecutedAt: Date?

    private let repository: AppGroupRepository
    private let persistence: PersistenceController
    private var scheduledTaskHook: ((String) async -> Void)?

    public init(
        repository: AppGroupRepository = .shared,
        persistence: PersistenceController = .shared
    ) {
        self.repository = repository
        self.persistence = persistence
    }

    public func setTaskHook(_ hook: @escaping (String) async -> Void) {
        self.scheduledTaskHook = hook
    }

    public func registerAllTasks() {
        guard !isRegistered else { return }
        isRegistered = true

        let permitted = Set(
            Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        )

        for identifier in BGTaskID.allIdentifiers where permitted.contains(identifier) {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { [weak self] task in
                guard let self else {
                    task.setTaskCompleted(success: false)
                    return
                }
                Task { @MainActor in
                    await self.handle(task: task, identifier: identifier)
                }
            }
        }
    }

    public func scheduleDefaultBackgroundTasks() {
        let now = Date()
        scheduleAppRefresh(identifier: BGTaskID.scheduleShieldActivation, earliestBeginDate: now.addingTimeInterval(15 * 60))
        scheduleAppRefresh(identifier: BGTaskID.saveCachedAppOpenAttempts, earliestBeginDate: now.addingTimeInterval(30 * 60))
        scheduleProcessingTask(identifier: BGTaskID.generateStats, earliestBeginDate: now.addingTimeInterval(2 * 3600))
        scheduleProcessingTask(identifier: BGTaskID.detectAndMergeDuplicateIntentions, earliestBeginDate: now.addingTimeInterval(6 * 3600))
        scheduleProcessingTask(identifier: BGTaskID.detectAndMergeDuplicateAppSettings, earliestBeginDate: now.addingTimeInterval(6 * 3600))
    }

    public func scheduleAppRefresh(identifier: String, earliestBeginDate: Date? = nil) {
        guard BGTaskID.allIdentifiers.contains(identifier) else { return }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = earliestBeginDate
        try? BGTaskScheduler.shared.submit(request)
    }

    public func scheduleProcessingTask(
        identifier: String,
        earliestBeginDate: Date? = nil,
        requiresNetworkConnectivity: Bool = false,
        requiresExternalPower: Bool = false
    ) {
        guard BGTaskID.allIdentifiers.contains(identifier) else { return }
        let request = BGProcessingTaskRequest(identifier: identifier)
        request.earliestBeginDate = earliestBeginDate
        request.requiresNetworkConnectivity = requiresNetworkConnectivity
        request.requiresExternalPower = requiresExternalPower
        try? BGTaskScheduler.shared.submit(request)
    }

    public func executeTaskNow(identifier: String) async -> Bool {
        let success = await runWork(for: identifier)
        lastExecutedTaskID = identifier
        lastExecutedAt = Date()
        return success
    }

    private func handle(task: BGTask, identifier: String) async {
        var didComplete = false
        task.expirationHandler = {
            if !didComplete {
                task.setTaskCompleted(success: false)
            }
        }

        let success = await runWork(for: identifier)
        didComplete = true
        lastExecutedTaskID = identifier
        lastExecutedAt = Date()
        task.setTaskCompleted(success: success)
    }

    private func runWork(for identifier: String) async -> Bool {
        if let scheduledTaskHook {
            await scheduledTaskHook(identifier)
        }

        switch identifier {
        case BGTaskID.sendAccountabilityMessage:
            return true

        case BGTaskID.totalPreventionsSinceStart:
            _ = repository.statsSummary()
            return true

        case BGTaskID.scheduleShieldActivation:
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
            return true

        case BGTaskID.updateLightweightDataBaseController:
            _ = repository.targetAppConfigs()
            return true

        case BGTaskID.generateStats:
            await syncSummaryMetricsToCoreData()
            return true

        case BGTaskID.saveContext:
            return (try? persistence.saveContextIfNeeded()) ?? true

        case BGTaskID.saveCachedAppOpenAttempts:
            await syncSummaryMetricsToCoreData()
            return true

        case BGTaskID.viewContextDidSaveExternally:
            persistence.viewContext.refreshAllObjects()
            return true

        case BGTaskID.updateIntentionsToCoreData:
            await syncIntentionsToCoreData()
            return true

        case BGTaskID.detectAndMergeDuplicateIntentions:
            await deduplicateIntentions()
            return true

        case BGTaskID.detectAndMergeDuplicateAppSettings:
            await deduplicateAppSettings()
            return true

        case BGTaskID.startLoadingHelathyAlternatives:
            if repository.healthyAlternatives().isEmpty {
                repository.saveHealthyAlternatives(Self.defaultHealthyAlternatives())
            }
            return true

        default:
            return false
        }
    }

    private func syncSummaryMetricsToCoreData() async {
        let metrics = repository.dailyMetrics(days: 30)
        let context = persistence.newBackgroundContext()
        await context.perform {
            for metric in metrics {
                let request = CDAppOpenAttemptsSummary.fetchRequest()
                request.predicate = NSPredicate(
                    format: "appIdentifier == %@ AND startDate == %@",
                    metric.appId,
                    metric.date as NSDate
                )
                request.fetchLimit = 1
                let existing = (try? context.fetch(request))?.first
                let target = existing ?? CDAppOpenAttemptsSummary(context: context)
                target.appIdentifier = metric.appId
                target.startDate = metric.date
                target.endDate = Calendar.current.date(byAdding: .day, value: 1, to: metric.date)
                target.attemptCount = Int32(metric.openAttempts)
                target.continueToConsumeCount = Int32(metric.continuedCount)
                if target.originatingDevice == nil {
                    target.originatingDevice = UUID()
                }
            }
            try? context.save()
        }
    }

    private func syncIntentionsToCoreData() async {
        let intentions = repository.recentIntentions(limit: 100)
        let context = persistence.newBackgroundContext()
        await context.perform {
            for entry in intentions {
                let request = CDEmojiIntentionMatch.fetchRequest()
                request.predicate = NSPredicate(
                    format: "intentionString == %@ AND originatingAppIdentifier == %@",
                    entry.intentionText,
                    entry.originatingAppId
                )
                request.fetchLimit = 1
                if ((try? context.fetch(request)) ?? []).isEmpty {
                    let cd = CDEmojiIntentionMatch(context: context)
                    cd.intentionString = entry.intentionText
                    cd.assignedEmoji = entry.emoji
                    cd.originatingAppIdentifier = entry.originatingAppId
                }
            }
            try? context.save()
        }
    }

    private func deduplicateIntentions() async {
        let context = persistence.newBackgroundContext()
        await context.perform {
            let items = (try? context.fetch(CDEmojiIntentionMatch.fetchRequest())) ?? []
            var seen = Set<String>()
            for item in items {
                let key = "\(item.originatingAppIdentifier ?? "")|\(item.intentionString ?? "")"
                if !seen.insert(key).inserted {
                    context.delete(item)
                }
            }
            try? context.save()
        }
    }

    private func deduplicateAppSettings() async {
        let context = persistence.newBackgroundContext()
        await context.perform {
            let items = (try? context.fetch(CDAppSettings.fetchRequest())) ?? []
            var seen = Set<String>()
            for item in items {
                let key = item.appIdentifier ?? UUID().uuidString
                if !seen.insert(key).inserted {
                    context.delete(item)
                }
            }
            try? context.save()
        }
    }

    private static func defaultHealthyAlternatives() -> [HealthyAlternativeItem] {
        [
            HealthyAlternativeItem(title: "Drink a glass of water", emoji: "💧", category: .activity, durationEstimateMinutes: 2),
            HealthyAlternativeItem(title: "Take a 5-minute walk", emoji: "🚶", category: .activity, durationEstimateMinutes: 5),
            HealthyAlternativeItem(title: "Stretch & breathe", emoji: "🧘", category: .activity, durationEstimateMinutes: 3),
            HealthyAlternativeItem(title: "Write a quick journal note", emoji: "📓", category: .journaling, durationEstimateMinutes: 5)
        ]
    }
}

// MARK: - 2. ShortcutsSetupService

public struct ShortcutsWizardStep: Identifiable, Equatable, Sendable {
    public let id: Int
    public let title: String
    public let detail: String
    public let systemImage: String

    public init(id: Int, title: String, detail: String, systemImage: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
    }
}

@MainActor
public final class ShortcutsSetupService: ObservableObject {
    @Published public private(set) var lastOpenedURL: URL?

    public init() {}

    public var supportsOneStepIOS26Installer: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
    }

    public func oneStepAutomationURL(for target: TargetAppConfig) -> URL? {
        var components = URLComponents()
        components.scheme = URLScheme.ios26
        components.host = "shortcuts-setup"
        components.queryItems = [
            URLQueryItem(name: "appId", value: target.id),
            URLQueryItem(name: "appName", value: target.displayName),
            URLQueryItem(name: "mode", value: target.interventionMode.rawValue),
            URLQueryItem(name: "bundleId", value: target.bundleIdentifier ?? "")
        ]
        return components.url
    }

    public func shortcutsInstallURL(for target: TargetAppConfig) -> URL? {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "create-automation"
        components.queryItems = [
            URLQueryItem(name: "trigger", value: "app-open"),
            URLQueryItem(name: "bundleIdentifier", value: target.bundleIdentifier ?? target.id),
            URLQueryItem(name: "action", value: "OneSecIntent")
        ]
        return components.url
    }

    public func legacySetupSteps(
        for appName: String,
        includeCloseAutomation: Bool = true
    ) -> [ShortcutsWizardStep] {
        var steps: [ShortcutsWizardStep] = [
            ShortcutsWizardStep(
                id: 1,
                title: L10n.tr("shortcuts.step1.title", defaultValue: "Open Apple Shortcuts → Automation"),
                detail: L10n.tr("shortcuts.step1.detail", defaultValue: "Tap the Automation tab at the bottom, then tap '+' and select 'App'."),
                systemImage: "sparkles.rectangle.stack"
            ),
            ShortcutsWizardStep(
                id: 2,
                title: L10n.tr("shortcuts.step2.title", defaultValue: "Choose %@ & 'Is Opened'", appName),
                detail: L10n.tr("shortcuts.step2.detail", defaultValue: "Select 'Is Opened', choose 'Run Immediately', and turn off 'Notify When Run'."),
                systemImage: "app.badge.checkmark"
            ),
            ShortcutsWizardStep(
                id: 3,
                title: L10n.tr("shortcuts.step3.title", defaultValue: "Add '🅰️ Activate one sec'"),
                detail: L10n.tr("shortcuts.step3.detail", defaultValue: "Create a New Blank Automation and add the 'Activate one sec' action for %@.", appName),
                systemImage: "play.circle.fill"
            )
        ]

        if includeCloseAutomation {
            steps.append(
                ShortcutsWizardStep(
                    id: 4,
                    title: L10n.tr("shortcuts.step4.title", defaultValue: "Optional: '🅱️ Log app closing'"),
                    detail: L10n.tr("shortcuts.step4.detail", defaultValue: "Add a second automation when %@ 'Is Closed' to enable Intentional App Switching and auto-dismiss reminders.", appName),
                    systemImage: "arrow.left.arrow.right.circle"
                )
            )
        }
        return steps
    }

    public func openShortcutsApp() {
        guard let url = URL(string: "shortcuts://") else { return }
        open(url)
    }

    public func openShortcutsAutomations() {
        guard let url = URL(string: "shortcuts://automations") ?? URL(string: "shortcuts://") else { return }
        open(url)
    }

    public func runShortcut(named name: String) {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: name)]
        if let url = components.url {
            open(url)
        }
    }

    public func launchOneStepAutomation(for target: TargetAppConfig) {
        if let url = shortcutsInstallURL(for: target) {
            open(url)
        } else {
            openShortcutsAutomations()
        }
    }

    public func openScreenTimeLockShortcutSetup() {
        // Legacy iOS <= 26.3 Cheat Lock Layer 5 workaround
        if let url = URL(string: "https://tutorials.one-sec.app/cheat-lock-screen-time") {
            open(url)
        }
    }

    private func open(_ url: URL) {
        lastOpenedURL = url
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 3. CloudBackupService

public struct CoreDataBackupSnapshot: Codable, Sendable {
    public struct JournalSnapshot: Codable, Sendable {
        public var kind: String?
        public var text: String?
        public var prompts: [String]?
        public var textsForPrompts: [String]?
        public var selectedEmotions: [String]?
        public var creationDate: Date?
        public var lastEditDate: Date?
    }

    public struct MoodSnapshot: Codable, Sendable {
        public var assignedDate: Date?
        public var emoji: String?
    }

    public struct ReadingListSnapshot: Codable, Sendable {
        public var title: String?
        public var urlString: String?
        public var addedDate: Date?
        public var readDate: Date?
        public var readingDurationEstimate: Double
    }

    public var journals: [JournalSnapshot]
    public var moods: [MoodSnapshot]
    public var readingList: [ReadingListSnapshot]

    public init(
        journals: [JournalSnapshot] = [],
        moods: [MoodSnapshot] = [],
        readingList: [ReadingListSnapshot] = []
    ) {
        self.journals = journals
        self.moods = moods
        self.readingList = readingList
    }
}

public struct OneSecBackupArchive: Codable, Sendable {
    public var schemaVersion: Int
    public var exportedAt: Date
    public var targetAppConfigs: [TargetAppConfig]
    public var blockSessions: [BlockSession]
    public var recurringBlockSchedules: [RecurringBlockSchedule]
    public var phoneFreeMorningConfig: PhoneFreeMorningConfig
    public var stepCountBlockConfig: StepCountBlockConfig
    public var locationBlockConfigs: [LocationBlockConfig]
    public var nfcBlockConfigs: [NFCBlockConfig]
    public var adultDetoxConfig: AdultDetoxConfig
    public var focusFilterRules: [FocusFilterRule]
    public var interventionSchedules: [InterventionSchedule]
    public var interventionBoosterConfig: InterventionBoosterConfig
    public var safariSiteRules: [SafariSiteRule]
    public var intentions: [IntentionEntry]
    public var healthyAlternatives: [HealthyAlternativeItem]
    public var cheatLockConfig: CheatLockConfig
    public var notificationConfig: NotificationConfig
    public var selectedAppIcon: AppIconOption
    public var dailyMetrics: [DailyAttemptMetric]
    public var coreData: CoreDataBackupSnapshot
}

public struct YearInReviewReport: Codable, Equatable, Sendable {
    public var year: Int
    public var totalOpenAttempts: Int
    public var totalPrevented: Int
    public var preventionRate: Double
    public var estimatedHoursSaved: Double
    public var totalMindfulMinutes: Double
    public var topTargetedAppId: String?
    public var topIntentionEmoji: String?
    public var longestStreakDays: Int
    public var polaroidHighlights: [String]
    public var generatedAt: Date
}

@MainActor
public final class CloudBackupService: ObservableObject {
    @Published public private(set) var lastExportedAt: Date?
    @Published public private(set) var lastImportedAt: Date?
    @Published public private(set) var lastErrorMessage: String?

    private static let compressedMagic = Data("1SECZ".utf8)

    private let repository: AppGroupRepository
    private let persistence: PersistenceController

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    public init(
        repository: AppGroupRepository = .shared,
        persistence: PersistenceController = .shared
    ) {
        self.repository = repository
        self.persistence = persistence
    }

    public func buildBackupArchive() async -> OneSecBackupArchive {
        let coreDataSnapshot = await exportCoreDataSnapshot()
        return OneSecBackupArchive(
            schemaVersion: 1,
            exportedAt: Date(),
            targetAppConfigs: repository.targetAppConfigs(),
            blockSessions: repository.allBlockSessions(),
            recurringBlockSchedules: repository.recurringBlockSchedules,
            phoneFreeMorningConfig: repository.phoneFreeMorningConfig,
            stepCountBlockConfig: repository.stepCountBlockConfig,
            locationBlockConfigs: repository.locationBlockConfigs,
            nfcBlockConfigs: repository.nfcBlockConfigs,
            adultDetoxConfig: repository.adultDetoxConfig,
            focusFilterRules: repository.focusFilterRules,
            interventionSchedules: repository.interventionSchedules,
            interventionBoosterConfig: repository.interventionBoosterConfig,
            safariSiteRules: repository.safariSiteRules(),
            intentions: repository.recentIntentions(limit: 250),
            healthyAlternatives: repository.healthyAlternatives(),
            cheatLockConfig: repository.cheatLockConfig,
            notificationConfig: repository.notificationConfig,
            selectedAppIcon: repository.selectedAppIcon,
            dailyMetrics: repository.dailyMetrics(days: 365),
            coreData: coreDataSnapshot
        )
    }

    public func exportBackupData(compressed: Bool = true) async throws -> Data {
        lastErrorMessage = nil
        let archive = await buildBackupArchive()
        let jsonData = try encoder.encode(archive)
        lastExportedAt = Date()

        if compressed,
           let compressedBody = try? (jsonData as NSData).compressed(using: .zlib) as Data {
            var payload = Self.compressedMagic
            payload.append(compressedBody)
            return payload
        }
        return jsonData
    }

    @discardableResult
    public func importBackupData(_ rawData: Data) async throws -> OneSecBackupArchive {
        lastErrorMessage = nil
        let jsonData: Data
        if rawData.starts(with: Self.compressedMagic) {
            let body = rawData.dropFirst(Self.compressedMagic.count)
            jsonData = try (Data(body) as NSData).decompressed(using: .zlib) as Data
        } else {
            jsonData = rawData
        }

        let archive = try decoder.decode(OneSecBackupArchive.self, from: jsonData)

        for config in archive.targetAppConfigs {
            repository.upsertTargetAppConfig(config)
        }
        for session in archive.blockSessions {
            repository.saveBlockSession(session)
        }
        repository.recurringBlockSchedules = archive.recurringBlockSchedules
        repository.phoneFreeMorningConfig = archive.phoneFreeMorningConfig
        repository.stepCountBlockConfig = archive.stepCountBlockConfig
        repository.locationBlockConfigs = archive.locationBlockConfigs
        repository.nfcBlockConfigs = archive.nfcBlockConfigs
        repository.adultDetoxConfig = archive.adultDetoxConfig
        repository.focusFilterRules = archive.focusFilterRules
        repository.interventionSchedules = archive.interventionSchedules
        repository.interventionBoosterConfig = archive.interventionBoosterConfig
        for rule in archive.safariSiteRules {
            repository.upsertSafariSiteRule(rule)
        }
        for intention in archive.intentions.reversed() {
            repository.saveIntention(intention)
        }
        repository.saveHealthyAlternatives(archive.healthyAlternatives)
        repository.cheatLockConfig = archive.cheatLockConfig
        repository.notificationConfig = archive.notificationConfig
        repository.selectedAppIcon = archive.selectedAppIcon

        await restoreCoreDataSnapshot(archive.coreData)
        lastImportedAt = Date()
        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
        return archive
    }

    public func exportYearInReview(year: Int = Calendar.current.component(.year, from: Date())) -> YearInReviewReport {
        let calendar = Calendar.current
        let metrics = repository.dailyMetrics(days: 400).filter {
            calendar.component(.year, from: $0.date) == year
        }
        let summary = repository.statsSummary()

        let attempts = metrics.isEmpty ? summary.totalOpenAttempts : metrics.reduce(0) { $0 + $1.openAttempts }
        let prevented = metrics.isEmpty ? summary.totalPrevented : metrics.reduce(0) { $0 + $1.preventedCount }
        let savedSeconds = metrics.isEmpty ? summary.estimatedTimeSavedSeconds : metrics.reduce(0.0) { $0 + $1.estimatedTimeSavedSeconds }
        let mindfulMinutes = metrics.reduce(0.0) { $0 + $1.mindfulMinutes }
        let rate = attempts > 0 ? Double(prevented) / Double(attempts) : summary.preventionRate

        let groupedApps = Dictionary(grouping: metrics, by: \.appId)
        let topApp = groupedApps.max { lhs, rhs in
            lhs.value.reduce(0) { $0 + $1.openAttempts } < rhs.value.reduce(0) { $0 + $1.openAttempts }
        }?.key

        let intentions = repository.recentIntentions(limit: 250)
        let topEmoji = Dictionary(grouping: intentions, by: \.emoji)
            .max { $0.value.count < $1.value.count }?.key

        let hoursSaved = savedSeconds / 3600.0
        let highlights = [
            "Prevented \(prevented) impulsive opens in \(year)",
            String(format: "Reclaimed %.1f hours of intentional time", hoursSaved),
            "Longest mindful streak: \(summary.longestStreakDays) days"
        ]

        return YearInReviewReport(
            year: year,
            totalOpenAttempts: attempts,
            totalPrevented: prevented,
            preventionRate: rate,
            estimatedHoursSaved: hoursSaved,
            totalMindfulMinutes: mindfulMinutes,
            topTargetedAppId: topApp,
            topIntentionEmoji: topEmoji,
            longestStreakDays: summary.longestStreakDays,
            polaroidHighlights: highlights,
            generatedAt: Date()
        )
    }

    public func exportYearInReviewJSON(year: Int = Calendar.current.component(.year, from: Date())) -> Data? {
        try? encoder.encode(exportYearInReview(year: year))
    }

    // MARK: - CoreData Snapshot Helpers

    private func exportCoreDataSnapshot() async -> CoreDataBackupSnapshot {
        let context = persistence.newBackgroundContext()
        return await context.perform {
            let journals = ((try? context.fetch(CDJournalEntry.fetchRequest())) ?? []).map { entry in
                CoreDataBackupSnapshot.JournalSnapshot(
                    kind: entry.type,
                    text: entry.text,
                    prompts: entry.prompts,
                    textsForPrompts: entry.textsForPrompts,
                    selectedEmotions: entry.selectedEmotions,
                    creationDate: entry.creationDate,
                    lastEditDate: entry.lastEditDate
                )
            }
            let moods = ((try? context.fetch(CDMoodEntry.fetchRequest())) ?? []).map { mood in
                CoreDataBackupSnapshot.MoodSnapshot(assignedDate: mood.assignedDate, emoji: mood.emoji)
            }
            let reading = ((try? context.fetch(CDReadingListItem.fetchRequest())) ?? []).map { item in
                CoreDataBackupSnapshot.ReadingListSnapshot(
                    title: item.title,
                    urlString: item.url?.absoluteString,
                    addedDate: item.addedDate,
                    readDate: item.readDate,
                    readingDurationEstimate: item.readingDurationEstimate
                )
            }
            return CoreDataBackupSnapshot(journals: journals, moods: moods, readingList: reading)
        }
    }

    private func restoreCoreDataSnapshot(_ snapshot: CoreDataBackupSnapshot) async {
        let context = persistence.newBackgroundContext()
        await context.perform {
            for j in snapshot.journals {
                let cd = CDJournalEntry(context: context)
                cd.type = j.kind
                cd.text = j.text
                cd.prompts = j.prompts
                cd.textsForPrompts = j.textsForPrompts
                cd.selectedEmotions = j.selectedEmotions
                cd.creationDate = j.creationDate
                cd.lastEditDate = j.lastEditDate
            }
            for m in snapshot.moods {
                let cd = CDMoodEntry(context: context)
                cd.assignedDate = m.assignedDate
                cd.emoji = m.emoji
            }
            for r in snapshot.readingList {
                let cd = CDReadingListItem(context: context)
                cd.title = r.title
                cd.url = r.urlString.flatMap(URL.init(string:))
                cd.addedDate = r.addedDate
                cd.readDate = r.readDate
                cd.readingDurationEstimate = r.readingDurationEstimate
            }
            try? context.save()
        }
    }
}

// MARK: - 4. LENGOService (25+ Languages Flashcard Vocab Challenges)

public enum LengoLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case vietnamese = "vi"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case japanese = "ja"
    case korean = "ko"
    case chineseMandarin = "zh"
    case italian = "it"
    case portuguese = "pt"
    case dutch = "nl"
    case polish = "pl"
    case russian = "ru"
    case arabic = "ar"
    case turkish = "tr"
    case hindi = "hi"
    case indonesian = "id"
    case thai = "th"
    case swedish = "sv"
    case norwegian = "no"
    case danish = "da"
    case finnish = "fi"
    case greek = "el"
    case czech = "cs"
    case ukrainian = "uk"
    case hebrew = "he"
    case english = "en"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .vietnamese: return "Vietnamese (Tiếng Việt)"
        case .spanish: return "Spanish (Español)"
        case .french: return "French (Français)"
        case .german: return "German (Deutsch)"
        case .japanese: return "Japanese (日本語)"
        case .korean: return "Korean (한국어)"
        case .chineseMandarin: return "Mandarin (中文)"
        case .italian: return "Italian (Italiano)"
        case .portuguese: return "Portuguese (Português)"
        case .dutch: return "Dutch (Nederlands)"
        case .polish: return "Polish (Polski)"
        case .russian: return "Russian (Русский)"
        case .arabic: return "Arabic (العربية)"
        case .turkish: return "Turkish (Türkçe)"
        case .hindi: return "Hindi (हिन्दी)"
        case .indonesian: return "Indonesian (Bahasa Indonesia)"
        case .thai: return "Thai (ไทย)"
        case .swedish: return "Swedish (Svenska)"
        case .norwegian: return "Norwegian (Norsk)"
        case .danish: return "Danish (Dansk)"
        case .finnish: return "Finnish (Suomi)"
        case .greek: return "Greek (Ελληνικά)"
        case .czech: return "Czech (Čeština)"
        case .ukrainian: return "Ukrainian (Українська)"
        case .hebrew: return "Hebrew (עברית)"
        case .english: return "English"
        }
    }

    public var flagEmoji: String {
        switch self {
        case .vietnamese: return "🇻🇳"
        case .spanish: return "🇪🇸"
        case .french: return "🇫🇷"
        case .german: return "🇩🇪"
        case .japanese: return "🇯🇵"
        case .korean: return "🇰🇷"
        case .chineseMandarin: return "🇨🇳"
        case .italian: return "🇮🇹"
        case .portuguese: return "🇵🇹"
        case .dutch: return "🇳🇱"
        case .polish: return "🇵🇱"
        case .russian: return "🇷🇺"
        case .arabic: return "🇸🇦"
        case .turkish: return "🇹🇷"
        case .hindi: return "🇮🇳"
        case .indonesian: return "🇮🇩"
        case .thai: return "🇹🇭"
        case .swedish: return "🇸🇪"
        case .norwegian: return "🇳🇴"
        case .danish: return "🇩🇰"
        case .finnish: return "🇫🇮"
        case .greek: return "🇬🇷"
        case .czech: return "🇨🇿"
        case .ukrainian: return "🇺🇦"
        case .hebrew: return "🇮🇱"
        case .english: return "🇬🇧"
        }
    }
}

public struct LengoFlashcard: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let language: LengoLanguage
    public let promptWord: String
    public let pronunciation: String?
    public let correctMeaning: String
    public let choices: [String]

    public init(
        id: UUID = UUID(),
        language: LengoLanguage,
        promptWord: String,
        pronunciation: String? = nil,
        correctMeaning: String,
        choices: [String]
    ) {
        self.id = id
        self.language = language
        self.promptWord = promptWord
        self.pronunciation = pronunciation
        self.correctMeaning = correctMeaning
        self.choices = choices
    }
}

@MainActor
public final class LENGOService: ObservableObject {
    @Published public var selectedLanguage: LengoLanguage {
        didSet {
            store.set(selectedLanguage.rawValue, forKey: Self.selectedLanguageKey)
        }
    }
    @Published public var requiredCardsPerIntervention: Int {
        didSet {
            store.set(max(1, requiredCardsPerIntervention), forKey: Self.cardsCountKey)
        }
    }
    @Published public private(set) var totalCardsCompleted: Int = 0
    @Published public private(set) var isReturnFromLengoPending: Bool = false

    private let store: SharedStore
    private static let selectedLanguageKey = "lengo.selectedLanguage"
    private static let cardsCountKey = "lengo.cardsCount"
    private static let totalCompletedKey = "lengo.totalCompleted"

    public init(store: SharedStore = .primary) {
        self.store = store
        if let raw = store.string(forKey: Self.selectedLanguageKey),
           let lang = LengoLanguage(rawValue: raw) {
            self.selectedLanguage = lang
        } else {
            self.selectedLanguage = .japanese
        }
        self.requiredCardsPerIntervention = max(1, store.integer(forKey: Self.cardsCountKey, default: 3))
        self.totalCardsCompleted = store.integer(forKey: Self.totalCompletedKey, default: 0)
    }

    public func generateChallenge(language: LengoLanguage? = nil, count: Int? = nil) -> [LengoFlashcard] {
        let lang = language ?? selectedLanguage
        let targetCount = max(1, count ?? requiredCardsPerIntervention)
        let bank = Self.vocabBank[lang] ?? Self.fallbackCards(for: lang)
        var result: [LengoFlashcard] = []
        while result.count < targetCount {
            let shuffled = bank.shuffled()
            for item in shuffled {
                result.append(item)
                if result.count == targetCount { break }
            }
        }
        return result
    }

    public func markCardCompleted() {
        totalCardsCompleted += 1
        store.set(totalCardsCompleted, forKey: Self.totalCompletedKey)
    }

    public func openLENGOApp() {
        isReturnFromLengoPending = true
        if let url = URL(string: "lengo://") {
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            }
        }
    }

    public func handleLengoDeepLinkReturn() {
        isReturnFromLengoPending = false
        markCardCompleted()
    }

    private static func fallbackCards(for language: LengoLanguage) -> [LengoFlashcard] {
        let pairs: [(String, String, String?)] = [
            ("Focus", "Attention / Concentration", nil),
            ("Peace", "Calmness / Stillness", nil),
            ("Breathe", "Inhale & exhale mindfully", nil),
            ("Cherry Blossom", "Sakura flower", nil),
            ("Present", "Here and now", nil)
        ]
        let meanings = pairs.map(\.1)
        return pairs.map { word, meaning, pron in
            let distractors = meanings.filter { $0 != meaning }.shuffled().prefix(2)
            return LengoFlashcard(
                language: language,
                promptWord: "[\(language.rawValue.uppercased())] \(word)",
                pronunciation: pron,
                correctMeaning: meaning,
                choices: ([meaning] + distractors).shuffled()
            )
        }
    }

    private static let vocabBank: [LengoLanguage: [LengoFlashcard]] = [
        .vietnamese: [
            LengoFlashcard(language: .vietnamese, promptWord: "Tập trung", pronunciation: "tuhp troong", correctMeaning: "Focus", choices: ["Focus", "Sleep", "Hurry"]),
            LengoFlashcard(language: .vietnamese, promptWord: "Bình yên", pronunciation: "binh yen", correctMeaning: "Peaceful", choices: ["Peaceful", "Noisy", "Crowded"]),
            LengoFlashcard(language: .vietnamese, promptWord: "Hít thở", pronunciation: "heet thuh", correctMeaning: "Breathe", choices: ["Breathe", "Run", "Scroll"]),
            LengoFlashcard(language: .vietnamese, promptWord: "Hoa anh đào", pronunciation: "hwa ahn dao", correctMeaning: "Cherry blossom", choices: ["Cherry blossom", "Pine tree", "Ocean"])
        ],
        .japanese: [
            LengoFlashcard(language: .japanese, promptWord: "桜 (さくら)", pronunciation: "sakura", correctMeaning: "Cherry blossom", choices: ["Cherry blossom", "Mountain", "Rain"]),
            LengoFlashcard(language: .japanese, promptWord: "集中 (しゅうちゅう)", pronunciation: "shūchū", correctMeaning: "Concentration", choices: ["Concentration", "Distraction", "Midnight"]),
            LengoFlashcard(language: .japanese, promptWord: "深呼吸 (しんこきゅう)", pronunciation: "shinkokyū", correctMeaning: "Deep breath", choices: ["Deep breath", "Quick snack", "Traffic"]),
            LengoFlashcard(language: .japanese, promptWord: "今 (いま)", pronunciation: "ima", correctMeaning: "Now", choices: ["Now", "Yesterday", "Never"])
        ],
        .spanish: [
            LengoFlashcard(language: .spanish, promptWord: "Respirar", pronunciation: "res-pee-rar", correctMeaning: "To breathe", choices: ["To breathe", "To forget", "To rush"]),
            LengoFlashcard(language: .spanish, promptWord: "Enfoque", pronunciation: "en-fo-keh", correctMeaning: "Focus", choices: ["Focus", "Noise", "Delay"]),
            LengoFlashcard(language: .spanish, promptWord: "Calma", pronunciation: "kal-mah", correctMeaning: "Calm", choices: ["Calm", "Storm", "Crowded"])
        ],
        .french: [
            LengoFlashcard(language: .french, promptWord: "Respirer", pronunciation: "res-pee-ray", correctMeaning: "To breathe", choices: ["To breathe", "To scroll", "To hurry"]),
            LengoFlashcard(language: .french, promptWord: "Attention", pronunciation: "ah-tahn-syohn", correctMeaning: "Mindful attention", choices: ["Mindful attention", "Boredom", "Alarm"]),
            LengoFlashcard(language: .french, promptWord: "Sérénité", pronunciation: "say-ray-nee-tay", correctMeaning: "Serenity", choices: ["Serenity", "Chaos", "Habit"])
        ],
        .german: [
            LengoFlashcard(language: .german, promptWord: "Achtsamkeit", pronunciation: "akht-zam-kait", correctMeaning: "Mindfulness", choices: ["Mindfulness", "Screen time", "Traffic"]),
            LengoFlashcard(language: .german, promptWord: "Durchatmen", pronunciation: "doorkh-at-men", correctMeaning: "Take a deep breath", choices: ["Take a deep breath", "Open quickly", "Skip"]),
            LengoFlashcard(language: .german, promptWord: "Ruhe", pronunciation: "roo-eh", correctMeaning: "Quiet / Calm", choices: ["Quiet / Calm", "Panic", "Volume"])
        ],
        .korean: [
            LengoFlashcard(language: .korean, promptWord: "집중", pronunciation: "jip-jung", correctMeaning: "Focus", choices: ["Focus", "Sleep", "Phone"]),
            LengoFlashcard(language: .korean, promptWord: "호흡", pronunciation: "ho-heup", correctMeaning: "Breathing", choices: ["Breathing", "Walking", "Writing"]),
            LengoFlashcard(language: .korean, promptWord: "평온", pronunciation: "pyeong-on", correctMeaning: "Tranquility", choices: ["Tranquility", "Rush", "Noise"])
        ]
    ]
}

// MARK: - 5. StructuredSyncService

public struct StructuredTaskItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var emoji: String
    public var startsAt: Date
    public var endsAt: Date
    public var isCompleted: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        emoji: String = "✅",
        startsAt: Date = Date(),
        endsAt: Date = Date().addingTimeInterval(3600),
        isCompleted: Bool = false
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.isCompleted = isCompleted
    }

    public func isCurrentlyOngoing(at date: Date = Date()) -> Bool {
        !isCompleted && date >= startsAt && date < endsAt
    }
}

@MainActor
public final class StructuredSyncService: ObservableObject {
    @Published public var blockAppsDuringTasksUntilCompletion: Bool {
        didSet {
            store.set(blockAppsDuringTasksUntilCompletion, forKey: SharedDefaultsKey.blockAppsDuringTasksUntilCompletion)
            NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
        }
    }
    @Published public private(set) var tasks: [StructuredTaskItem] = []

    private let store: SharedStore
    private static let tasksKey = "structured.syncedTasks"

    public init(store: SharedStore = .primary) {
        self.store = store
        self.blockAppsDuringTasksUntilCompletion = store.bool(
            forKey: SharedDefaultsKey.blockAppsDuringTasksUntilCompletion,
            default: false
        )
        self.tasks = store.codable([StructuredTaskItem].self, forKey: Self.tasksKey) ?? []
    }

    public func activeUnfinishedTask(at date: Date = Date()) -> StructuredTaskItem? {
        tasks.first { $0.isCurrentlyOngoing(at: date) }
    }

    public func shouldBlockDistractions(at date: Date = Date()) -> Bool {
        blockAppsDuringTasksUntilCompletion && activeUnfinishedTask(at: date) != nil
    }

    public func upcomingTasksWithinFiveHours(from date: Date = Date()) -> [StructuredTaskItem] {
        let horizon = date.addingTimeInterval(5 * 3600)
        return tasks
            .filter { !$0.isCompleted && $0.endsAt > date && $0.startsAt <= horizon }
            .sorted { $0.startsAt < $1.startsAt }
    }

    public func upsertTask(_ task: StructuredTaskItem) {
        if let idx = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[idx] = task
        } else {
            tasks.append(task)
        }
        persist()
    }

    public func markTaskCompleted(id: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[idx].isCompleted = true
        store.set(true, forKey: SharedDefaultsKey.dismissedByStructuredIntervention)
        persist()
    }

    public func removeTask(id: UUID) {
        tasks.removeAll { $0.id == id }
        persist()
    }

    public func openStructuredApp() {
        let candidates = ["structured://", "structured.beta://"]
        for scheme in candidates {
            if let url = URL(string: scheme), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
        }
    }

    private func persist() {
        store.setCodable(tasks, forKey: Self.tasksKey)
    }
}

// MARK: - 6. AccountabilityService

public enum ResearchStudyID: String, Codable, CaseIterable, Identifiable, Sendable {
    case stanford = "stanford_attention_2026"
    case nhs = "nhs_digital_wellbeing"
    case barcelona = "barcelona_mindful_habit"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .stanford: return "Stanford Digital Wellbeing Study"
        case .nhs: return "NHS Mindful Screen Time Challenge"
        case .barcelona: return "University of Barcelona Attention Study"
        }
    }
}

public struct AnonymizedStudyPayload: Codable, Equatable, Sendable {
    public var studyId: String
    public var anonymousParticipantHash: String
    public var generatedAt: Date
    public var totalAttempts: Int
    public var totalPrevented: Int
    public var preventionRate: Double
    public var currentStreakDays: Int
    public var appBreakdownHashed: [String: Int]
}

public enum EmergencyBypassResult: Equatable, Sendable {
    case granted(cooldownMinutes: Int)
    case cooldownActive(remainingMinutes: Int)
    case disabled
}

@MainActor
public final class AccountabilityService: ObservableObject {
    @Published public private(set) var enrolledStudy: ResearchStudyID?
    @Published public private(set) var lastBuddyReportText: String?
    @Published public private(set) var lastBypassAt: Date?

    private let repository: AppGroupRepository
    private let store: SharedStore
    private let notifications: NotificationScheduler

    private static let saltKey = "research.anonymousSalt"

    public init(
        repository: AppGroupRepository = .shared,
        store: SharedStore = .primary,
        notifications: NotificationScheduler
    ) {
        self.repository = repository
        self.store = store
        self.notifications = notifications
        if let raw = store.string(forKey: SharedDefaultsKey.activeStudy),
           let study = ResearchStudyID(rawValue: raw) {
            self.enrolledStudy = study
        }
        self.lastBypassAt = repository.cheatLockConfig.lastEmergencyBypassAt
    }

    // MARK: - Accountability Buddy & Emergency Bypass

    public func generateBuddyCheckInReport() -> String {
        let summary = repository.statsSummary()
        let config = repository.cheatLockConfig
        let buddyName = config.accountabilityBuddyName ?? "Accountability Buddy"
        let percent = Int((summary.preventionRate * 100).rounded())
        let hoursSaved = summary.estimatedTimeSavedSeconds / 3600.0
        let report = """
        Hi \(buddyName), here is my one sec × Mèo Sakura focus check-in:
        • Prevented opens: \(summary.totalPrevented) / \(summary.totalOpenAttempts) (\(percent)%)
        • Estimated time saved: \(String(format: "%.1f", hoursSaved))h
        • Current streak: \(summary.currentStreakDays) days
        • Cheat Lock layers active: \(config.enabledLayerCount)/5
        """
        lastBuddyReportText = report
        return report
    }

    public func notifyBuddyIfConfigured(eventDescription: String) {
        let config = repository.cheatLockConfig
        guard config.accountabilityAutoNotifyOnDisable,
              let buddyName = config.accountabilityBuddyName,
              !buddyName.isEmpty else {
            return
        }
        lastBuddyReportText = "[\(buddyName)] \(eventDescription)"
    }

    public func requestEmergencyBypass(at date: Date = Date()) -> EmergencyBypassResult {
        var config = repository.cheatLockConfig
        guard config.emergencyBypassAvailable else {
            return .disabled
        }
        if let last = config.lastEmergencyBypassAt {
            let cooldownSeconds = TimeInterval(config.emergencyBypassCooldownMinutes * 60)
            let elapsed = date.timeIntervalSince(last)
            if elapsed < cooldownSeconds {
                let remainingMinutes = max(1, Int(ceil((cooldownSeconds - elapsed) / 60.0)))
                return .cooldownActive(remainingMinutes: remainingMinutes)
            }
        }
        config.lastEmergencyBypassAt = date
        repository.cheatLockConfig = config
        lastBypassAt = date
        notifyBuddyIfConfigured(eventDescription: "Emergency Bypass triggered at \(date.formatted(date: .omitted, time: .shortened))")
        return .granted(cooldownMinutes: config.emergencyBypassCooldownMinutes)
    }

    // MARK: - Opt-in Research Study Anonymizer

    public func enroll(in study: ResearchStudyID) {
        enrolledStudy = study
        store.set(study.rawValue, forKey: SharedDefaultsKey.activeStudy)
    }

    public func withdrawFromStudy() {
        enrolledStudy = nil
        store.removeObject(forKey: SharedDefaultsKey.activeStudy)
    }

    public func buildAnonymizedTelemetryPayload() -> AnonymizedStudyPayload? {
        guard let enrolledStudy else { return nil }
        let salt = getOrCreateAnonymousSalt()
        let summary = repository.statsSummary()

        var hashedBreakdown: [String: Int] = [:]
        for metric in summary.dailyMetrics {
            let hashedApp = sha256Hex("\(salt):\(metric.appId)")
            hashedBreakdown[hashedApp, default: 0] += metric.openAttempts
        }

        return AnonymizedStudyPayload(
            studyId: enrolledStudy.rawValue,
            anonymousParticipantHash: sha256Hex("\(salt):participant"),
            generatedAt: Date(),
            totalAttempts: summary.totalOpenAttempts,
            totalPrevented: summary.totalPrevented,
            preventionRate: summary.preventionRate,
            currentStreakDays: summary.currentStreakDays,
            appBreakdownHashed: hashedBreakdown
        )
    }

    private func getOrCreateAnonymousSalt() -> String {
        if let existing = store.string(forKey: Self.saltKey), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString
        store.set(generated, forKey: Self.saltKey)
        return generated
    }

    private func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
