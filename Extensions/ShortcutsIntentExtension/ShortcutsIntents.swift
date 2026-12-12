import AppIntents
import Foundation
import SharedKit

#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - App Entities

@available(iOS 16.0, *)
public struct TargetAppEntity: AppEntity, Identifiable, Sendable {
    public static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Target App")
    public static var defaultQuery = TargetAppEntityQuery()

    public let id: String
    public let displayName: String
    public let modeRaw: String
    public let openAttempts24h: Int

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(displayName)",
            subtitle: "\(openAttempts24h)× in 24h • \(modeRaw)"
        )
    }

    public init(id: String, displayName: String, modeRaw: String, openAttempts24h: Int) {
        self.id = id
        self.displayName = displayName
        self.modeRaw = modeRaw
        self.openAttempts24h = openAttempts24h
    }
}

@available(iOS 16.0, *)
public struct TargetAppEntityQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [String]) async throws -> [TargetAppEntity] {
        let repo = AppGroupRepository.shared
        return repo.targetAppConfigs()
            .filter { identifiers.contains($0.id) }
            .map { cfg in
                TargetAppEntity(
                    id: cfg.id,
                    displayName: cfg.displayName,
                    modeRaw: cfg.interventionMode.rawValue,
                    openAttempts24h: repo.openAttemptsLast24Hours(forAppId: cfg.id)
                )
            }
    }

    public func suggestedEntities() async throws -> [TargetAppEntity] {
        let repo = AppGroupRepository.shared
        return repo.targetAppConfigs()
            .filter { !$0.isHidden }
            .map { cfg in
                TargetAppEntity(
                    id: cfg.id,
                    displayName: cfg.displayName,
                    modeRaw: cfg.interventionMode.rawValue,
                    openAttempts24h: repo.openAttemptsLast24Hours(forAppId: cfg.id)
                )
            }
    }
}

@available(iOS 16.0, *)
public struct BlockSessionEntity: AppEntity, Identifiable, Sendable {
    public static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Block Session")
    public static var defaultQuery = BlockSessionEntityQuery()

    public let id: String
    public let name: String
    public let isStrict: Bool
    public let remainingFormatted: String

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: isStrict ? "Strict • \(remainingFormatted)" : "Flexible • \(remainingFormatted)"
        )
    }

    public init(id: String, name: String, isStrict: Bool, remainingFormatted: String) {
        self.id = id
        self.name = name
        self.isStrict = isStrict
        self.remainingFormatted = remainingFormatted
    }
}

@available(iOS 16.0, *)
public struct BlockSessionEntityQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [String]) async throws -> [BlockSessionEntity] {
        AppGroupRepository.shared.allBlockSessions()
            .filter { identifiers.contains($0.id.uuidString) }
            .map(Self.map)
    }

    public func suggestedEntities() async throws -> [BlockSessionEntity] {
        AppGroupRepository.shared.activeBlockSessions().map(Self.map)
    }

    private static func map(_ session: BlockSession) -> BlockSessionEntity {
        let mins = max(1, Int(session.remainingSeconds()) / 60)
        return BlockSessionEntity(
            id: session.id.uuidString,
            name: session.name,
            isStrict: session.isStrict,
            remainingFormatted: "\(mins)m left"
        )
    }
}

// MARK: - 1. CloseAppIntent

@available(iOS 16.0, *)
public struct CloseAppIntent: AppIntent {
    public static var title: LocalizedStringResource = "Log App Close (Intentional Switching)"
    public static var description = IntentDescription(
        "Records when a target app was closed so Intentional App Switching and Don't Get Lost timers stay accurate."
    )

    @Parameter(title: "App Identifier or Name")
    public var appIdentifier: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let repo = AppGroupRepository.shared
        let resolved = repo.targetAppConfig(forAppId: appIdentifier)?.id ?? appIdentifier
        repo.recordAppClosed(appId: resolved)
        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: resolved)
        return .result(value: "Closed \(resolved)")
    }
}

// MARK: - 2. OneSecIntent

@available(iOS 16.0, *)
public struct OneSecIntent: AppIntent {
    public static var title: LocalizedStringResource = "Trigger one sec Intervention"
    public static var description = IntentDescription(
        "Checks intentional switching, schedules, and triggers a Sakura breathing intervention for a target app."
    )
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "Target App")
    public var targetApp: TargetAppEntity?

    @Parameter(title: "Fallback App Identifier", default: "")
    public var appIdentifier: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let repo = AppGroupRepository.shared
        let appId = targetApp?.id ?? (appIdentifier.isEmpty ? "default" : appIdentifier)

        if repo.isWithinIntentionalSwitchingWindow(forAppId: appId) {
            return .result(value: true)
        }

        repo.pendingShieldRequestedAppId = appId
        if let url = DeepLinkRoute.intervene(appId: appId).url() {
            SharedStore.primary.set(url.absoluteString, forKey: "pendingShortcutDeepLinkURL")
        }
        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: appId)
        return .result(value: false)
    }
}

// MARK: - 3. OneSecFocusSessionIntent

@available(iOS 16.0, *)
public struct OneSecFocusSessionIntent: AppIntent {
    public static var title: LocalizedStringResource = "Start Focus Block Session"
    public static var description = IntentDescription(
        "Starts a new Sakura Focus Block Session for the specified duration (up to 200 hours)."
    )

    @Parameter(title: "Session Name", default: "Sakura Focus")
    public var sessionName: String

    @Parameter(title: "Duration (Minutes)", default: 45)
    public var durationMinutes: Int

    @Parameter(title: "Strict Mode (No Pause)", default: false)
    public var strictMode: Bool

    @Parameter(title: "Block All Apps Except Exemptions", default: false)
    public var blockAllApps: Bool

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<BlockSessionEntity> {
        let repo = AppGroupRepository.shared
        let clampedSeconds = min(
            BlockSession.maxManualDurationSeconds,
            max(60, TimeInterval(durationMinutes * 60))
        )
        let targetIds = repo.targetAppConfigs().filter(\.isEnabled).map(\.id)
        let session = BlockSession(
            name: sessionName.isEmpty ? "Sakura Focus" : sessionName,
            kind: .shortcut,
            scope: blockAllApps ? .blockAllWithExemptions : .blockSelected,
            strictness: strictMode ? .strict : .soft,
            status: .active,
            durationSeconds: clampedSeconds,
            startedAt: Date(),
            targetAppIds: targetIds
        )
        repo.saveBlockSession(session)

        let entity = BlockSessionEntity(
            id: session.id.uuidString,
            name: session.name,
            isStrict: session.isStrict,
            remainingFormatted: "\(max(1, Int(clampedSeconds / 60)))m"
        )
        return .result(value: entity)
    }
}

// MARK: - 4. ResolveTargetAppIntent

@available(iOS 16.0, *)
public struct ResolveTargetAppIntent: AppIntent {
    public static var title: LocalizedStringResource = "Resolve Configured Target App"
    public static var description = IntentDescription(
        "Resolves a configured app's current intervention mode, 24h attempts, and blocking status."
    )

    @Parameter(title: "App Name or Bundle ID")
    public var query: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<TargetAppEntity?> {
        let repo = AppGroupRepository.shared
        let lowered = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let match = repo.targetAppConfigs().first {
            $0.id.lowercased() == lowered
                || ($0.bundleIdentifier?.lowercased() == lowered)
                || $0.displayName.lowercased().contains(lowered)
        }
        guard let cfg = match else {
            return .result(value: nil)
        }
        let entity = TargetAppEntity(
            id: cfg.id,
            displayName: cfg.displayName,
            modeRaw: cfg.interventionMode.rawValue,
            openAttempts24h: repo.openAttemptsLast24Hours(forAppId: cfg.id)
        )
        return .result(value: entity)
    }
}

// MARK: - 5. ExportDataIntent

@available(iOS 16.0, *)
public struct ExportDataIntent: AppIntent {
    public static var title: LocalizedStringResource = "Export one sec × Sakura Data"
    public static var description = IntentDescription(
        "Exports stats, configured apps, block sessions, and recent intentions as JSON."
    )

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        struct ExportPayload: Codable {
            let exportedAt: Date
            let stats: StatsSummary
            let targetApps: [TargetAppConfig]
            let activeBlockSessions: [BlockSession]
            let recentIntentions: [IntentionEntry]
        }

        let repo = AppGroupRepository.shared
        let payload = ExportPayload(
            exportedAt: Date(),
            stats: repo.statsSummary(),
            targetApps: repo.targetAppConfigs(),
            activeBlockSessions: repo.activeBlockSessions(),
            recentIntentions: repo.recentIntentions(limit: 50)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = (try? encoder.encode(payload)) ?? Data()
        let json = String(data: data, encoding: .utf8) ?? "{}"
        return .result(value: json)
    }
}

// MARK: - Additional Matching AppIntents (Toggle, Query, Morning Countdown, Stop Dynamic Island)

@available(iOS 16.0, *)
public struct ToggleBlockSessionIntent: AppIntent {
    public static var title: LocalizedStringResource = "Toggle Active Block Session"

    @Parameter(title: "Session")
    public var session: BlockSessionEntity?

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let repo = AppGroupRepository.shared
        let target: BlockSession? = {
            if let session, let uuid = UUID(uuidString: session.id) {
                return repo.blockSession(id: uuid)
            }
            return repo.allBlockSessions().first { $0.status == .active || $0.status == .paused }
        }()

        if let existing = target {
            if existing.status == .active {
                if existing.allowsPause {
                    _ = repo.pauseBlockSession(id: existing.id)
                    return .result(value: "Paused \(existing.name)")
                }
                return .result(value: "\(existing.name) is Strict Mode and cannot be paused.")
            } else if existing.status == .paused {
                _ = repo.resumeBlockSession(id: existing.id)
                return .result(value: "Resumed \(existing.name)")
            }
        }

        let quick = BlockSession(
            name: "Sakura Quick Block",
            kind: .shortcut,
            scope: .blockSelected,
            strictness: .soft,
            durationSeconds: 30 * 60,
            targetAppIds: repo.targetAppConfigs().filter(\.isEnabled).map(\.id)
        )
        repo.saveBlockSession(quick)
        return .result(value: "Started Sakura Quick Block (30m)")
    }
}

@available(iOS 16.0, *)
public struct GetCurrentBlockSessionsAppIntent: AppIntent {
    public static var title: LocalizedStringResource = "Get Active Block Sessions"

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<[BlockSessionEntity]> {
        let active = AppGroupRepository.shared.activeBlockSessions().map { session in
            let mins = max(1, Int(session.remainingSeconds()) / 60)
            return BlockSessionEntity(
                id: session.id.uuidString,
                name: session.name,
                isStrict: session.isStrict,
                remainingFormatted: "\(mins)m left"
            )
        }
        return .result(value: active)
    }
}

@available(iOS 16.0, *)
public struct PhoneFreeMorningCountdown: AppIntent {
    public static var title: LocalizedStringResource = "Phone-Free Morning Remaining Time"

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let morning = AppGroupRepository.shared.phoneFreeMorningConfig
        guard morning.isBlockingActive(), let until = morning.activeUntil else {
            return .result(value: 0)
        }
        let minutes = max(0, Int(until.timeIntervalSinceNow / 60))
        SharedStore.primary.set(minutes, forKey: SharedDefaultsKey.awakeMorningCountdownAppIntent)
        return .result(value: minutes)
    }
}

@available(iOS 16.0, *)
public struct StopDynamicIslandIntent: AppIntent {
    public static var title: LocalizedStringResource = "Stop Dynamic Island Timer"

    public init() {}

    public func perform() async throws -> some IntentResult {
        SharedStore.primary.removeObject(forKey: SharedDefaultsKey.e4BlockSessionLiveActivity)
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            // Live Activity cleanup is coordinated with WidgetExtension ActivityAttributes via shared state.
            NotificationCenter.default.post(name: CrossProcessNotification.blockSessionsDidChange, object: nil)
        }
        #endif
        return .result()
    }
}

// MARK: - AppShortcutsProvider

@available(iOS 16.0, *)
public struct OneSecAppShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OneSecFocusSessionIntent(),
            phrases: [
                "Start focus block with \(.applicationName)",
                "Start Sakura Focus in \(.applicationName)"
            ],
            shortTitle: "Start Focus Block",
            systemImageName: "lock.shield.fill"
        )
        AppShortcut(
            intent: ToggleBlockSessionIntent(),
            phrases: [
                "Toggle block session in \(.applicationName)"
            ],
            shortTitle: "Toggle Focus Block",
            systemImageName: "pause.circle.fill"
        )
        AppShortcut(
            intent: ExportDataIntent(),
            phrases: [
                "Export data from \(.applicationName)"
            ],
            shortTitle: "Export Focus Data",
            systemImageName: "square.and.arrow.up"
        )
    }
}
