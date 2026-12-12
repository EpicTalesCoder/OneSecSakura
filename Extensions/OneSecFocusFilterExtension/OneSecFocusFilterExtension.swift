import AppIntents
import Foundation
import SharedKit

#if canImport(ManagedSettings)
import ManagedSettings
#endif

#if canImport(FamilyControls)
import FamilyControls
#endif

@available(iOS 16.0, *)
public enum FocusFilterModeParameter: String, AppEnum, CaseIterable {
    case blockCompletely
    case extraLongIntervention
    case standardIntervention
    case allowWithoutIntervention

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Focus Behavior")
    }

    public static var caseDisplayRepresentations: [FocusFilterModeParameter: DisplayRepresentation] {
        [
            .blockCompletely: DisplayRepresentation(
                title: "Block Selected Apps Completely",
                subtitle: "Strict Screen Time shield while Focus is active"
            ),
            .extraLongIntervention: DisplayRepresentation(
                title: "Extra-Long Intervention",
                subtitle: "Add extra breathing seconds while Focus is active"
            ),
            .standardIntervention: DisplayRepresentation(
                title: "Standard Intervention",
                subtitle: "Use default per-app intervention settings"
            ),
            .allowWithoutIntervention: DisplayRepresentation(
                title: "Allow Without Intervention",
                subtitle: "Pause interventions during this Focus mode"
            )
        ]
    }

    public var domainBehavior: FocusFilterBehavior {
        switch self {
        case .blockCompletely: return .blockCompletely
        case .extraLongIntervention: return .extraLongIntervention
        case .standardIntervention: return .standardIntervention
        case .allowWithoutIntervention: return .allowWithoutIntervention
        }
    }
}

@available(iOS 16.0, *)
public struct OneSecSetFocusFilterIntent: SetFocusFilterIntent {
    public static var title: LocalizedStringResource = "Configure one sec × Sakura"
    public static var description: IntentDescription? = IntentDescription(
        "Automatically block distracting apps or extend breathing interventions when this iOS Focus mode is active."
    )

    @Parameter(title: "Focus Label", default: "Work Focus")
    public var focusName: String

    @Parameter(title: "Behavior", default: .extraLongIntervention)
    public var behavior: FocusFilterModeParameter

    @Parameter(title: "Extra Breathing Seconds", default: 15)
    public var extraDurationSeconds: Int

    @Parameter(title: "Apply Only to Target App IDs (comma-separated, empty = all)", default: "")
    public var targetAppIdsCSV: String

    @Parameter(title: "Filter Active", default: true)
    public var isEnabled: Bool

    public var displayRepresentation: DisplayRepresentation {
        let subtitle = isEnabled
            ? "\(behavior.rawValue) • +\(extraDurationSeconds)s"
            : "Disabled"
        return DisplayRepresentation(title: "\(focusName)", subtitle: "\(subtitle)")
    }

    public init() {}

    public func perform() async throws -> some IntentResult {
        let repository = AppGroupRepository.shared
        let now = Date()

        let parsedAppIds = targetAppIdsCSV
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var rules = repository.focusFilterRules
        let normalizedName = focusName.trimmingCharacters(in: .whitespacesAndNewlines)
        let ruleName = normalizedName.isEmpty ? "Focus" : normalizedName

        let updatedRule = FocusFilterRule(
            id: rules.first(where: { $0.focusName.caseInsensitiveCompare(ruleName) == .orderedSame })?.id ?? UUID(),
            focusName: ruleName,
            focusIdentifier: "focus.\(ruleName.lowercased().replacingOccurrences(of: " ", with: "-"))",
            behavior: behavior.domainBehavior,
            extraDurationSeconds: TimeInterval(max(0, extraDurationSeconds)),
            targetAppIds: parsedAppIds,
            isActive: isEnabled,
            updatedAt: now
        )

        if let existingIndex = rules.firstIndex(where: {
            $0.id == updatedRule.id || $0.focusName.caseInsensitiveCompare(ruleName) == .orderedSame
        }) {
            rules[existingIndex] = updatedRule
        } else {
            rules.append(updatedRule)
        }

        repository.focusFilterRules = rules

        let store = SharedStore.primary
        store.set(isEnabled && behavior == .blockCompletely, forKey: SharedDefaultsKey.blockedByFocusFilter)
        store.set(isEnabled && behavior == .allowWithoutIntervention, forKey: SharedDefaultsKey.allowedByFocusFilter)
        store.set(now, forKey: SharedDefaultsKey.blockOverviewLastFocusFilterSession)

        applyFocusManagedSettings(rules: rules)
        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: updatedRule.id)

        return .result()
    }

    private func applyFocusManagedSettings(rules: [FocusFilterRule]) {
        #if canImport(ManagedSettings) && canImport(FamilyControls)
        let managedStore = ManagedSettingsStore(named: .init("focusFilter"))
        let blockingRules = rules.filter { $0.isActive && $0.behavior == .blockCompletely }

        guard !blockingRules.isEmpty else {
            managedStore.clearAllSettings()
            return
        }

        let configs = AppGroupRepository.shared.targetAppConfigs()
        var tokens = Set<ApplicationToken>()

        for rule in blockingRules {
            let targets = rule.targetAppIds.isEmpty
                ? configs.filter(\.isEnabled)
                : configs.filter { rule.targetAppIds.contains($0.id) || ($0.bundleIdentifier.map(rule.targetAppIds.contains) ?? false) }

            for cfg in targets {
                if let data = cfg.screenTimeTokenData,
                   let token = (try? JSONDecoder().decode(ApplicationToken.self, from: data))
                    ?? (try? PropertyListDecoder().decode(ApplicationToken.self, from: data)) {
                    tokens.insert(token)
                }
            }
        }

        if !tokens.isEmpty {
            managedStore.shield.applications = tokens
        } else if blockingRules.contains(where: { $0.targetAppIds.isEmpty }) {
            managedStore.shield.applicationCategories = .all()
        }
        #endif
    }
}

@available(iOS 16.0, *)
@main
public struct OneSecFocusFilterExtension: AppIntentsExtension {
    public init() {}
}
