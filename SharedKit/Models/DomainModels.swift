import Foundation

// MARK: - Calendar & Scheduling Primitives

public enum Weekday: Int, Codable, CaseIterable, Identifiable, Hashable, Sendable, Comparable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7

    public var id: Int { rawValue }

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static let allWeekdays: Set<Weekday> = Set(allCases)
    public static let workdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
    public static let weekend: Set<Weekday> = [.saturday, .sunday]

    public var shortLocalizationKey: String {
        switch self {
        case .sunday: return "weekday.sun.short"
        case .monday: return "weekday.mon.short"
        case .tuesday: return "weekday.tue.short"
        case .wednesday: return "weekday.wed.short"
        case .thursday: return "weekday.thu.short"
        case .friday: return "weekday.fri.short"
        case .saturday: return "weekday.sat.short"
        }
    }
}

public struct TimeRange: Codable, Hashable, Sendable {
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int

    public init(startHour: Int, startMinute: Int = 0, endHour: Int, endMinute: Int = 0) {
        self.startHour = max(0, min(23, startHour))
        self.startMinute = max(0, min(59, startMinute))
        self.endHour = max(0, min(23, endHour))
        self.endMinute = max(0, min(59, endMinute))
    }

    public var startMinutesFromMidnight: Int { startHour * 60 + startMinute }
    public var endMinutesFromMidnight: Int { endHour * 60 + endMinute }

    public func contains(date: Date, calendar: Calendar = .current) -> Bool {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let current = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        if startMinutesFromMidnight <= endMinutesFromMidnight {
            return current >= startMinutesFromMidnight && current < endMinutesFromMidnight
        } else {
            // Overnight window (e.g. 22:00 -> 07:00)
            return current >= startMinutesFromMidnight || current < endMinutesFromMidnight
        }
    }
}

// MARK: - Target App Configuration & Intervention Modes

public enum TargetAppCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case socialMedia
    case video
    case games
    case dating
    case news
    case trading
    case shopping
    case adult
    case productivity
    case custom
    case website

    public var id: String { rawValue }
}

public enum InterventionMode: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case immediate
    case delayed
    case alwaysAsk
    case reIntervention
    case intentionalSwitch

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .immediate: return "mode.immediate.title"
        case .delayed: return "mode.delayed.title"
        case .alwaysAsk: return "mode.alwaysAsk.title"
        case .reIntervention: return "mode.reIntervention.title"
        case .intentionalSwitch: return "mode.intentionalSwitch.title"
        }
    }

    public var descriptionKey: String {
        switch self {
        case .immediate: return "mode.immediate.desc"
        case .delayed: return "mode.delayed.desc"
        case .alwaysAsk: return "mode.alwaysAsk.desc"
        case .reIntervention: return "mode.reIntervention.desc"
        case .intentionalSwitch: return "mode.intentionalSwitch.desc"
        }
    }

    public var systemImage: String {
        switch self {
        case .immediate: return "hand.raised.fill"
        case .delayed: return "clock.arrow.circlepath"
        case .alwaysAsk: return "questionmark.circle.fill"
        case .reIntervention: return "hourglass.bottomhalf.filled"
        case .intentionalSwitch: return "arrow.left.arrow.right"
        }
    }

    public var requiresPro: Bool {
        switch self {
        case .immediate, .delayed, .alwaysAsk, .reIntervention:
            return false // Supported for 1 free app; multi-app requires Pro
        case .intentionalSwitch:
            return true
        }
    }
}

// MARK: - Guided Breathing Patterns (9 ODR Audio Breathwork Modes)

public enum GuidedBreathingPattern: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case audibleSigh
    case cyclicSigh
    case boxBreathing
    case mindfulBreath
    case fourSevenEightBreathing
    case pacedBreathing
    case diaphragmaticBreathing
    case breathWalking
    case yogicBreathing

    public var id: String { rawValue }

    public var titleKey: String { "guided.breathing.\(rawValue).title" }
    public var subtitleKey: String { "guided.breathing.\(rawValue).subtitle" }

    /// Inhale, hold, exhale, rest-hold durations in seconds for one breath cycle.
    public var cycleTimings: (inhale: Double, holdAfterInhale: Double, exhale: Double, holdAfterExhale: Double) {
        switch self {
        case .audibleSigh: return (4.0, 0.5, 6.0, 1.0)
        case .cyclicSigh: return (3.5, 1.5, 7.0, 1.0) // Double-inhale + extended exhale
        case .boxBreathing: return (4.0, 4.0, 4.0, 4.0)
        case .mindfulBreath: return (4.0, 1.0, 5.0, 1.0)
        case .fourSevenEightBreathing: return (4.0, 7.0, 8.0, 0.0)
        case .pacedBreathing: return (5.0, 0.0, 5.0, 0.0)
        case .diaphragmaticBreathing: return (4.5, 1.0, 6.5, 1.0)
        case .breathWalking: return (4.0, 0.0, 4.0, 0.0)
        case .yogicBreathing: return (5.0, 2.0, 7.0, 2.0)
        }
    }

    /// Matching On-Demand Resources audio filename from one sec 6.1.6.
    public var audioResourceName: String {
        switch self {
        case .audibleSigh: return "01 Audible SIgh v03 Main.m4a"
        case .cyclicSigh: return "02 Physiological Cyclic Sigh v03 Main.m4a"
        case .boxBreathing: return "03 Box Breathing v07 - 120.m4a"
        case .mindfulBreath: return "04 Mindful Breath v03.m4a"
        case .fourSevenEightBreathing: return "05 478 Breathing v06.m4a"
        case .pacedBreathing: return "06 Paced Breathing v06 - 120.m4a"
        case .diaphragmaticBreathing: return "07 Diaphragmatic Breathing 06.m4a"
        case .breathWalking: return "08 Breath Walk v03.m4a"
        case .yogicBreathing: return "09 Yogic Breathing v03.m4a"
        }
    }

    public var defaultDurationSeconds: TimeInterval { 60 }
}

// MARK: - Intervention Exercise Types (All 25+ Exercises)

public enum InterventionExerciseType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case breathing
    case minimalBreathing
    case guidedBreathwork
    case followTheDot
    case blackScreen
    case rotatePhone
    case mirror
    case typeRandomText
    case mathProblem
    case touchGrass
    case loveYourSelf
    case foldPhone
    case photo
    case journaling
    case conversationalReflection
    case uSureAboutThat
    case deathBed
    case streak
    case timeBudget
    case askTimeLimit
    case structured
    case lengo
    case nfcScan
    case parentalCode
    case webView
    case emotionCheckIn
    case random

    public var id: String { rawValue }

    public var titleKey: String { "exercise.\(rawValue).title" }
    public var descriptionKey: String { "exercise.\(rawValue).desc" }

    public var systemImage: String {
        switch self {
        case .breathing, .minimalBreathing: return "wind"
        case .guidedBreathwork: return "lungs.fill"
        case .followTheDot: return "circle.dotted.and.circle"
        case .blackScreen: return "moon.fill"
        case .rotatePhone: return "arrow.triangle.2.circlepath"
        case .mirror: return "person.crop.rectangle"
        case .typeRandomText: return "keyboard"
        case .mathProblem: return "function"
        case .touchGrass: return "leaf.fill"
        case .loveYourSelf: return "heart.fill"
        case .foldPhone: return "iphone.gen3"
        case .photo: return "photo.on.rectangle.angled"
        case .journaling: return "book.pages.fill"
        case .conversationalReflection: return "bubble.left.and.bubble.right.fill"
        case .uSureAboutThat: return "eyes"
        case .deathBed: return "hourglass"
        case .streak: return "flame.fill"
        case .timeBudget: return "gauge.with.dots.needle.33percent"
        case .askTimeLimit: return "timer"
        case .structured: return "checklist"
        case .lengo: return "character.book.closed.fill"
        case .nfcScan: return "wave.3.right.circle.fill"
        case .parentalCode: return "lock.shield.fill"
        case .webView: return "safari.fill"
        case .emotionCheckIn: return "face.smiling"
        case .random: return "shuffle"
        }
    }

    public var isFreeTierIncluded: Bool {
        switch self {
        case .breathing, .askTimeLimit, .structured, .lengo:
            return true
        default:
            return false
        }
    }

    public var supportsHealthyAlternativesFooter: Bool {
        switch self {
        case .breathing, .minimalBreathing, .rotatePhone, .blackScreen, .uSureAboutThat, .deathBed, .mirror:
            return true
        default:
            return false
        }
    }

    public static var selectableConcreteExercises: [InterventionExerciseType] {
        allCases.filter { $0 != .random }
    }
}

public enum BreathingDurationPreset: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case quick3s
    case medium6s
    case pro40s
    case extreme80s
    case custom

    public var id: String { rawValue }

    public var seconds: TimeInterval {
        switch self {
        case .quick3s: return 3
        case .medium6s: return 6
        case .pro40s: return 40
        case .extreme80s: return 80
        case .custom: return 10
        }
    }

    public var titleKey: String { "breathing.duration.\(rawValue)" }
}

public enum HapticFeedbackStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case sharp
    case soft
    case disabled

    public var id: String { rawValue }

    public var titleKey: String { "haptic.\(rawValue)" }
}

public enum MathDifficulty: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case easy
    case medium
    case hard

    public var id: String { rawValue }

    public var titleKey: String { "math.difficulty.\(rawValue)" }
}

// MARK: - TargetAppConfig

public struct TargetAppConfig: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var bundleIdentifier: String?
    public var urlScheme: String?
    public var category: TargetAppCategory
    public var isWebsite: Bool
    public var websiteHost: String?
    public var allowedSubdomainsOrPaths: [String]
    public var isEnabled: Bool
    public var isHidden: Bool

    public var interventionMode: InterventionMode
    public var delayedGraceMinutes: Int
    public var reInterventionEnabled: Bool
    public var reInterventionIntervalMinutes: Int
    public var reInterventionMaxDailyMinutes: Int?
    public var intentionalSwitchingWindowSeconds: TimeInterval

    public var selectedExerciseTypes: [InterventionExerciseType]
    public var selectedGuidedPatterns: [GuidedBreathingPattern]
    public var randomizeExercise: Bool
    public var customInterventionDuration: TimeInterval?
    public var customBreathingPhrases: [String]

    public var allowedUsageCountPerDay: Int
    public var dailyTimeBudgetMinutes: Int?
    public var hasScreenTimeToken: Bool
    public var screenTimeTokenData: Data?

    public var show24HourStatsOnIntervention: Bool
    public var showHealthyAlternatives: Bool
    public var requireIntentionPicker: Bool
    public var requireMoodCheckIn: Bool
    public var enableMoneyCoachIntervention: Bool
    public var macOSBundleId: String?

    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String,
        displayName: String,
        bundleIdentifier: String? = nil,
        urlScheme: String? = nil,
        category: TargetAppCategory = .socialMedia,
        isWebsite: Bool = false,
        websiteHost: String? = nil,
        allowedSubdomainsOrPaths: [String] = [],
        isEnabled: Bool = true,
        isHidden: Bool = false,
        interventionMode: InterventionMode = .immediate,
        delayedGraceMinutes: Int = 3,
        reInterventionEnabled: Bool = false,
        reInterventionIntervalMinutes: Int = 5,
        reInterventionMaxDailyMinutes: Int? = nil,
        intentionalSwitchingWindowSeconds: TimeInterval = 60,
        selectedExerciseTypes: [InterventionExerciseType] = [.breathing],
        selectedGuidedPatterns: [GuidedBreathingPattern] = [.boxBreathing],
        randomizeExercise: Bool = false,
        customInterventionDuration: TimeInterval? = nil,
        customBreathingPhrases: [String] = [],
        allowedUsageCountPerDay: Int = 0,
        dailyTimeBudgetMinutes: Int? = nil,
        hasScreenTimeToken: Bool = false,
        screenTimeTokenData: Data? = nil,
        show24HourStatsOnIntervention: Bool = true,
        showHealthyAlternatives: Bool = true,
        requireIntentionPicker: Bool = false,
        requireMoodCheckIn: Bool = false,
        enableMoneyCoachIntervention: Bool = false,
        macOSBundleId: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.urlScheme = urlScheme
        self.category = category
        self.isWebsite = isWebsite
        self.websiteHost = websiteHost
        self.allowedSubdomainsOrPaths = allowedSubdomainsOrPaths
        self.isEnabled = isEnabled
        self.isHidden = isHidden
        self.interventionMode = interventionMode
        self.delayedGraceMinutes = max(1, delayedGraceMinutes)
        self.reInterventionEnabled = reInterventionEnabled || interventionMode == .delayed || interventionMode == .alwaysAsk
        self.reInterventionIntervalMinutes = max(1, reInterventionIntervalMinutes)
        self.reInterventionMaxDailyMinutes = reInterventionMaxDailyMinutes
        self.intentionalSwitchingWindowSeconds = max(0, intentionalSwitchingWindowSeconds)
        self.selectedExerciseTypes = selectedExerciseTypes.isEmpty ? [.breathing] : selectedExerciseTypes
        self.selectedGuidedPatterns = selectedGuidedPatterns.isEmpty ? [.boxBreathing] : selectedGuidedPatterns
        self.randomizeExercise = randomizeExercise
        self.customInterventionDuration = customInterventionDuration
        self.customBreathingPhrases = customBreathingPhrases
        self.allowedUsageCountPerDay = max(0, allowedUsageCountPerDay)
        self.dailyTimeBudgetMinutes = dailyTimeBudgetMinutes
        self.hasScreenTimeToken = hasScreenTimeToken
        self.screenTimeTokenData = screenTimeTokenData
        self.show24HourStatsOnIntervention = show24HourStatsOnIntervention
        self.showHealthyAlternatives = showHealthyAlternatives
        self.requireIntentionPicker = requireIntentionPicker
        self.requireMoodCheckIn = requireMoodCheckIn
        self.enableMoneyCoachIntervention = enableMoneyCoachIntervention
        self.macOSBundleId = macOSBundleId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func resolvedExerciseType() -> InterventionExerciseType {
        if randomizeExercise || selectedExerciseTypes.contains(.random) {
            let pool = selectedExerciseTypes.filter { $0 != .random }
            return (pool.isEmpty ? InterventionExerciseType.selectableConcreteExercises : pool).randomElement() ?? .breathing
        }
        return selectedExerciseTypes.first ?? .breathing
    }
}

// MARK: - InterventionBoosters, Schedules & Focus Filters

public struct InterventionBoosterConfig: Codable, Hashable, Sendable {
    public var breathingDurationPreset: BreathingDurationPreset
    public var customBreathingDurationSeconds: TimeInterval
    public var hapticStyle: HapticFeedbackStyle
    public var followTheDotDurationSeconds: TimeInterval
    public var blackScreenDurationSeconds: TimeInterval
    public var rotatePhoneCount: Int
    public var randomTextLength: Int
    public var randomTextUseDyslexicFont: Bool
    public var mathDifficulty: MathDifficulty
    public var mathProblemCount: Int
    public var journalingRequiredWords: Int
    public var escalateDurationWith24hUsage: Bool
    public var escalationStepSeconds: TimeInterval
    public var maxEscalatedDurationSeconds: TimeInterval
    public var show24hUsageStats: Bool
    public var showHealthyAlternatives: Bool
    public var backgroundHexColor: String?
    public var customPrompts: [String]
    public var webViewURLs: [URL]
    public var parentalPINHash: String?

    public init(
        breathingDurationPreset: BreathingDurationPreset = .medium6s,
        customBreathingDurationSeconds: TimeInterval = 6,
        hapticStyle: HapticFeedbackStyle = .soft,
        followTheDotDurationSeconds: TimeInterval = 10,
        blackScreenDurationSeconds: TimeInterval = 10,
        rotatePhoneCount: Int = 3,
        randomTextLength: Int = 12,
        randomTextUseDyslexicFont: Bool = false,
        mathDifficulty: MathDifficulty = .medium,
        mathProblemCount: Int = 1,
        journalingRequiredWords: Int = 20,
        escalateDurationWith24hUsage: Bool = false,
        escalationStepSeconds: TimeInterval = 2,
        maxEscalatedDurationSeconds: TimeInterval = 60,
        show24hUsageStats: Bool = true,
        showHealthyAlternatives: Bool = true,
        backgroundHexColor: String? = nil,
        customPrompts: [String] = [],
        webViewURLs: [URL] = [],
        parentalPINHash: String? = nil
    ) {
        self.breathingDurationPreset = breathingDurationPreset
        self.customBreathingDurationSeconds = customBreathingDurationSeconds
        self.hapticStyle = hapticStyle
        self.followTheDotDurationSeconds = followTheDotDurationSeconds
        self.blackScreenDurationSeconds = blackScreenDurationSeconds
        self.rotatePhoneCount = max(1, rotatePhoneCount)
        self.randomTextLength = max(4, randomTextLength)
        self.randomTextUseDyslexicFont = randomTextUseDyslexicFont
        self.mathDifficulty = mathDifficulty
        self.mathProblemCount = max(1, mathProblemCount)
        self.journalingRequiredWords = max(1, journalingRequiredWords)
        self.escalateDurationWith24hUsage = escalateDurationWith24hUsage
        self.escalationStepSeconds = max(0, escalationStepSeconds)
        self.maxEscalatedDurationSeconds = max(3, maxEscalatedDurationSeconds)
        self.show24hUsageStats = show24hUsageStats
        self.showHealthyAlternatives = showHealthyAlternatives
        self.backgroundHexColor = backgroundHexColor
        self.customPrompts = customPrompts
        self.webViewURLs = webViewURLs
        self.parentalPINHash = parentalPINHash
    }

    public func effectiveBreathingDuration(forAppConfig config: TargetAppConfig?, attemptsLast24h: Int) -> TimeInterval {
        let base = config?.customInterventionDuration
            ?? (breathingDurationPreset == .custom ? customBreathingDurationSeconds : breathingDurationPreset.seconds)
        guard escalateDurationWith24hUsage, attemptsLast24h > 0 else { return base }
        let escalated = base + Double(attemptsLast24h) * escalationStepSeconds
        return min(maxEscalatedDurationSeconds, escalated)
    }
}

public struct InterventionSchedule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var targetAppIds: [String] // Empty applies to all apps
    public var defaultWindow: TimeRange
    public var activeWeekdays: Set<Weekday>
    public var perDayOverrides: [Weekday: TimeRange]
    public var overrideExerciseType: InterventionExerciseType?
    public var overrideDurationSeconds: TimeInterval?

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        targetAppIds: [String] = [],
        defaultWindow: TimeRange = TimeRange(startHour: 9, startMinute: 0, endHour: 18, endMinute: 0),
        activeWeekdays: Set<Weekday> = Weekday.allWeekdays,
        perDayOverrides: [Weekday: TimeRange] = [:],
        overrideExerciseType: InterventionExerciseType? = nil,
        overrideDurationSeconds: TimeInterval? = nil
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.targetAppIds = targetAppIds
        self.defaultWindow = defaultWindow
        self.activeWeekdays = activeWeekdays
        self.perDayOverrides = perDayOverrides
        self.overrideExerciseType = overrideExerciseType
        self.overrideDurationSeconds = overrideDurationSeconds
    }

    public func isActive(at date: Date, forAppId appId: String, calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }
        if !targetAppIds.isEmpty && !targetAppIds.contains(appId) { return false }
        let weekdayInt = calendar.component(.weekday, from: date)
        guard let weekday = Weekday(rawValue: weekdayInt), activeWeekdays.contains(weekday) else {
            return false
        }
        let window = perDayOverrides[weekday] ?? defaultWindow
        return window.contains(date: date, calendar: calendar)
    }
}

public enum FocusFilterBehavior: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case blockCompletely
    case extraLongIntervention
    case standardIntervention
    case allowWithoutIntervention

    public var id: String { rawValue }

    public var titleKey: String { "focus.behavior.\(rawValue)" }
}

public struct FocusFilterRule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var focusName: String
    public var focusIdentifier: String?
    public var behavior: FocusFilterBehavior
    public var extraDurationSeconds: TimeInterval
    public var targetAppIds: [String]
    public var isActive: Bool
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        focusName: String,
        focusIdentifier: String? = nil,
        behavior: FocusFilterBehavior = .extraLongIntervention,
        extraDurationSeconds: TimeInterval = 15,
        targetAppIds: [String] = [],
        isActive: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.focusName = focusName
        self.focusIdentifier = focusIdentifier
        self.behavior = behavior
        self.extraDurationSeconds = max(0, extraDurationSeconds)
        self.targetAppIds = targetAppIds
        self.isActive = isActive
        self.updatedAt = updatedAt
    }
}

// MARK: - Blocking Sessions & Advanced Blockers

public enum BlockSessionKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case manual
    case recurring
    case phoneFreeMorning
    case stepCount
    case location
    case nfc
    case focusFilter
    case adultDetox
    case shortcut

    public var id: String { rawValue }
    public var titleKey: String { "block.kind.\(rawValue)" }
}

public enum BlockScope: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case blockSelected
    case blockAllWithExemptions

    public var id: String { rawValue }
    public var titleKey: String { "block.scope.\(rawValue)" }
}

public enum BlockStrictness: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case soft
    case strict

    public var id: String { rawValue }
    public var titleKey: String { "block.strictness.\(rawValue)" }
}

public enum BlockSessionStatus: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case scheduled
    case active
    case paused
    case completed
    case cancelled

    public var id: String { rawValue }
}

public struct BlockSession: Codable, Identifiable, Hashable, Sendable {
    public static let maxManualHours = 200
    public static let maxManualDurationSeconds: TimeInterval = TimeInterval(maxManualHours * 3600)

    public var id: UUID
    public var name: String
    public var kind: BlockSessionKind
    public var scope: BlockScope
    public var strictness: BlockStrictness
    public var status: BlockSessionStatus
    public var durationSeconds: TimeInterval
    public var startedAt: Date?
    public var endsAt: Date?
    public var pausedAt: Date?
    public var accumulatedPauseSeconds: TimeInterval

    public var targetAppIds: [String]
    public var targetCategoryIds: [String]
    public var blockedDomains: [String]
    public var exemptAppIds: [String]

    public var muteNotificationsOfBlockedApps: Bool
    public var displayTimerOnShield: Bool
    public var liveActivityEnabled: Bool

    public var isStrict: Bool { strictness == .strict }
    public var allowsPause: Bool { strictness == .soft }

    public init(
        id: UUID = UUID(),
        name: String,
        kind: BlockSessionKind = .manual,
        scope: BlockScope = .blockSelected,
        strictness: BlockStrictness = .soft,
        status: BlockSessionStatus = .active,
        durationSeconds: TimeInterval = 3600,
        startedAt: Date? = Date(),
        endsAt: Date? = nil,
        pausedAt: Date? = nil,
        accumulatedPauseSeconds: TimeInterval = 0,
        targetAppIds: [String] = [],
        targetCategoryIds: [String] = [],
        blockedDomains: [String] = [],
        exemptAppIds: [String] = [],
        muteNotificationsOfBlockedApps: Bool = false,
        displayTimerOnShield: Bool = true,
        liveActivityEnabled: Bool = true
    ) {
        let clampedDuration = kind == .manual
            ? min(Self.maxManualDurationSeconds, max(60, durationSeconds))
            : max(60, durationSeconds)

        self.id = id
        self.name = name
        self.kind = kind
        self.scope = scope
        self.strictness = strictness
        self.status = status
        self.durationSeconds = clampedDuration
        self.startedAt = startedAt
        if let endsAt {
            self.endsAt = endsAt
        } else if let startedAt {
            self.endsAt = startedAt.addingTimeInterval(clampedDuration)
        } else {
            self.endsAt = nil
        }
        self.pausedAt = pausedAt
        self.accumulatedPauseSeconds = max(0, accumulatedPauseSeconds)
        self.targetAppIds = targetAppIds
        self.targetCategoryIds = targetCategoryIds
        self.blockedDomains = blockedDomains
        self.exemptAppIds = exemptAppIds
        self.muteNotificationsOfBlockedApps = muteNotificationsOfBlockedApps
        self.displayTimerOnShield = displayTimerOnShield
        self.liveActivityEnabled = liveActivityEnabled
    }

    public func isCurrentlyActive(at date: Date = Date()) -> Bool {
        guard status == .active else { return false }
        if let endsAt, date >= endsAt { return false }
        return true
    }

    public func remainingSeconds(at date: Date = Date()) -> TimeInterval {
        guard let endsAt else { return 0 }
        if status == .paused, let pausedAt {
            return max(0, endsAt.timeIntervalSince(pausedAt))
        }
        return max(0, endsAt.timeIntervalSince(date))
    }

    public func progress(at date: Date = Date()) -> Double {
        guard durationSeconds > 0 else { return 1 }
        let remaining = remainingSeconds(at: date)
        return min(1, max(0, 1 - (remaining / durationSeconds)))
    }

    public func blocks(appId: String) -> Bool {
        switch scope {
        case .blockSelected:
            return targetAppIds.contains(appId)
        case .blockAllWithExemptions:
            return !exemptAppIds.contains(appId)
        }
    }

    public func blocks(domain: String) -> Bool {
        let normalized = domain.lowercased()
        switch scope {
        case .blockSelected:
            return blockedDomains.contains { normalized == $0.lowercased() || normalized.hasSuffix("." + $0.lowercased()) }
        case .blockAllWithExemptions:
            return !exemptAppIds.contains { normalized == $0.lowercased() }
        }
    }
}

public struct RecurringBlockSchedule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var scope: BlockScope
    public var strictness: BlockStrictness
    public var defaultWindow: TimeRange
    public var weekdays: Set<Weekday>
    public var perWeekdayWindows: [Weekday: TimeRange]
    public var targetAppIds: [String]
    public var targetCategoryIds: [String]
    public var blockedDomains: [String]
    public var exemptAppIds: [String]
    public var isNeverActiveGroupForShortcuts: Bool
    public var muteNotifications: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        scope: BlockScope = .blockSelected,
        strictness: BlockStrictness = .soft,
        defaultWindow: TimeRange = TimeRange(startHour: 9, startMinute: 0, endHour: 17, endMinute: 0),
        weekdays: Set<Weekday> = Weekday.workdays,
        perWeekdayWindows: [Weekday: TimeRange] = [:],
        targetAppIds: [String] = [],
        targetCategoryIds: [String] = [],
        blockedDomains: [String] = [],
        exemptAppIds: [String] = [],
        isNeverActiveGroupForShortcuts: Bool = false,
        muteNotifications: Bool = false
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.scope = scope
        self.strictness = strictness
        self.defaultWindow = defaultWindow
        self.weekdays = weekdays
        self.perWeekdayWindows = perWeekdayWindows
        self.targetAppIds = targetAppIds
        self.targetCategoryIds = targetCategoryIds
        self.blockedDomains = blockedDomains
        self.exemptAppIds = exemptAppIds
        self.isNeverActiveGroupForShortcuts = isNeverActiveGroupForShortcuts
        self.muteNotifications = muteNotifications
    }

    public func isActive(at date: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard isEnabled, !isNeverActiveGroupForShortcuts else { return false }
        let weekdayInt = calendar.component(.weekday, from: date)
        guard let weekday = Weekday(rawValue: weekdayInt), weekdays.contains(weekday) else {
            return false
        }
        let window = perWeekdayWindows[weekday] ?? defaultWindow
        return window.contains(date: date, calendar: calendar)
    }
}

public struct PhoneFreeMorningConfig: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var blockDurationMinutes: Int
    public var ignorePowerNaps: Bool
    public var minimumSleepMinutesForWakeDetection: Int
    public var fallbackWakeHour: Int
    public var fallbackWakeMinute: Int
    public var targetAppIds: [String]
    public var blockedDomains: [String]
    public var promptMorningJournalOnUnlock: Bool
    public var lastWakeDetectedAt: Date?
    public var activeUntil: Date?

    public init(
        isEnabled: Bool = false,
        blockDurationMinutes: Int = 60,
        ignorePowerNaps: Bool = true,
        minimumSleepMinutesForWakeDetection: Int = 180,
        fallbackWakeHour: Int = 7,
        fallbackWakeMinute: Int = 0,
        targetAppIds: [String] = [],
        blockedDomains: [String] = [],
        promptMorningJournalOnUnlock: Bool = true,
        lastWakeDetectedAt: Date? = nil,
        activeUntil: Date? = nil
    ) {
        self.isEnabled = isEnabled
        self.blockDurationMinutes = max(5, blockDurationMinutes)
        self.ignorePowerNaps = ignorePowerNaps
        self.minimumSleepMinutesForWakeDetection = max(30, minimumSleepMinutesForWakeDetection)
        self.fallbackWakeHour = max(0, min(23, fallbackWakeHour))
        self.fallbackWakeMinute = max(0, min(59, fallbackWakeMinute))
        self.targetAppIds = targetAppIds
        self.blockedDomains = blockedDomains
        self.promptMorningJournalOnUnlock = promptMorningJournalOnUnlock
        self.lastWakeDetectedAt = lastWakeDetectedAt
        self.activeUntil = activeUntil
    }

    public func isBlockingActive(at date: Date = Date()) -> Bool {
        guard isEnabled, let activeUntil else { return false }
        return date < activeUntil
    }
}

public struct StepCountBlockConfig: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var dailyStepGoal: Int
    public var currentStepsToday: Int
    public var targetAppIds: [String]
    public var blockedDomains: [String]
    public var strictness: BlockStrictness
    public var lastSyncedAt: Date?

    public init(
        isEnabled: Bool = false,
        dailyStepGoal: Int = 5000,
        currentStepsToday: Int = 0,
        targetAppIds: [String] = [],
        blockedDomains: [String] = [],
        strictness: BlockStrictness = .soft,
        lastSyncedAt: Date? = nil
    ) {
        self.isEnabled = isEnabled
        self.dailyStepGoal = max(500, dailyStepGoal)
        self.currentStepsToday = max(0, currentStepsToday)
        self.targetAppIds = targetAppIds
        self.blockedDomains = blockedDomains
        self.strictness = strictness
        self.lastSyncedAt = lastSyncedAt
    }

    public var isGoalMet: Bool { currentStepsToday >= dailyStepGoal }
    public var isBlockingActive: Bool { isEnabled && !isGoalMet }
    public var remainingSteps: Int { max(0, dailyStepGoal - currentStepsToday) }
}

public enum LocationTriggerMode: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case blockInside
    case blockOutside
    case interveneInside
    case interveneOutside

    public var id: String { rawValue }
    public var titleKey: String { "location.mode.\(rawValue)" }
}

public struct LocationBlockConfig: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var radiusMeters: Double
    public var triggerMode: LocationTriggerMode
    public var strictness: BlockStrictness
    public var isEnabled: Bool
    public var isCurrentlyInside: Bool
    public var targetAppIds: [String]
    public var blockedDomains: [String]

    public init(
        id: UUID = UUID(),
        name: String,
        latitude: Double,
        longitude: Double,
        radiusMeters: Double = 150,
        triggerMode: LocationTriggerMode = .blockInside,
        strictness: BlockStrictness = .soft,
        isEnabled: Bool = true,
        isCurrentlyInside: Bool = false,
        targetAppIds: [String] = [],
        blockedDomains: [String] = []
    ) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.radiusMeters = max(50, radiusMeters)
        self.triggerMode = triggerMode
        self.strictness = strictness
        self.isEnabled = isEnabled
        self.isCurrentlyInside = isCurrentlyInside
        self.targetAppIds = targetAppIds
        self.blockedDomains = blockedDomains
    }

    public var isBlockingActive: Bool {
        guard isEnabled else { return false }
        switch triggerMode {
        case .blockInside: return isCurrentlyInside
        case .blockOutside: return !isCurrentlyInside
        case .interveneInside, .interveneOutside: return false
        }
    }

    public var isInterventionTriggered: Bool {
        guard isEnabled else { return false }
        switch triggerMode {
        case .interveneInside: return isCurrentlyInside
        case .interveneOutside: return !isCurrentlyInside
        case .blockInside, .blockOutside: return false
        }
    }
}

public enum NFCActionMode: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case toggleBlock
    case unlockOnly
    case lockOnly
    case triggerIntervention

    public var id: String { rawValue }
    public var titleKey: String { "nfc.mode.\(rawValue)" }
}

public struct NFCBlockConfig: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var tagName: String
    public var tagUIDHex: String
    public var actionMode: NFCActionMode
    public var strictness: BlockStrictness
    public var isBlockActive: Bool
    public var targetAppIds: [String]
    public var blockedDomains: [String]
    public var lastScannedAt: Date?

    public init(
        id: UUID = UUID(),
        tagName: String,
        tagUIDHex: String,
        actionMode: NFCActionMode = .toggleBlock,
        strictness: BlockStrictness = .strict,
        isBlockActive: Bool = false,
        targetAppIds: [String] = [],
        blockedDomains: [String] = [],
        lastScannedAt: Date? = nil
    ) {
        self.id = id
        self.tagName = tagName
        self.tagUIDHex = tagUIDHex
        self.actionMode = actionMode
        self.strictness = strictness
        self.isBlockActive = isBlockActive
        self.targetAppIds = targetAppIds
        self.blockedDomains = blockedDomains
        self.lastScannedAt = lastScannedAt
    }
}

public enum AdultDetoxLockDuration: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case none
    case fiveDays
    case tenDays
    case oneMonth
    case forever

    public var id: String { rawValue }
    public var titleKey: String { "detox.lock.\(rawValue)" }

    public var durationSeconds: TimeInterval? {
        switch self {
        case .none: return nil
        case .fiveDays: return 5 * 86_400
        case .tenDays: return 10 * 86_400
        case .oneMonth: return 30 * 86_400
        case .forever: return nil
        }
    }
}

public struct AdultDetoxConfig: Codable, Hashable, Sendable {
    public static let maxCustomURLs = 50

    public var isEnabled: Bool
    public var strictness: BlockStrictness
    public var lockDuration: AdultDetoxLockDuration
    public var lockedUntil: Date?
    public var isTemporarilyPaused: Bool
    public var pausedUntil: Date?
    public var additionalBlockedURLs: [String]

    public init(
        isEnabled: Bool = false,
        strictness: BlockStrictness = .soft,
        lockDuration: AdultDetoxLockDuration = .none,
        lockedUntil: Date? = nil,
        isTemporarilyPaused: Bool = false,
        pausedUntil: Date? = nil,
        additionalBlockedURLs: [String] = []
    ) {
        self.isEnabled = isEnabled
        self.strictness = strictness
        self.lockDuration = lockDuration
        self.lockedUntil = lockedUntil
        self.isTemporarilyPaused = isTemporarilyPaused
        self.pausedUntil = pausedUntil
        self.additionalBlockedURLs = Array(additionalBlockedURLs.prefix(Self.maxCustomURLs))
    }

    public func isLocked(at date: Date = Date()) -> Bool {
        if lockDuration == .forever && isEnabled { return true }
        if let lockedUntil, date < lockedUntil { return true }
        return false
    }

    public func isCurrentlyBlocking(at date: Date = Date()) -> Bool {
        guard isEnabled else { return false }
        if isTemporarilyPaused {
            if let pausedUntil, date < pausedUntil { return false }
        }
        return true
    }
}

// MARK: - Intentions, Mood, Journaling & Healthy Alternatives

public enum MoodValence: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case veryUnpleasant
    case unpleasant
    case neutral
    case pleasant
    case veryPleasant

    public var id: String { rawValue }

    public var defaultEmoji: String {
        switch self {
        case .veryUnpleasant: return "😣"
        case .unpleasant: return "😔"
        case .neutral: return "😐"
        case .pleasant: return "🙂"
        case .veryPleasant: return "🌸"
        }
    }

    public var titleKey: String { "mood.valence.\(rawValue)" }
}

public struct IntentionEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var emoji: String
    public var intentionText: String
    public var originatingAppId: String
    public var originatingAppName: String?
    public var createdAt: Date
    public var didContinueToApp: Bool
    public var durationSpentSeconds: TimeInterval?
    public var moodBefore: MoodValence?
    public var moodAfter: MoodValence?

    public init(
        id: UUID = UUID(),
        emoji: String,
        intentionText: String,
        originatingAppId: String,
        originatingAppName: String? = nil,
        createdAt: Date = Date(),
        didContinueToApp: Bool = false,
        durationSpentSeconds: TimeInterval? = nil,
        moodBefore: MoodValence? = nil,
        moodAfter: MoodValence? = nil
    ) {
        self.id = id
        self.emoji = emoji
        self.intentionText = intentionText
        self.originatingAppId = originatingAppId
        self.originatingAppName = originatingAppName
        self.createdAt = createdAt
        self.didContinueToApp = didContinueToApp
        self.durationSpentSeconds = durationSpentSeconds
        self.moodBefore = moodBefore
        self.moodAfter = moodAfter
    }
}

public enum HealthyAlternativeCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case activity
    case contactCall
    case contactText
    case readingList
    case calendarEvent
    case reminder
    case structuredTask
    case goodApp
    case shortcut
    case photoAlbum
    case journaling

    public var id: String { rawValue }
    public var titleKey: String { "healthy.category.\(rawValue)" }
}

public struct HealthyAlternativeItem: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var subtitle: String?
    public var emoji: String
    public var category: HealthyAlternativeCategory
    public var urlSchemeOrIdentifier: String?
    public var durationEstimateMinutes: Int?
    public var isEnabled: Bool
    public var priority: Int

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String? = nil,
        emoji: String,
        category: HealthyAlternativeCategory,
        urlSchemeOrIdentifier: String? = nil,
        durationEstimateMinutes: Int? = nil,
        isEnabled: Bool = true,
        priority: Int = 0
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.emoji = emoji
        self.category = category
        self.urlSchemeOrIdentifier = urlSchemeOrIdentifier
        self.durationEstimateMinutes = durationEstimateMinutes
        self.isEnabled = isEnabled
        self.priority = priority
    }
}

public struct JournalEntryDraft: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var kind: String // "morning", "evening", "midWeek", "weekly", "monthly", "intervention"
    public var prompts: [String]
    public var answers: [String]
    public var bodyText: String
    public var selectedEmotions: [String]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        kind: String = "intervention",
        prompts: [String] = [],
        answers: [String] = [],
        bodyText: String = "",
        selectedEmotions: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.prompts = prompts
        self.answers = answers
        self.bodyText = bodyText
        self.selectedEmotions = selectedEmotions
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var wordCount: Int {
        let combined = ([bodyText] + answers).joined(separator: " ")
        return combined.split { $0.isWhitespace || $0.isNewline }.count
    }
}

// MARK: - Cheat Lock (5 Anti-Cheat Layers) & Notifications

public struct CheatLockConfig: Codable, Hashable, Sendable {
    /// Layer 1: Locks Apple's Shortcuts app during strict sessions or behind an extra-long intervention.
    public var shortcutsAppLockEnabled: Bool
    /// Layer 2: Requires completing an extended exercise/timer before modifying one sec settings.
    public var customizationLockEnabled: Bool
    public var customizationLockExerciseSeconds: Int
    /// Layer 3: Prevents switching back to target app while an intervention is in progress.
    public var lockTargetAppDuringIntervention: Bool
    /// Layer 4: Prevents uninstalling one sec during active strict blocks.
    public var uninstallLockEnabled: Bool
    /// Layer 5: Locks Screen Time Settings (iOS 26.4+ native passcode or Settings-open automation).
    public var screenTimeSettingsLockEnabled: Bool
    public var usesNativeIOS26PasscodeLock: Bool

    public var parentalCodeEnabled: Bool
    public var parentalCodeHash: String?
    public var emergencyBypassAvailable: Bool
    public var emergencyBypassCooldownMinutes: Int
    public var lastEmergencyBypassAt: Date?

    public var accountabilityBuddyName: String?
    public var accountabilityBuddyContact: String?
    public var accountabilityAutoNotifyOnDisable: Bool

    public init(
        shortcutsAppLockEnabled: Bool = false,
        customizationLockEnabled: Bool = false,
        customizationLockExerciseSeconds: Int = 40,
        lockTargetAppDuringIntervention: Bool = false,
        uninstallLockEnabled: Bool = false,
        screenTimeSettingsLockEnabled: Bool = false,
        usesNativeIOS26PasscodeLock: Bool = true,
        parentalCodeEnabled: Bool = false,
        parentalCodeHash: String? = nil,
        emergencyBypassAvailable: Bool = true,
        emergencyBypassCooldownMinutes: Int = 60,
        lastEmergencyBypassAt: Date? = nil,
        accountabilityBuddyName: String? = nil,
        accountabilityBuddyContact: String? = nil,
        accountabilityAutoNotifyOnDisable: Bool = false
    ) {
        self.shortcutsAppLockEnabled = shortcutsAppLockEnabled
        self.customizationLockEnabled = customizationLockEnabled
        self.customizationLockExerciseSeconds = max(10, customizationLockExerciseSeconds)
        self.lockTargetAppDuringIntervention = lockTargetAppDuringIntervention
        self.uninstallLockEnabled = uninstallLockEnabled
        self.screenTimeSettingsLockEnabled = screenTimeSettingsLockEnabled
        self.usesNativeIOS26PasscodeLock = usesNativeIOS26PasscodeLock
        self.parentalCodeEnabled = parentalCodeEnabled
        self.parentalCodeHash = parentalCodeHash
        self.emergencyBypassAvailable = emergencyBypassAvailable
        self.emergencyBypassCooldownMinutes = max(5, emergencyBypassCooldownMinutes)
        self.lastEmergencyBypassAt = lastEmergencyBypassAt
        self.accountabilityBuddyName = accountabilityBuddyName
        self.accountabilityBuddyContact = accountabilityBuddyContact
        self.accountabilityAutoNotifyOnDisable = accountabilityAutoNotifyOnDisable
    }

    public var enabledLayerCount: Int {
        [
            shortcutsAppLockEnabled,
            customizationLockEnabled,
            lockTargetAppDuringIntervention,
            uninstallLockEnabled,
            screenTimeSettingsLockEnabled
        ].filter { $0 }.count
    }
}

public struct NotificationConfig: Codable, Hashable, Sendable {
    public static let defaultTemplate = "You’ve been on ${appname} for ${duration}. Still following your intention?"

    public var dontGetLostEnabled: Bool
    public var dontGetLostDelayMinutes: Int
    public var dontGetLostTemplate: String
    public var fiftyPercentTimeLeftWarningEnabled: Bool
    public var persistentBannerMode: Bool
    public var bypassFocusMode: Bool
    public var disableAppleWatchMirroring: Bool
    public var autoDismissOnAppClose: Bool
    public var intentionReminderEnabled: Bool
    public var dynamicIslandTimerEnabled: Bool

    public init(
        dontGetLostEnabled: Bool = true,
        dontGetLostDelayMinutes: Int = 5,
        dontGetLostTemplate: String = NotificationConfig.defaultTemplate,
        fiftyPercentTimeLeftWarningEnabled: Bool = true,
        persistentBannerMode: Bool = false,
        bypassFocusMode: Bool = false,
        disableAppleWatchMirroring: Bool = true,
        autoDismissOnAppClose: Bool = true,
        intentionReminderEnabled: Bool = true,
        dynamicIslandTimerEnabled: Bool = true
    ) {
        self.dontGetLostEnabled = dontGetLostEnabled
        self.dontGetLostDelayMinutes = max(1, dontGetLostDelayMinutes)
        self.dontGetLostTemplate = dontGetLostTemplate
        self.fiftyPercentTimeLeftWarningEnabled = fiftyPercentTimeLeftWarningEnabled
        self.persistentBannerMode = persistentBannerMode
        self.bypassFocusMode = bypassFocusMode
        self.disableAppleWatchMirroring = disableAppleWatchMirroring
        self.autoDismissOnAppClose = autoDismissOnAppClose
        self.intentionReminderEnabled = intentionReminderEnabled
        self.dynamicIslandTimerEnabled = dynamicIslandTimerEnabled
    }

    public func renderDontGetLostMessage(appName: String, durationFormatted: String) -> String {
        dontGetLostTemplate
            .replacingOccurrences(of: "${appname}", with: appName)
            .replacingOccurrences(of: "${duration}", with: durationFormatted)
    }
}

// MARK: - App Icon Options (Bếp/Mèo Sakura Focus x OneSec)

public enum AppIconOption: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case sakuraCatFocus
    case sakuraEmblem
    case sakuraNight
    case oneSecClassic

    public var id: String { rawValue }

    /// `nil` indicates the primary default app icon in `Info.plist`.
    public var alternateIconName: String? {
        switch self {
        case .sakuraCatFocus: return nil
        case .sakuraEmblem: return "AppIconSakuraEmblem"
        case .sakuraNight: return "AppIconSakuraNight"
        case .oneSecClassic: return "AppIconOneSecClassic"
        }
    }

    public var appIconSetName: String {
        switch self {
        case .sakuraCatFocus: return "AppIcon"
        case .sakuraEmblem: return "AppIconSakuraEmblem"
        case .sakuraNight: return "AppIconSakuraNight"
        case .oneSecClassic: return "AppIconOneSecClassic"
        }
    }

    public var previewImageName: String {
        switch self {
        case .sakuraCatFocus: return "SakuraCatFocus"
        case .sakuraEmblem: return "AppIconSakuraEmblem"
        case .sakuraNight: return "AppIconSakuraNight"
        case .oneSecClassic: return "OneSecLogo"
        }
    }

    public var titleKey: String { "appIcon.\(rawValue).title" }
    public var subtitleKey: String { "appIcon.\(rawValue).subtitle" }

    public var isPro: Bool {
        switch self {
        case .sakuraCatFocus: return false
        case .sakuraEmblem, .sakuraNight, .oneSecClassic: return true
        }
    }
}

// MARK: - Stats, Attempt Metrics & Safari Rules

public struct AttemptEvent: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var appId: String
    public var timestamp: Date
    public var didContinue: Bool
    public var durationSeconds: TimeInterval
    public var estimatedSecondsSaved: TimeInterval

    public init(
        id: UUID = UUID(),
        appId: String,
        timestamp: Date = Date(),
        didContinue: Bool,
        durationSeconds: TimeInterval = 0,
        estimatedSecondsSaved: TimeInterval = 180
    ) {
        self.id = id
        self.appId = appId
        self.timestamp = timestamp
        self.didContinue = didContinue
        self.durationSeconds = max(0, durationSeconds)
        self.estimatedSecondsSaved = didContinue ? 0 : max(0, estimatedSecondsSaved)
    }
}

public struct DailyAttemptMetric: Codable, Identifiable, Hashable, Sendable {
    public var id: String { "\(appId)|\(Int(date.timeIntervalSince1970))" }
    public var date: Date
    public var appId: String
    public var openAttempts: Int
    public var preventedCount: Int
    public var continuedCount: Int
    public var estimatedTimeSavedSeconds: TimeInterval
    public var actualTimeSpentSeconds: TimeInterval
    public var mindfulMinutes: Double

    public init(
        date: Date,
        appId: String,
        openAttempts: Int = 0,
        preventedCount: Int = 0,
        continuedCount: Int = 0,
        estimatedTimeSavedSeconds: TimeInterval = 0,
        actualTimeSpentSeconds: TimeInterval = 0,
        mindfulMinutes: Double = 0
    ) {
        self.date = date
        self.appId = appId
        self.openAttempts = max(0, openAttempts)
        self.preventedCount = max(0, preventedCount)
        self.continuedCount = max(0, continuedCount)
        self.estimatedTimeSavedSeconds = max(0, estimatedTimeSavedSeconds)
        self.actualTimeSpentSeconds = max(0, actualTimeSpentSeconds)
        self.mindfulMinutes = max(0, mindfulMinutes)
    }
}

public struct StatsSummary: Codable, Hashable, Sendable {
    public var totalOpenAttempts: Int
    public var totalPrevented: Int
    public var totalContinued: Int
    public var estimatedTimeSavedSeconds: TimeInterval
    public var currentStreakDays: Int
    public var longestStreakDays: Int
    public var last24HoursAttempts: Int
    public var last24HoursTimeSpentSeconds: TimeInterval
    public var lastAppOpenedAt: Date?
    public var dailyMetrics: [DailyAttemptMetric]

    public var preventionRate: Double {
        guard totalOpenAttempts > 0 else { return 0 }
        return Double(totalPrevented) / Double(totalOpenAttempts)
    }

    public init(
        totalOpenAttempts: Int = 0,
        totalPrevented: Int = 0,
        totalContinued: Int = 0,
        estimatedTimeSavedSeconds: TimeInterval = 0,
        currentStreakDays: Int = 0,
        longestStreakDays: Int = 0,
        last24HoursAttempts: Int = 0,
        last24HoursTimeSpentSeconds: TimeInterval = 0,
        lastAppOpenedAt: Date? = nil,
        dailyMetrics: [DailyAttemptMetric] = []
    ) {
        self.totalOpenAttempts = totalOpenAttempts
        self.totalPrevented = totalPrevented
        self.totalContinued = totalContinued
        self.estimatedTimeSavedSeconds = estimatedTimeSavedSeconds
        self.currentStreakDays = currentStreakDays
        self.longestStreakDays = longestStreakDays
        self.last24HoursAttempts = last24HoursAttempts
        self.last24HoursTimeSpentSeconds = last24HoursTimeSpentSeconds
        self.lastAppOpenedAt = lastAppOpenedAt
        self.dailyMetrics = dailyMetrics
    }
}

public struct SafariSiteRule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var host: String
    public var isEnabled: Bool
    public var mode: InterventionMode
    public var allowedSubdomainsOrPaths: [String]
    public var reInterventionEnabled: Bool
    public var reInterventionSeconds: TimeInterval
    public var consumedVisibleSecondsToday: TimeInterval
    public var lastVisitedAt: Date?
    public var openAttemptsLast24h: Int
    public var isBlockedByActiveSession: Bool

    public init(
        id: UUID = UUID(),
        host: String,
        isEnabled: Bool = true,
        mode: InterventionMode = .immediate,
        allowedSubdomainsOrPaths: [String] = [],
        reInterventionEnabled: Bool = true,
        reInterventionSeconds: TimeInterval = 180,
        consumedVisibleSecondsToday: TimeInterval = 0,
        lastVisitedAt: Date? = nil,
        openAttemptsLast24h: Int = 0,
        isBlockedByActiveSession: Bool = false
    ) {
        self.id = id
        self.host = Self.normalizeHost(host)
        self.isEnabled = isEnabled
        self.mode = mode
        self.allowedSubdomainsOrPaths = allowedSubdomainsOrPaths
        self.reInterventionEnabled = reInterventionEnabled
        self.reInterventionSeconds = max(15, reInterventionSeconds)
        self.consumedVisibleSecondsToday = max(0, consumedVisibleSecondsToday)
        self.lastVisitedAt = lastVisitedAt
        self.openAttemptsLast24h = max(0, openAttemptsLast24h)
        self.isBlockedByActiveSession = isBlockedByActiveSession
    }

    public static func normalizeHost(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let url = URL(string: cleaned), let urlHost = url.host {
            cleaned = urlHost.lowercased()
        }
        if cleaned.hasPrefix("www.") {
            cleaned.removeFirst(4)
        }
        return cleaned
    }

    public func matches(url: URL) -> Bool {
        guard let urlHost = url.host?.lowercased() else { return false }
        let normalizedURLHost = Self.normalizeHost(urlHost)
        let hostMatches = normalizedURLHost == host || normalizedURLHost.hasSuffix("." + host)
        guard hostMatches else { return false }

        // Check allowlist exceptions (e.g. "studio.youtube.com" or "/shorts")
        let full = url.absoluteString.lowercased()
        for exception in allowedSubdomainsOrPaths {
            let token = exception.lowercased()
            if normalizedURLHost == token || full.contains(token) {
                return false
            }
        }
        return true
    }
}

// MARK: - Shield Display & Live Activity Models

public enum ActiveBlockingReason: Codable, Hashable, Sendable {
    case manualBlockSession(sessionName: String, remainingSeconds: TimeInterval, strict: Bool)
    case recurringSchedule(scheduleName: String, strict: Bool)
    case phoneFreeMorning(remainingSeconds: TimeInterval)
    case stepCountGoal(currentSteps: Int, goalSteps: Int)
    case locationRule(locationName: String)
    case nfcTag(tagName: String)
    case focusFilter(focusName: String)
    case adultDetox
    case reInterventionRequired(appName: String)
    case delayedGraceExpired(appName: String)
    case timeLimitExpired(appName: String)
}

public struct ShieldDisplayContent: Codable, Hashable, Sendable {
    public var title: String
    public var subtitle: String
    public var primaryButtonTitle: String
    public var secondaryButtonTitle: String?
    public var showsInterventionAction: Bool
    public var allowsPause: Bool
    public var reason: ActiveBlockingReason

    public init(
        title: String,
        subtitle: String,
        primaryButtonTitle: String,
        secondaryButtonTitle: String? = nil,
        showsInterventionAction: Bool,
        allowsPause: Bool,
        reason: ActiveBlockingReason
    ) {
        self.title = title
        self.subtitle = subtitle
        self.primaryButtonTitle = primaryButtonTitle
        self.secondaryButtonTitle = secondaryButtonTitle
        self.showsInterventionAction = showsInterventionAction
        self.allowsPause = allowsPause
        self.reason = reason
    }
}

public struct DynamicIslandTimerState: Codable, Hashable, Sendable {
    public var appId: String
    public var appName: String
    public var intentionEmoji: String?
    public var intentionText: String?
    public var startedAt: Date
    public var deadlineAt: Date?

    public init(
        appId: String,
        appName: String,
        intentionEmoji: String? = nil,
        intentionText: String? = nil,
        startedAt: Date = Date(),
        deadlineAt: Date? = nil
    ) {
        self.appId = appId
        self.appName = appName
        self.intentionEmoji = intentionEmoji
        self.intentionText = intentionText
        self.startedAt = startedAt
        self.deadlineAt = deadlineAt
    }
}
