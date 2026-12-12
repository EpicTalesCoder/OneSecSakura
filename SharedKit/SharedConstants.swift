import Foundation

// MARK: - Bundle & Extension Identifiers

public enum BundleIdentifier {
    public static let base = "wtf.onesecsakura.app"

    public static let mainApp = base
    public static let deviceActivityMonitor = "\(base).DeviceActivityMonitorExtension"
    public static let focusFilter = "\(base).OneSecFocusFilter"
    public static let shieldAction = "\(base).Shield-Action-Extension"
    public static let shieldConfiguration = "\(base).Shield-Configuration-Extension"
    public static let deviceActivityReport = "\(base).one-sec-Device-Activity-Report-Extension"
    public static let safariExtension = "\(base).one-sec-Safari-Extension"
    public static let shortcutsIntent = "\(base).one-sec-Shortcuts-Intent"
    public static let readingList = "\(base).one-sec-reading-list"
    public static let widgetExtension = "\(base).one-sec-widget"

    public static let allExtensions: [String] = [
        deviceActivityMonitor,
        focusFilter,
        shieldAction,
        shieldConfiguration,
        deviceActivityReport,
        safariExtension,
        shortcutsIntent,
        readingList,
        widgetExtension
    ]
}

// MARK: - App Groups & CloudKit Containers

public enum AppGroupID: String, CaseIterable, Sendable {
    case primary = "group.wtf.onesecsakura.app"
    case reintervention = "group.wtf.onesecsakura.app.reintervention"
    case journaling = "group.wtf.onesecsakura.app.journaling"

    public static let allIdentifiers: [String] = allCases.map(\.rawValue)

    public var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: rawValue)
    }
}

public enum CloudKitContainerID {
    public static let primary = "iCloud.wtf.onesecsakura.app"
    public static let journaling = "iCloud.wtf.onesecsakura.journaling"
    public static let allContainers: [String] = [primary, journaling]
    public static let ubiquityKVStoreIdentifier = BundleIdentifier.base
    public static let keychainAccessGroup = BundleIdentifier.base
}

public enum AppGroupFile {
    public static let coreDataStoreFilename = "OneSecSakura.sqlite"
    public static let journalingStoreFilename = "OneSecSakuraJournaling.sqlite"
    public static let activeInterventionsPlist = "activeInterventions.plist"
    public static let blockSessionsMetadataPlist = "blocksessionsmetadata.plist"
}

// MARK: - URL Schemes & Deep Link Routes

public enum URLScheme {
    public static let primary = "onesec"
    public static let ios26 = "onesec26"
    public static let allSchemes: [String] = [primary, ios26]

    public static let supportedExternalTargetSchemes: [String] = [
        "bbcnewsapp-uk", "onesec", "shortcuts", "tiktok", "structured.beta",
        "structured", "awemesso", "mastodon", "reflective", "lengo", "awake",
        "instagram", "fb", "twitter", "snapchat", "youtube", "reddit", "twitch",
        "barcelona", "kick", "tinder", "grindr", "hinge", "bumble", "okcupid"
    ]
}

public enum DeepLinkRoute: Equatable, Sendable {
    case showBlockSession(id: UUID)
    case integrationsLengo
    case gaad2023
    case intervene(appId: String)
    case shieldAction(appId: String)
    case safariIntervene(url: URL)
    case addReadingList(url: URL)
    case morningJournal

    public static func parse(_ url: URL) -> DeepLinkRoute? {
        guard let scheme = url.scheme?.lowercased(),
              URLScheme.allSchemes.contains(scheme) else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let pathComponents = url.pathComponents.filter { $0 != "/" }
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        if host == "show-block-session" {
            if let idString = queryItems.first(where: { $0.name == "id" })?.value,
               let uuid = UUID(uuidString: idString) {
                return .showBlockSession(id: uuid)
            }
        }

        if host == "integrations", pathComponents.first?.lowercased() == "lengo" {
            return .integrationsLengo
        }

        if host == "gaad2023" {
            return .gaad2023
        }

        if host == "intervene",
           let appId = queryItems.first(where: { $0.name == "appId" || $0.name == "app" })?.value {
            return .intervene(appId: appId)
        }

        if host == "shield-action",
           let appId = queryItems.first(where: { $0.name == "appId" })?.value {
            return .shieldAction(appId: appId)
        }

        if host == "safari-intervene",
           let target = queryItems.first(where: { $0.name == "url" })?.value,
           let targetURL = URL(string: target) {
            return .safariIntervene(url: targetURL)
        }

        if host == "reading-list",
           let target = queryItems.first(where: { $0.name == "url" })?.value,
           let targetURL = URL(string: target) {
            return .addReadingList(url: targetURL)
        }

        if host == "morning-journal" {
            return .morningJournal
        }

        return nil
    }

    public func url(scheme: String = URLScheme.primary) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        switch self {
        case .showBlockSession(let id):
            components.host = "show-block-session"
            components.queryItems = [URLQueryItem(name: "id", value: id.uuidString)]
        case .integrationsLengo:
            components.host = "integrations"
            components.path = "/lengo"
        case .gaad2023:
            components.host = "gaad2023"
        case .intervene(let appId):
            components.host = "intervene"
            components.queryItems = [URLQueryItem(name: "appId", value: appId)]
        case .shieldAction(let appId):
            components.host = "shield-action"
            components.queryItems = [URLQueryItem(name: "appId", value: appId)]
        case .safariIntervene(let url):
            components.host = "safari-intervene"
            components.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
        case .addReadingList(let url):
            components.host = "reading-list"
            components.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
        case .morningJournal:
            components.host = "morning-journal"
        }
        return components.url
    }
}

// MARK: - BGTaskScheduler Permitted Identifiers (12)

public enum BGTaskID {
    public static let sendAccountabilityMessage = "sendAccountabilityMessage"
    public static let totalPreventionsSinceStart = "totalPreventionsSinceStart"
    public static let scheduleShieldActivation = "scheduleShieldActivation"
    public static let updateLightweightDataBaseController = "updateLightweightDataBaseController"
    public static let generateStats = "generateStats"
    public static let saveContext = "saveContext"
    public static let saveCachedAppOpenAttempts = "saveCachedAppOpenAttempts"
    public static let viewContextDidSaveExternally = "viewContextDidSaveExternally"
    public static let updateIntentionsToCoreData = "updateIntentionsToCoreData"
    public static let detectAndMergeDuplicateIntentions = "detectAndMergeDuplicateIntentions"
    public static let detectAndMergeDuplicateAppSettings = "detectAndMergeDuplicateAppSettings"
    public static let startLoadingHelathyAlternatives = "startLoadingHelathyAlternatives"

    public static let allIdentifiers: [String] = [
        sendAccountabilityMessage,
        totalPreventionsSinceStart,
        scheduleShieldActivation,
        updateLightweightDataBaseController,
        generateStats,
        saveContext,
        saveCachedAppOpenAttempts,
        viewContextDidSaveExternally,
        updateIntentionsToCoreData,
        detectAndMergeDuplicateIntentions,
        detectAndMergeDuplicateAppSettings,
        startLoadingHelathyAlternatives
    ]
}

// MARK: - Notification Categories & Actions

public enum NotificationCategoryID {
    public static let reInterventionPrompt = "wtf.onesecsakura.category.reintervention"
    public static let dontGetLost = "wtf.onesecsakura.category.dontGetLost"
    public static let dontGetLostHalfway = "wtf.onesecsakura.category.dontGetLostHalfway"
    public static let phoneFreeMorning = "wtf.onesecsakura.category.phoneFreeMorning"
    public static let intentionReminder = "wtf.onesecsakura.category.intentionReminder"
    public static let accountabilityCheckIn = "wtf.onesecsakura.category.accountability"
    public static let emergencyBypass = "wtf.onesecsakura.category.emergencyBypass"
    public static let onboardingReminder = "wtf.onesecsakura.category.onboardingReminder"

    public static let allCategories: [String] = [
        reInterventionPrompt,
        dontGetLost,
        dontGetLostHalfway,
        phoneFreeMorning,
        intentionReminder,
        accountabilityCheckIn,
        emergencyBypass,
        onboardingReminder
    ]
}

public enum NotificationActionID {
    public static let startIntervention = "wtf.onesecsakura.action.startIntervention"
    public static let dismissShield = "wtf.onesecsakura.action.dismissShield"
    public static let closeTargetApp = "wtf.onesecsakura.action.closeTargetApp"
    public static let extendTime = "wtf.onesecsakura.action.extendTime"
    public static let openMorningJournal = "wtf.onesecsakura.action.openMorningJournal"
    public static let confirmIntention = "wtf.onesecsakura.action.confirmIntention"
    public static let triggerEmergencyBypass = "wtf.onesecsakura.action.triggerEmergencyBypass"
}

// MARK: - Cross-Process Notification Names

public enum CrossProcessNotification {
    public static let sharedStateDidChange = Notification.Name("wtf.onesecsakura.sharedStateDidChange")
    public static let blockSessionsDidChange = Notification.Name("wtf.onesecsakura.blockSessionsDidChange")
    public static let safariRulesDidChange = Notification.Name("wtf.onesecsakura.safariRulesDidChange")
    public static let reInterventionTriggered = Notification.Name("wtf.onesecsakura.reInterventionTriggered")
    public static let proEntitlementDidChange = Notification.Name("wtf.onesecsakura.proEntitlementDidChange")
}

// MARK: - Shared App Group UserDefaults Keys

public enum SharedDefaultsKey {
    // Blocking, Focus & Block Sessions
    public static let activeManualBlockSessions = "activeManualBlockSessions"
    public static let adhocBlockSession = "adhocBlockSession"
    public static let defaultBlockSession = "defaultBlockSession"
    public static let blockSessionsUpdated = "blockSessionsUpdated"
    public static let blockSessionId = "blockSessionId"
    public static let blockSessionStartTimestamp = "blockSessionStartTimestamp"
    public static let blockSessionEndTimestamp = "blockSessionEndTimestamp"
    public static let currentSessionStartedAt = "currentSessionStartedAt"
    public static let currentSessionDuration = "currentSessionDuration"
    public static let deletedSessionsCount = "deletedSessionsCount"
    public static let blockMode = "blockMode"
    public static let blockType = "blockType"
    public static let blockingNoMercy = "blockingNoMercy"
    public static let blockingWithPause = "blockingWithPause"
    public static let allowsPause = "allowsPause"
    public static let blockConfigurationData = "blockConfigurationData"
    public static let blockSchedule = "blockSchedule"
    public static let recurringBlockSchedules = "recurringBlockSchedules"
    public static let activeBlockRuleIdentifiers = "activeBlockRuleIdentifiers"
    public static let blockedAppIdentifiers = "blockedAppIdentifiers"
    public static let additionalBlockSessionAppTokens = "additionalBlockSessionAppTokens"
    public static let additionalBlockSessionCategoryTokens = "additionalBlockSessionCategoryTokens"
    public static let blockSessionDisplayTimers = "blockSessionDisplayTimers"
    public static let blockSessionTimersFrequency = "blockSessionTimersFrequency"
    public static let blockedByBlockSchedule = "blockedByBlockSchedule"
    public static let blockedByBlockSession = "blockedByBlockSession"
    public static let blockedByFocusFilter = "blockedByFocusFilter"
    public static let allowedByFocusFilter = "allowedByFocusFilter"
    public static let blockOverviewLastFocusFilterSession = "block_overview_last_focus_filter_session"
    public static let activeWhenInside = "activeWhenInside"
    public static let additionalPornBlockerUrls = "additionalPornBlockerUrls"
    public static let muteNotificationsOfBlockedApps = "muteNotificationsOfBlockedApps"

    // Advanced Block Configs
    public static let phoneFreeMorningConfig = "phoneFreeMorningConfig"
    public static let stepCountBlockConfig = "stepCountBlockConfig"
    public static let locationBlockConfigs = "locationBlockConfigs"
    public static let nfcBlockConfigs = "nfcBlockConfigs"
    public static let adultDetoxConfig = "adultDetoxConfig"
    public static let focusFilterRules = "focusFilterRules"
    public static let interventionSchedules = "interventionSchedules"

    // Interventions, Re-Interventions & Shield Routing
    public static let targetAppConfigs = "targetAppConfigs"
    public static let activeInterventions = "activeInterventions"
    public static let appInterventionType = "appInterventionType"
    public static let websiteInterventionType = "websiteInterventionType"
    public static let selectedInterventionTypes = "selectedInterventionTypes"
    public static let includedInterventionTypes = "includedInterventionTypes"
    public static let interventionBoosterConfig = "interventionBoosterConfig"
    public static let customInterventionDuration = "customInterventionDuration"
    public static let allowedUsageCountPerDay = "allowedUsageCountPerDay"
    public static let allowedUsageCountPerAppPerDay = "allowedUsageCountPerAppPerDay"
    public static let appIdRequestedInAppInterventionShield = "appIdRequestedInAppInterventionShield"
    public static let appsClosedByReIntervention = "appsClosedByReIntervention"
    public static let latestReInterventionEvents = "latestReInterventionEvents"
    public static let latestReInterventionRequestTimeStamp = "latestReInterventionRequestTimeStamp"
    public static let latestReInterventionWorkaround = "latestReInterventionWorkaround"
    public static let latestReInterventionWorkaroundTimeStamp = "latestReInterventionWorkaroundTimeStamp"
    public static let selectedReInterventionTimeInterval = "selectedReInterventionTimeInterval"
    public static let timeIntervalUntilReIntervention = "timeIntervalUntilReIntervention"
    public static let reInterventionDeadlines = "reInterventionDeadlines"
    public static let maxReInterventionTime = "maxReInterventionTime"
    public static let globalReInterventionMaxLimit = "globalReInterventionMaxLimit"
    public static let websiteReInterventionConsumedSeconds = "websiteReInterventionConsumedSeconds"
    public static let requiresReIntervention = "requiresReIntervention"
    public static let requiresReInterventionSetup = "requiresReInterventionSetup"
    public static let shouldEnableReInterventionAfterMatch = "shouldEnableReInterventionAfterMatch"
    public static let onlyReIntervention = "onlyReIntervention"
    public static let allowedByIntentionalAppSwitching = "allowedByIntentionalAppSwitching"
    public static let intentionalAppCloseTimestamps = "intentionalAppCloseTimestamps"
    public static let closesLast24hrs = "closesLast24hrs"
    public static let closesSinceLastIntervention = "closesSinceLastIntervention"
    public static let attemptCount = "attemptCount"
    public static let continueToConsumeCount = "continueToConsumeCount"
    public static let attemptEventsLog = "attemptEventsLog"
    public static let dailyAttemptMetrics = "dailyAttemptMetrics"
    public static let currentStreakDays = "currentStreakDays"
    public static let longestStreakDays = "longestStreakDays"

    // Websites & Safari Extension
    public static let safariSiteRules = "safariSiteRules"
    public static let additionalHostingUrls = "additionalHostingUrls"
    public static let additionalAllowHostingUrls = "additionalAllowHostingUrls"
    public static let additionalAllowedHostingUrls = "additionalAllowedHostingUrls"
    public static let additionalBlockedHostnames = "additionalBlockedHostnames"
    public static let additionalAllowedHostnames = "additionalAllowedHostnames"
    public static let allowedToViewWebsite = "allowedToViewWebsite"
    public static let websiteAllowanceDeadlines = "websiteAllowanceDeadlines"
    public static let enableStateOnThisWebsite = "enableStateOnThisWebsite"

    // Journaling, Mood, Intentions, Healthy Alternatives, Morning & Studies
    public static let alwaysShowsJournalIntervention = "alwaysShowsJournalIntervention"
    public static let allowToSkipJournal = "allowToSkipJournal"
    public static let allowSkipWithIntervention = "allowSkipWithIntervention"
    public static let defaultJournalingPromptsMorning = "defaultJournalingPromptsMorning"
    public static let customMorningJournalPrompts = "customMorningJournalPrompts"
    public static let recentJournalDraft = "recentJournalDraft"
    public static let intentionHistoryLog = "intentionHistoryLog"
    public static let healthyAlternativesList = "healthyAlternativesList"
    public static let appOpenMoodRequested = "app-open-mood-requested"
    public static let appCloseMoodRequested = "app-close-mood-requested"
    public static let advancedMoodTrackingLSE = "advancedMoodTrackingLSE"
    public static let blockAppsDuringTasksUntilCompletion = "blockAppsDuringTasksUntilCompletion"
    public static let dismissedByStructuredIntervention = "dismissedByStructuredIntervention"
    public static let morningUserDefaultsKey = "morningUserDefaultsKey"
    public static let eveningUserDefaultsKey = "eveningUserDefaultsKey"
    public static let awakeMorningCountdown = "awake_morning_countdown"
    public static let awakeMorningCountdownAppIntent = "awake_morning_countdown_app_intent"
    public static let activeStudy = "activeStudy"
    public static let concludingSurveyURL = "concludingSurveyURL"
    public static let e4BlockSessionLiveActivity = "e4BlockSessionLiveActivity"

    // Cheat Lock, Notifications, Branding, Pro & Preferences
    public static let cheatLockConfig = "cheatLockConfig"
    public static let notificationConfig = "notificationConfig"
    public static let selectedAppIcon = "selectedAppIcon"
    public static let selectedLanguageCode = "selectedLanguageCode"
    public static let onboardingCompleted = "onboardingCompleted"
    public static let hasActiveProEntitlement = "hasActiveProEntitlement"
    public static let proAccessSource = "proAccessSource"
    public static let debugProOverride = "debugProOverride"
    public static let studentDiscountVerified = "studentDiscountVerified"
    public static let scholarshipUnlocked = "scholarshipUnlocked"
}

// MARK: - SharedStore (Thread-Safe App Group UserDefaults Wrapper)

public final class SharedStore: @unchecked Sendable {
    public static let primary = SharedStore(suite: .primary)
    public static let reintervention = SharedStore(suite: .reintervention)
    public static let journaling = SharedStore(suite: .journaling)

    public let suite: AppGroupID
    private let defaults: UserDefaults
    private let lock = NSLock()
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(suite: AppGroupID, customDefaults: UserDefaults? = nil) {
        self.suite = suite
        self.defaults = customDefaults ?? UserDefaults(suiteName: suite.rawValue) ?? .standard

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public func bool(forKey key: String, default defaultValue: Bool = false) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.bool(forKey: key)
    }

    public func set(_ value: Bool, forKey key: String) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
    }

    public func integer(forKey key: String, default defaultValue: Int = 0) -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.integer(forKey: key)
    }

    public func set(_ value: Int, forKey key: String) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
    }

    public func double(forKey key: String, default defaultValue: Double = 0) -> Double {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.double(forKey: key)
    }

    public func set(_ value: Double, forKey key: String) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
    }

    public func string(forKey key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return defaults.string(forKey: key)
    }

    public func set(_ value: String?, forKey key: String) {
        lock.lock()
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        lock.unlock()
    }

    public func date(forKey key: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        return defaults.object(forKey: key) as? Date
    }

    public func set(_ value: Date?, forKey key: String) {
        lock.lock()
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        lock.unlock()
    }

    public func stringArray(forKey key: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return defaults.stringArray(forKey: key) ?? []
    }

    public func set(_ value: [String], forKey key: String) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
    }

    public func data(forKey key: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return defaults.data(forKey: key)
    }

    public func set(_ value: Data?, forKey key: String) {
        lock.lock()
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        lock.unlock()
    }

    public func codable<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        lock.lock()
        let rawData = defaults.data(forKey: key)
        lock.unlock()
        guard let rawData else { return nil }
        return try? decoder.decode(type, from: rawData)
    }

    public func setCodable<T: Encodable>(_ value: T?, forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        guard let value else {
            defaults.removeObject(forKey: key)
            return
        }
        if let encoded = try? encoder.encode(value) {
            defaults.set(encoded, forKey: key)
        }
    }

    public func removeObject(forKey key: String) {
        lock.lock()
        defaults.removeObject(forKey: key)
        lock.unlock()
    }

    public func contains(key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return defaults.object(forKey: key) != nil
    }

    public func synchronize() {
        lock.lock()
        defaults.synchronize()
        lock.unlock()
    }
}
