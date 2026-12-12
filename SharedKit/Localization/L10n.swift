import Foundation

// MARK: - App Language Preference

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case system
    case english = "en"
    case vietnamese = "vi"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return L10n.tr("settings.language.system", defaultValue: "System Default")
        case .english: return "English"
        case .vietnamese: return "Tiếng Việt"
        }
    }
}

// MARK: - Localization Namespace

public enum L10n {
    private static var preferredBundle: Bundle {
        let baseBundle = resourceBundle
        guard let code = currentLanguageCode,
              code != AppLanguage.system.rawValue,
              let path = baseBundle.path(forResource: code, ofType: "lproj"),
              let langBundle = Bundle(path: path) else {
            return baseBundle
        }
        return langBundle
    }

    private static var resourceBundle: Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle.main
        #endif
    }

    public static var currentLanguageCode: String? {
        get { SharedStore.primary.string(forKey: SharedDefaultsKey.selectedLanguageCode) }
        set { SharedStore.primary.set(newValue, forKey: SharedDefaultsKey.selectedLanguageCode) }
    }

    public static var currentLanguage: AppLanguage {
        get {
            guard let code = currentLanguageCode else { return .system }
            return AppLanguage(rawValue: code) ?? .system
        }
        set {
            currentLanguageCode = newValue == .system ? nil : newValue.rawValue
        }
    }

    public static func tr(_ key: String, defaultValue: String? = nil) -> String {
        let bundle = preferredBundle
        let fallback = defaultValue ?? key
        let localized = bundle.localizedString(forKey: key, value: fallback, table: "Localizable")
        return localized
    }

    public static func tr(_ key: String, defaultValue: String? = nil, _ args: CVarArg...) -> String {
        let format = tr(key, defaultValue: defaultValue)
        return String(format: format, locale: Locale.current, arguments: args)
    }

    // MARK: - Branding (Bếp/Mèo Sakura × one sec)

    public enum Branding {
        public static var appTitle: String { tr("brand.app_title", defaultValue: "one sec × Bếp Mèo Sakura") }
        public static var mascotName: String { tr("brand.mascot_name", defaultValue: "Mèo Sakura") }
        public static var tagline: String { tr("brand.tagline", defaultValue: "Pause with Sakura, reclaim your focus.") }
        public static var madeWithLove: String { tr("brand.made_with_love", defaultValue: "Crafted with love by Bếp Mèo Sakura") }
    }

    // MARK: - Tabs

    public enum Tabs {
        public static var overview: String { tr("tab.overview", defaultValue: "Overview") }
        public static var block: String { tr("tab.block", defaultValue: "Block") }
        public static var customize: String { tr("tab.customize", defaultValue: "Customize") }
        public static var stats: String { tr("tab.stats", defaultValue: "Stats") }
        public static var tips: String { tr("tab.tips", defaultValue: "Tips") }
        public static var settings: String { tr("tab.settings", defaultValue: "Settings") }
        public static var account: String { tr("tab.account", defaultValue: "Account") }
    }

    // MARK: - Shield Copy

    public enum Shield {
        public static func interventionRequired(appName: String) -> String {
            tr("shield.title.intervention_required", defaultValue: "Intervention required to unlock %@", appName)
        }
        public static func goThroughIntervention(appName: String) -> String {
            tr("shield.subtitle.go_through_intervention", defaultValue: "Go through an intervention to unlock %@", appName)
        }
        public static func reInterventionNeeded(appName: String) -> String {
            tr("shield.subtitle.reintervention_needed", defaultValue: "You’ll need to go through another intervention to unlock %@ again.", appName)
        }
        public static func blockedByMorning(appName: String) -> String {
            tr("shield.title.phone_free_morning", defaultValue: "%@ is blocked right after waking up.", appName)
        }
        public static var blockedByFocus: String { tr("shield.title.blocked_by_focus", defaultValue: "Blocked by Focus") }
        public static var blockedByLocation: String { tr("shield.title.blocked_by_location", defaultValue: "Blocked by Location") }
        public static var blockedByNFC: String { tr("shield.title.blocked_by_nfc", defaultValue: "Blocked by NFC Tag") }
        public static var blockedByStepGoal: String { tr("shield.title.blocked_by_steps", defaultValue: "Step goal not reached yet") }
        public static var blockedByAdultDetox: String { tr("shield.title.blocked_by_adult_detox", defaultValue: "Blocked by Adult Content Detox") }
        public static var allAppsBlocked: String { tr("shield.title.all_apps_blocked", defaultValue: "All apps are blocked.") }
        public static var youAgain: String { tr("shield.title.you_again", defaultValue: "You again?") }
        public static var beHonest: String { tr("shield.subtitle.be_honest", defaultValue: "Be honest with yourself.") }
        public static var lessScreentime: String { tr("shield.subtitle.less_screentime", defaultValue: "Less screentime looks good on you") }
        public static var openOneSec: String { tr("shield.action.open_one_sec", defaultValue: "Open one sec") }
        public static var allowPause: String { tr("shield.action.allow_pause", defaultValue: "Allow Pause") }
        public static var closeTab: String { tr("shield.action.close_tab", defaultValue: "Close tab") }
        public static func dontWantToOpen(appName: String) -> String {
            tr("shield.action.dont_want_to_open", defaultValue: "I don’t want to open %@", appName)
        }
        public static func saveAndContinue(appName: String) -> String {
            tr("shield.action.save_and_continue", defaultValue: "Save and Continue to %@", appName)
        }
        public static func continueTo(appName: String) -> String {
            tr("shield.action.continue_to", defaultValue: "Continue to %@", appName)
        }
        public static func spentTime(duration: String, appName: String) -> String {
            tr("shield.subtitle.spent_time", defaultValue: "You’ve spent %@ on %@.", duration, appName)
        }
        public static func stepProgressSubtitle(current: Int, goal: Int) -> String {
            tr("shield.subtitle.step_progress", defaultValue: "%lld / %lld steps completed today.", current, goal)
        }
        public static func blockSessionRemaining(sessionName: String, remaining: String) -> String {
            tr("shield.subtitle.block_session_remaining", defaultValue: "%@ • %@ remaining", sessionName, remaining)
        }
    }

    // MARK: - Notifications

    public enum Notifications {
        public static var dontGetLostTitle: String {
            tr("notifications.dont_get_lost.title", defaultValue: "“Don’t Get Lost” Notifications")
        }
        public static var stillFollowingIntention: String {
            tr("notifications.dont_get_lost.still_following", defaultValue: "Still following your intention?")
        }
        public static func fiftyPercentWarning(remaining: String) -> String {
            tr("notifications.fifty_percent_warning", defaultValue: "🚨 Only %@ remaining…", remaining)
        }
        public static var tapToContinue: String {
            tr("notifications.tap_to_continue", defaultValue: "Tap notification to continue")
        }
    }

    // MARK: - Paywall & Tier

    public enum Paywall {
        public static var freeTierName: String { tr("tier.free", defaultValue: "one sec free") }
        public static var proTierName: String { tr("tier.pro", defaultValue: "one sec pro") }
        public static var upgradeCTA: String { tr("paywall.upgrade_cta", defaultValue: "Unlock one sec pro") }
        public static var restorePurchases: String { tr("paywall.restore", defaultValue: "Restore Purchases") }
        public static var studentDiscount: String { tr("paywall.student_discount", defaultValue: "50% Student Discount & Scholarships") }
    }
}
