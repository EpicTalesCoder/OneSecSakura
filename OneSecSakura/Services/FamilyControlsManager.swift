import Combine
import Foundation
import SharedKit

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
#endif

// MARK: - FamilyControlsAuthorizationState

public enum FamilyControlsAuthorizationState: String, Codable, Sendable {
    case notDetermined
    case denied
    case approved
    case unavailableSimulator
}

// MARK: - FamilySelectionScope

public enum FamilySelectionScope: Hashable, Sendable {
    case global
    case targetApp(appId: String)
    case reIntervention(appId: String)
    case blockSession(sessionId: UUID)
    case recurringSchedule(scheduleId: UUID)
    case phoneFreeMorning
    case stepCountGoal
    case locationBlock(locationId: UUID)
    case nfcBlock(nfcId: UUID)
    case adultDetox
    case focusFilter(ruleId: UUID)

    public var storageKey: String {
        switch self {
        case .global:
            return "fc.selection.global"
        case .targetApp(let appId):
            return "fc.selection.target.\(appId)"
        case .reIntervention(let appId):
            return "fc.selection.reintervention.\(appId)"
        case .blockSession(let sessionId):
            return "fc.selection.blockSession.\(sessionId.uuidString)"
        case .recurringSchedule(let scheduleId):
            return "fc.selection.recurring.\(scheduleId.uuidString)"
        case .phoneFreeMorning:
            return "fc.selection.phoneFreeMorning"
        case .stepCountGoal:
            return "fc.selection.stepCountGoal"
        case .locationBlock(let locationId):
            return "fc.selection.location.\(locationId.uuidString)"
        case .nfcBlock(let nfcId):
            return "fc.selection.nfc.\(nfcId.uuidString)"
        case .adultDetox:
            return "fc.selection.adultDetox"
        case .focusFilter(let ruleId):
            return "fc.selection.focus.\(ruleId.uuidString)"
        }
    }
}

public struct FamilySelectionSummary: Codable, Equatable, Sendable {
    public var applicationCount: Int
    public var categoryCount: Int
    public var webDomainCount: Int

    public var isEmpty: Bool {
        applicationCount == 0 && categoryCount == 0 && webDomainCount == 0
    }

    public var totalItemCount: Int {
        applicationCount + categoryCount + webDomainCount
    }

    public init(applicationCount: Int = 0, categoryCount: Int = 0, webDomainCount: Int = 0) {
        self.applicationCount = max(0, applicationCount)
        self.categoryCount = max(0, categoryCount)
        self.webDomainCount = max(0, webDomainCount)
    }
}

// MARK: - FamilyControlsManager

@MainActor
public final class FamilyControlsManager: ObservableObject {
    @Published public private(set) var authorizationState: FamilyControlsAuthorizationState = .notDetermined
    @Published public private(set) var isStrictBlockActive: Bool = false
    @Published public private(set) var lastAuthorizationError: String?
    @Published public private(set) var selectionRevision: Int = 0

    private let store: SharedStore
    private let repository: AppGroupRepository
    private var cancellables = Set<AnyCancellable>()

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    public init(
        store: SharedStore = .primary,
        repository: AppGroupRepository = .shared
    ) {
        self.store = store
        self.repository = repository
        refreshAuthorizationStatus()
        refreshStrictBlockState()
        observeAuthorizationChanges()
    }

    // MARK: - Authorization

    public var isAuthorized: Bool {
        authorizationState == .approved || authorizationState == .unavailableSimulator
    }

    public var hasSystemAuthorization: Bool {
        #if canImport(FamilyControls) && !targetEnvironment(simulator)
        return AuthorizationCenter.shared.authorizationStatus == .approved
        #else
        return false
        #endif
    }

    public func refreshAuthorizationStatus() {
        #if canImport(FamilyControls)
        #if targetEnvironment(simulator)
        let status = AuthorizationCenter.shared.authorizationStatus
        switch status {
        case .approved:
            authorizationState = .approved
        case .denied:
            authorizationState = .denied
        case .notDetermined:
            // Simulator allows local testing fallback unless explicitly denied
            authorizationState = store.bool(forKey: "fc.simulator.authorized", default: false)
                ? .approved
                : .notDetermined
        @unknown default:
            authorizationState = .notDetermined
        }
        #else
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved:
            authorizationState = .approved
        case .denied:
            authorizationState = .denied
        case .notDetermined:
            authorizationState = .notDetermined
        @unknown default:
            authorizationState = .notDetermined
        }
        #endif
        #else
        authorizationState = .unavailableSimulator
        #endif
    }

    @discardableResult
    public func requestAuthorization() async -> FamilyControlsAuthorizationState {
        lastAuthorizationError = nil
        #if canImport(FamilyControls)
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            refreshAuthorizationStatus()
        } catch {
            #if targetEnvironment(simulator)
            // Graceful fallback for Simulator builds lacking com.apple.developer.family-controls entitlement
            store.set(true, forKey: "fc.simulator.authorized")
            authorizationState = .unavailableSimulator
            lastAuthorizationError = error.localizedDescription
            #else
            lastAuthorizationError = error.localizedDescription
            refreshAuthorizationStatus()
            #endif
        }
        #else
        authorizationState = .unavailableSimulator
        #endif
        return authorizationState
    }

    public func revokeAuthorizationIfAllowed() async -> Bool {
        refreshStrictBlockState()
        guard !isStrictBlockActive else {
            lastAuthorizationError = L10n.tr(
                "strict_block.cannot_revoke_screen_time",
                defaultValue: "Screen Time authorization cannot be revoked while a Strict Block is active."
            )
            return false
        }

        #if canImport(FamilyControls)
        #if targetEnvironment(simulator)
        store.set(false, forKey: "fc.simulator.authorized")
        #endif
        AuthorizationCenter.shared.revokeAuthorization { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                if case .failure(let error) = result {
                    self.lastAuthorizationError = error.localizedDescription
                }
                self.refreshAuthorizationStatus()
            }
        }
        #endif
        refreshAuthorizationStatus()
        return true
    }

    // MARK: - Strict Block Enforcement

    @discardableResult
    public func refreshStrictBlockState(at date: Date = Date()) -> Bool {
        let hasStrictManual = repository.activeBlockSessions(at: date).contains { $0.isStrict }
        let hasStrictRecurring = repository.recurringBlockSchedules.contains {
            $0.strictness == .strict && $0.isActive(at: date)
        }
        let hasStrictLocation = repository.locationBlockConfigs.contains {
            $0.strictness == .strict && $0.isBlockingActive
        }
        let hasStrictNFC = repository.nfcBlockConfigs.contains {
            $0.strictness == .strict && $0.isBlockActive
        }
        let hasStrictStep = repository.stepCountBlockConfig.strictness == .strict
            && repository.stepCountBlockConfig.isBlockingActive
        let hasStrictDetox = repository.adultDetoxConfig.strictness == .strict
            && repository.adultDetoxConfig.isLocked(at: date)

        let active = hasStrictManual
            || hasStrictRecurring
            || hasStrictLocation
            || hasStrictNFC
            || hasStrictStep
            || hasStrictDetox

        isStrictBlockActive = active
        store.set(active, forKey: SharedDefaultsKey.blockingNoMercy)
        return active
    }

    public func canModifyTargetOrBlockSelection(for scope: FamilySelectionScope, at date: Date = Date()) -> Bool {
        refreshStrictBlockState(at: date)
        switch scope {
        case .blockSession(let id):
            if let session = repository.blockSession(id: id), session.isStrict && session.isCurrentlyActive(at: date) {
                return false
            }
            return true
        case .recurringSchedule(let id):
            if let schedule = repository.recurringBlockSchedules.first(where: { $0.id == id }),
               schedule.strictness == .strict && schedule.isActive(at: date) {
                return false
            }
            return true
        case .locationBlock(let id):
            if let location = repository.locationBlockConfigs.first(where: { $0.id == id }),
               location.strictness == .strict && location.isBlockingActive {
                return false
            }
            return true
        case .nfcBlock(let id):
            if let nfc = repository.nfcBlockConfigs.first(where: { $0.id == id }),
               nfc.strictness == .strict && nfc.isBlockActive {
                return false
            }
            return true
        case .adultDetox:
            return !repository.adultDetoxConfig.isLocked(at: date)
        case .targetApp, .reIntervention, .global:
            return !isStrictBlockActive
        case .phoneFreeMorning, .stepCountGoal, .focusFilter:
            return true
        }
    }

    // MARK: - FamilyActivitySelection Persistence

    #if canImport(FamilyControls)
    public func selection(for scope: FamilySelectionScope) -> FamilyActivitySelection {
        if let data = store.data(forKey: scope.storageKey),
           let decoded = try? decoder.decode(FamilyActivitySelection.self, from: data) {
            return decoded
        }

        if case .targetApp(let appId) = scope,
           let tokenData = repository.targetAppConfig(forAppId: appId)?.screenTimeTokenData,
           let decoded = try? decoder.decode(FamilyActivitySelection.self, from: tokenData) {
            return decoded
        }

        return FamilyActivitySelection()
    }

    @discardableResult
    public func saveSelection(_ selection: FamilyActivitySelection, for scope: FamilySelectionScope) -> Bool {
        guard canModifyTargetOrBlockSelection(for: scope) else {
            lastAuthorizationError = L10n.tr(
                "strict_block.selection_locked",
                defaultValue: "Selection cannot be modified during an active Strict Block."
            )
            return false
        }

        guard let encoded = try? encoder.encode(selection) else { return false }
        store.set(encoded, forKey: scope.storageKey)

        let summary = FamilySelectionSummary(
            applicationCount: selection.applicationTokens.count,
            categoryCount: selection.categoryTokens.count,
            webDomainCount: selection.webDomainTokens.count
        )
        store.setCodable(summary, forKey: summaryKey(for: scope))

        if case .targetApp(let appId) = scope,
           var config = repository.targetAppConfig(forAppId: appId) {
            config.hasScreenTimeToken = !summary.isEmpty
            config.screenTimeTokenData = summary.isEmpty ? nil : encoded
            repository.upsertTargetAppConfig(config)
        }

        selectionRevision += 1
        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: nil)
        return true
    }

    public func combinedSelection(forTargetAppIds appIds: [String]) -> FamilyActivitySelection {
        var combined = FamilyActivitySelection()
        for appId in appIds {
            let item = selection(for: .targetApp(appId: appId))
            combined.applicationTokens.formUnion(item.applicationTokens)
            combined.categoryTokens.formUnion(item.categoryTokens)
            combined.webDomainTokens.formUnion(item.webDomainTokens)
        }
        return combined
    }
    #endif

    public func selectionSummary(for scope: FamilySelectionScope) -> FamilySelectionSummary {
        #if canImport(FamilyControls)
        let current = selection(for: scope)
        if !current.applicationTokens.isEmpty || !current.categoryTokens.isEmpty || !current.webDomainTokens.isEmpty {
            return FamilySelectionSummary(
                applicationCount: current.applicationTokens.count,
                categoryCount: current.categoryTokens.count,
                webDomainCount: current.webDomainTokens.count
            )
        }
        #endif
        return store.codable(FamilySelectionSummary.self, forKey: summaryKey(for: scope)) ?? FamilySelectionSummary()
    }

    public func saveFallbackSummary(_ summary: FamilySelectionSummary, for scope: FamilySelectionScope) {
        guard canModifyTargetOrBlockSelection(for: scope) else { return }
        store.setCodable(summary, forKey: summaryKey(for: scope))
        selectionRevision += 1
    }

    public func clearSelection(for scope: FamilySelectionScope) {
        guard canModifyTargetOrBlockSelection(for: scope) else { return }
        store.removeObject(forKey: scope.storageKey)
        store.removeObject(forKey: summaryKey(for: scope))

        if case .targetApp(let appId) = scope,
           var config = repository.targetAppConfig(forAppId: appId) {
            config.hasScreenTimeToken = false
            config.screenTimeTokenData = nil
            repository.upsertTargetAppConfig(config)
        }
        selectionRevision += 1
    }

    // MARK: - Private

    private func summaryKey(for scope: FamilySelectionScope) -> String {
        "\(scope.storageKey).summary"
    }

    private func observeAuthorizationChanges() {
        #if canImport(FamilyControls)
        AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshAuthorizationStatus()
            }
            .store(in: &cancellables)
        #endif

        NotificationCenter.default.publisher(for: CrossProcessNotification.blockSessionsDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshStrictBlockState()
            }
            .store(in: &cancellables)
    }
}
