import Foundation
import OneSecSakura
import SharedKit
import XCTest

final class OneSecSakuraTests: XCTestCase {
    private var suiteNames: [String] = []

    override func tearDown() {
        super.tearDown()
        for suite in suiteNames {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        suiteNames.removeAll()
    }

    private func makeIsolatedStore(suffix: String) -> SharedStore {
        let suiteName = "wtf.onesecsakura.tests.\(UUID().uuidString).\(suffix)"
        suiteNames.append(suiteName)
        let defaults = UserDefaults(suiteName: suiteName)!
        return SharedStore(suite: .primary, customDefaults: defaults)
    }

    private func makeIsolatedRepository() -> AppGroupRepository {
        AppGroupRepository(
            primaryStore: makeIsolatedStore(suffix: "primary"),
            reInterventionStore: makeIsolatedStore(suffix: "reintervention"),
            journalingStore: makeIsolatedStore(suffix: "journaling")
        )
    }

    // MARK: - 1. DomainModels Tests

    func testBlockSessionClampsManualDurationTo200Hours() {
        let overLimit = BlockSession(
            name: "Deep Work",
            kind: .manual,
            scope: .blockSelected,
            strictness: .soft,
            durationSeconds: TimeInterval(250 * 3600)
        )
        XCTAssertEqual(overLimit.durationSeconds, BlockSession.maxManualDurationSeconds)
        XCTAssertTrue(overLimit.allowsPause)
        XCTAssertFalse(overLimit.isStrict)

        let underLimit = BlockSession(
            name: "Micro Focus",
            kind: .manual,
            durationSeconds: 10
        )
        XCTAssertEqual(underLimit.durationSeconds, 60)
    }

    func testSafariSiteRuleNormalizationAndAllowlistMatching() throws {
        let rule = SafariSiteRule(
            host: "https://www.YouTube.com/watch?v=123",
            allowedSubdomainsOrPaths: ["studio.youtube.com", "/education"]
        )
        XCTAssertEqual(rule.host, "youtube.com")

        let mainFeed = try XCTUnwrap(URL(string: "https://m.youtube.com/feed/subscriptions"))
        let studioURL = try XCTUnwrap(URL(string: "https://studio.youtube.com/channel/UC123"))
        let eduPathURL = try XCTUnwrap(URL(string: "https://www.youtube.com/education/course"))

        XCTAssertTrue(rule.matches(url: mainFeed))
        XCTAssertFalse(rule.matches(url: studioURL))
        XCTAssertFalse(rule.matches(url: eduPathURL))
    }

    func testInterventionExercisesAndGuidedPatternsCompleteness() {
        XCTAssertGreaterThanOrEqual(InterventionExerciseType.allCases.count, 27)
        XCTAssertEqual(GuidedBreathingPattern.allCases.count, 9)
        XCTAssertTrue(InterventionExerciseType.breathing.isFreeTierIncluded)
        XCTAssertFalse(InterventionExerciseType.math.isFreeTierIncluded)
    }

    func testNotificationConfigTokenReplacement() {
        let config = NotificationConfig()
        let formatted = config.renderDontGetLostMessage(appName: "Instagram", durationFormatted: "5m")
        XCTAssertTrue(formatted.contains("Instagram"))
        XCTAssertTrue(formatted.contains("5m"))
        XCTAssertFalse(formatted.contains("${appname}"))
        XCTAssertFalse(formatted.contains("${duration}"))
    }

    // MARK: - 2. AppGroupRepository Tests

    func testRepositoryTargetAppsAndOpenAttemptsTracking() {
        let repo = makeIsolatedRepository()
        let instagram = TargetAppConfig(
            id: "com.burbn.instagram",
            displayName: "Instagram",
            bundleIdentifier: "com.burbn.instagram",
            urlScheme: "instagram://",
            reInterventionEnabled: true,
            reInterventionIntervalMinutes: 5,
            intentionalSwitchingWindowSeconds: 45
        )
        repo.upsertTargetAppConfig(instagram)

        XCTAssertEqual(repo.configuredAppCount, 1)
        XCTAssertEqual(repo.targetAppConfig(forAppId: "com.burbn.instagram")?.displayName, "Instagram")

        let now = Date()
        repo.recordPreventedAttempt(appId: instagram.id, estimatedSecondsSaved: 180, at: now.addingTimeInterval(-120))
        repo.recordOpenAttempt(appId: instagram.id, didContinue: true, durationSeconds: 300, at: now.addingTimeInterval(-60))

        XCTAssertEqual(repo.openAttemptsLast24Hours(forAppId: instagram.id, at: now), 2)
        XCTAssertEqual(repo.timeSpentLast24Hours(forAppId: instagram.id, at: now), 300, accuracy: 0.1)

        let stats = repo.statsSummary(at: now)
        XCTAssertEqual(stats.totalOpenAttempts, 2)
        XCTAssertEqual(stats.totalPrevented, 1)
        XCTAssertEqual(stats.totalContinued, 1)
        XCTAssertEqual(stats.estimatedTimeSavedSeconds, 180, accuracy: 0.1)
    }

    func testRepositorySoftVsStrictBlockPauseResume() {
        let repo = makeIsolatedRepository()
        let start = Date()
        let softSession = BlockSession(
            name: "Soft Block",
            scope: .blockSelected,
            strictness: .soft,
            durationSeconds: 1800,
            startedAt: start,
            targetAppIds: ["com.burbn.instagram"]
        )
        let strictSession = BlockSession(
            name: "Strict Block",
            scope: .blockSelected,
            strictness: .strict,
            durationSeconds: 1800,
            startedAt: start,
            targetAppIds: ["com.zhiliaoapp.musically"]
        )
        repo.saveBlockSession(softSession)
        repo.saveBlockSession(strictSession)

        XCTAssertTrue(repo.isAppCurrentlyBlocked("com.burbn.instagram", at: start.addingTimeInterval(10)))
        XCTAssertNotNil(repo.pauseBlockSession(id: softSession.id, at: start.addingTimeInterval(30)))
        XCTAssertFalse(repo.isAppCurrentlyBlocked("com.burbn.instagram", at: start.addingTimeInterval(40)))

        XCTAssertNotNil(repo.resumeBlockSession(id: softSession.id, at: start.addingTimeInterval(60)))
        XCTAssertTrue(repo.isAppCurrentlyBlocked("com.burbn.instagram", at: start.addingTimeInterval(70)))

        // Strict block cannot be paused
        XCTAssertNil(repo.pauseBlockSession(id: strictSession.id, at: start.addingTimeInterval(30)))
        XCTAssertTrue(repo.isAppCurrentlyBlocked("com.zhiliaoapp.musically", at: start.addingTimeInterval(40)))
    }

    func testRepositoryReInterventionAndIntentionalSwitching() {
        let repo = makeIsolatedRepository()
        let app = TargetAppConfig(
            id: "com.atebits.Tweetie2",
            displayName: "X",
            interventionMode: .intentionalSwitch,
            intentionalSwitchingWindowSeconds: 60
        )
        repo.upsertTargetAppConfig(app)

        let t0 = Date()
        repo.recordAppClosed(appId: app.id, at: t0)
        XCTAssertTrue(repo.isWithinIntentionalSwitchingWindow(forAppId: app.id, at: t0.addingTimeInterval(30)))
        XCTAssertFalse(repo.isWithinIntentionalSwitchingWindow(forAppId: app.id, at: t0.addingTimeInterval(90)))

        repo.setReInterventionDeadline(t0.addingTimeInterval(120), forAppId: app.id)
        XCTAssertFalse(repo.shouldShowReInterventionShield(forAppId: app.id, at: t0.addingTimeInterval(60)))
        XCTAssertTrue(repo.shouldShowReInterventionShield(forAppId: app.id, at: t0.addingTimeInterval(125)))

        repo.clearReInterventionDeadline(forAppId: app.id)
        XCTAssertFalse(repo.shouldShowReInterventionShield(forAppId: app.id, at: t0.addingTimeInterval(125)))
    }

    // MARK: - 3. StoreKitManager Tests (Free 1-App Limit vs Pro)

    @MainActor
    func testStoreKitFreeLimitVsProEntitlements() {
        XCTAssertEqual(OneSecProductID.allIdentifiers.count, 7)
        XCTAssertEqual(StoreKitManager.freeAppLimit, 1)

        let manager = StoreKitManager(store: makeIsolatedStore(suffix: "storekit"), startObserving: false)
        manager.setDebugProOverride(false)

        XCTAssertFalse(manager.hasProAccess)
        XCTAssertTrue(manager.canAddTargetApp(currentCount: 0))
        XCTAssertFalse(manager.canAddTargetApp(currentCount: 1))
        XCTAssertTrue(manager.isExerciseUnlocked(.breathing))
        XCTAssertFalse(manager.isExerciseUnlocked(.journaling))
        XCTAssertTrue(manager.isModeUnlocked(.immediate, currentAppCount: 1))
        XCTAssertFalse(manager.isModeUnlocked(.alwaysAsk, currentAppCount: 1))
        XCTAssertTrue(manager.isAppIconUnlocked(.sakuraCatFocus))
        XCTAssertFalse(manager.isAppIconUnlocked(.sakuraNight))
        XCTAssertFalse(manager.isUnlocked(.strictBlocking))

        // Unlock Pro
        manager.setDebugProOverride(true)
        XCTAssertTrue(manager.hasProAccess)
        XCTAssertEqual(manager.proAccessSource, .debugOverride)
        XCTAssertTrue(manager.canAddTargetApp(currentCount: 10))
        XCTAssertTrue(manager.isExerciseUnlocked(.journaling))
        XCTAssertTrue(manager.isModeUnlocked(.alwaysAsk, currentAppCount: 10))
        XCTAssertTrue(manager.isAppIconUnlocked(.sakuraNight))
        XCTAssertTrue(manager.isUnlocked(.strictBlocking))
    }

    // MARK: - 4. DeepLinkRouter & DeepLinkRoute Tests

    @MainActor
    func testDeepLinkParsingAndRouterState() throws {
        let sessionId = UUID()
        let interveneURL = try XCTUnwrap(URL(string: "onesec://intervene?appId=com.burbn.instagram"))
        let blockURL = try XCTUnwrap(URL(string: "onesec26://show-block-session?id=\(sessionId.uuidString)"))
        let lengoURL = try XCTUnwrap(URL(string: "onesec://integrations/lengo"))
        let gaadURL = try XCTUnwrap(URL(string: "onesec://gaad2023"))
        let safariURL = try XCTUnwrap(URL(string: "onesec://safari-intervene?url=https%3A%2F%2Freddit.com"))
        let readingURL = try XCTUnwrap(URL(string: "onesec://reading-list?url=https%3A%2F%2Fswift.org"))
        let journalURL = try XCTUnwrap(URL(string: "onesec26://morning-journal"))
        let invalidURL = try XCTUnwrap(URL(string: "https://example.com/intervene"))

        XCTAssertEqual(DeepLinkRoute.parse(interveneURL), .intervene(appId: "com.burbn.instagram"))
        XCTAssertEqual(DeepLinkRoute.parse(blockURL), .showBlockSession(id: sessionId))
        XCTAssertEqual(DeepLinkRoute.parse(lengoURL), .integrationsLengo)
        XCTAssertEqual(DeepLinkRoute.parse(gaadURL), .gaad2023)
        XCTAssertEqual(DeepLinkRoute.parse(morningJournalURLOrNil(journalURL)), .morningJournal)
        XCTAssertNil(DeepLinkRoute.parse(invalidURL))

        let repo = makeIsolatedRepository()
        let router = DeepLinkRouter(repository: repo)

        XCTAssertTrue(router.handle(safariURL))
        XCTAssertEqual(router.pendingTargetApp?.websiteHost, "reddit.com")
        XCTAssertEqual(router.activeRoute, .safariIntervene(url: URL(string: "https://reddit.com")!))

        XCTAssertTrue(router.handle(readingURL))
        XCTAssertTrue(repo.healthyAlternatives().contains(where: { $0.category == .readingList && $0.urlSchemeOrIdentifier == "https://swift.org" }))

        XCTAssertFalse(router.handle(invalidURL))
        router.clearActiveRoute()
        XCTAssertNil(router.activeRoute)
    }

    private func morningJournalURLOrNil(_ url: URL) -> URL { url }

    // MARK: - 5. L10n Tests

    func testLocalizationKeysAndLanguageSwitching() {
        let original = L10n.currentLanguage
        defer { L10n.currentLanguage = original }

        L10n.currentLanguage = .english
        XCTAssertEqual(L10n.currentLanguageCode, "en")
        XCTAssertFalse(L10n.Branding.appTitle.isEmpty)
        XCTAssertFalse(L10n.Tabs.overview.isEmpty)
        XCTAssertFalse(L10n.Paywall.upgradeCTA.isEmpty)
        XCTAssertTrue(L10n.Shield.interventionRequired(appName: "Instagram").contains("Instagram"))

        L10n.currentLanguage = .vietnamese
        XCTAssertEqual(L10n.currentLanguageCode, "vi")
        XCTAssertFalse(L10n.Notifications.dontGetLostTitle.isEmpty)
        XCTAssertTrue(L10n.Shield.stepProgressSubtitle(current: 1200, goal: 5000).contains("1200"))
    }
}
