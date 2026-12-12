import Combine
import Foundation
import SharedKit

// MARK: - DeepLinkDestination

public enum DeepLinkDestination: Equatable, Identifiable, Sendable {
    case intervene(appId: String)
    case shieldAction(appId: String)
    case safariIntervene(url: URL)
    case showBlockSession(id: UUID)
    case integrationsLengo
    case gaad2023
    case readingList(url: URL)
    case morningJournal

    public var id: String {
        switch self {
        case .intervene(let appId):
            return "intervene:\(appId)"
        case .shieldAction(let appId):
            return "shield-action:\(appId)"
        case .safariIntervene(let url):
            return "safari-intervene:\(url.absoluteString)"
        case .showBlockSession(let id):
            return "show-block-session:\(id.uuidString)"
        case .integrationsLengo:
            return "integrations-lengo"
        case .gaad2023:
            return "gaad2023"
        case .readingList(let url):
            return "reading-list:\(url.absoluteString)"
        case .morningJournal:
            return "morning-journal"
        }
    }

    public init(route: DeepLinkRoute) {
        switch route {
        case .intervene(let appId):
            self = .intervene(appId: appId)
        case .shieldAction(let appId):
            self = .shieldAction(appId: appId)
        case .safariIntervene(let url):
            self = .safariIntervene(url: url)
        case .showBlockSession(let id):
            self = .showBlockSession(id: id)
        case .integrationsLengo:
            self = .integrationsLengo
        case .gaad2023:
            self = .gaad2023
        case .addReadingList(let url):
            self = .readingList(url: url)
        case .morningJournal:
            self = .morningJournal
        }
    }

    public var asRoute: DeepLinkRoute {
        switch self {
        case .intervene(let appId): return .intervene(appId: appId)
        case .shieldAction(let appId): return .shieldAction(appId: appId)
        case .safariIntervene(let url): return .safariIntervene(url: url)
        case .showBlockSession(let id): return .showBlockSession(id: id)
        case .integrationsLengo: return .integrationsLengo
        case .gaad2023: return .gaad2023
        case .readingList(let url): return .addReadingList(url: url)
        case .morningJournal: return .morningJournal
        }
    }
}

// MARK: - DeepLinkRouter

@MainActor
public final class DeepLinkRouter: ObservableObject {
    @Published public var activeRoute: DeepLinkDestination?
    @Published public private(set) var lastHandledURL: URL?
    @Published public private(set) var pendingTargetApp: TargetAppConfig?
    @Published public private(set) var pendingBlockSession: BlockSession?
    @Published public private(set) var pendingSafariURL: URL?

    private let repository: AppGroupRepository

    public init(repository: AppGroupRepository = .shared) {
        self.repository = repository
    }

    @discardableResult
    public func handle(_ url: URL) -> Bool {
        guard let parsed = DeepLinkRoute.parse(url) else {
            return false
        }
        lastHandledURL = url
        handle(parsed)
        return true
    }

    public func handle(_ route: DeepLinkRoute) {
        let destination = DeepLinkDestination(route: route)
        prepareSideEffects(for: destination)
        activeRoute = destination
    }

    public func clearActiveRoute() {
        activeRoute = nil
        pendingTargetApp = nil
        pendingBlockSession = nil
        pendingSafariURL = nil
    }

    public func resolveTargetApp(forAppId appId: String) -> TargetAppConfig {
        if let existing = repository.targetAppConfig(forAppId: appId) {
            return existing
        }
        let fallbackName = appId.split(separator: ".").last.map(String.init)?.capitalized ?? appId
        return TargetAppConfig(
            id: appId,
            displayName: fallbackName,
            bundleIdentifier: appId.contains(".") ? appId : nil,
            urlScheme: appId.contains(".") ? nil : appId
        )
    }

    public func resolveSafariTargetApp(for url: URL) -> TargetAppConfig {
        let host = SafariSiteRule.normalizeHost(url.host ?? url.absoluteString)
        if let existing = repository.targetAppConfig(forAppId: host) {
            return existing
        }
        let rule = repository.safariSiteRule(forURL: url)
        return TargetAppConfig(
            id: host,
            displayName: host,
            category: .website,
            isWebsite: true,
            websiteHost: host,
            allowedSubdomainsOrPaths: rule?.allowedSubdomainsOrPaths ?? [],
            interventionMode: rule?.mode ?? .immediate,
            reInterventionEnabled: rule?.reInterventionEnabled ?? true,
            reInterventionIntervalMinutes: max(1, Int((rule?.reInterventionSeconds ?? 180) / 60))
        )
    }

    // MARK: - Private

    private func prepareSideEffects(for destination: DeepLinkDestination) {
        switch destination {
        case .intervene(let appId), .shieldAction(let appId):
            pendingTargetApp = resolveTargetApp(forAppId: appId)
            repository.pendingShieldRequestedAppId = appId
        case .safariIntervene(let url):
            pendingSafariURL = url
            pendingTargetApp = resolveSafariTargetApp(for: url)
        case .showBlockSession(let id):
            pendingBlockSession = repository.blockSession(id: id)
        case .readingList(let url):
            persistReadingListURL(url)
        case .integrationsLengo, .gaad2023, .morningJournal:
            break
        }
    }

    private func persistReadingListURL(_ url: URL) {
        var current = repository.healthyAlternatives()
        let host = url.host ?? url.absoluteString
        let exists = current.contains {
            $0.category == .readingList && $0.urlSchemeOrIdentifier == url.absoluteString
        }
        if !exists {
            current.insert(
                HealthyAlternativeItem(
                    title: host,
                    subtitle: url.absoluteString,
                    emoji: "📖",
                    category: .readingList,
                    urlSchemeOrIdentifier: url.absoluteString,
                    durationEstimateMinutes: 5
                ),
                at: 0
            )
            repository.saveHealthyAlternatives(current)
        }
    }
}
