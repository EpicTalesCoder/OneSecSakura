import Foundation
import ManagedSettings
import ManagedSettingsUI
import SharedKit
import UIKit

/// Renders Sakura-pink × OneSec-cyan branded Screen Time shields with `SakuraCatFocus` / `OneSecLogo`,
/// displaying localized blocking reasons, remaining timer, and intervention/pause actions.
@available(iOS 16.0, *)
public final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    private let repository = AppGroupRepository.shared

    // Brand Palette: Sakura Pink #E55C8A & OneSec Cyan #52D6EB
    private static let sakuraPink = UIColor(red: 0.898, green: 0.361, blue: 0.541, alpha: 1.0)
    private static let oneSecCyan = UIColor(red: 0.322, green: 0.839, blue: 0.922, alpha: 1.0)
    private static let midnightSakura = UIColor(red: 0.106, green: 0.098, blue: 0.165, alpha: 0.96)
    private static let softRoseTint = UIColor(red: 0.988, green: 0.863, blue: 0.906, alpha: 0.92)

    public override init() {
        super.init()
    }

    public override func configuration(shielding application: Application) -> ShieldConfiguration {
        let appId = resolveAppId(for: application)
        let display = repository.shieldDisplayContent(
            forAppId: appId,
            localizedAppName: application.localizedDisplayName
        )
        return buildConfiguration(from: display)
    }

    public override func configuration(
        shielding application: Application,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        let appId = resolveAppId(for: application)
        let display = repository.shieldDisplayContent(
            forAppId: appId,
            localizedAppName: application.localizedDisplayName ?? category.localizedDisplayName
        )
        return buildConfiguration(from: display)
    }

    public override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        let domain = webDomain.domain ?? L10n.tr("shield.default_website_name", defaultValue: "this website")
        let display = repository.shieldDisplayContent(forDomain: domain)
        return buildConfiguration(from: display)
    }

    public override func configuration(
        shielding webDomain: WebDomain,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        let domain = webDomain.domain ?? category.localizedDisplayName ?? "this website"
        let display = repository.shieldDisplayContent(forDomain: domain)
        return buildConfiguration(from: display)
    }

    // MARK: - Branded Shield Builder

    private func buildConfiguration(from content: ShieldDisplayContent) -> ShieldConfiguration {
        let icon = loadBrandIcon(for: content.reason)
        let primaryBg = content.showsInterventionAction ? Self.oneSecCyan : Self.sakuraPink
        let primaryText = content.showsInterventionAction ? UIColor(red: 0.05, green: 0.08, blue: 0.13, alpha: 1.0) : UIColor.white

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: Self.midnightSakura,
            icon: icon,
            title: ShieldConfiguration.Label(
                text: content.title,
                color: .white
            ),
            subtitle: ShieldConfiguration.Label(
                text: content.subtitle,
                color: Self.softRoseTint
            ),
            primaryButtonLabel: ShieldConfiguration.Label(
                text: content.primaryButtonTitle,
                color: primaryText
            ),
            primaryButtonBackgroundColor: primaryBg,
            secondaryButtonLabel: content.secondaryButtonTitle.map {
                ShieldConfiguration.Label(
                    text: $0,
                    color: Self.oneSecCyan
                )
            }
        )
    }

    private func loadBrandIcon(for reason: ActiveBlockingReason) -> UIImage? {
        let preferredName: String
        switch reason {
        case .reInterventionRequired, .delayedGraceExpired, .timeLimitExpired:
            preferredName = "OneSecLogo"
        default:
            preferredName = "SakuraCatFocus"
        }

        if let img = UIImage(named: preferredName, in: Bundle(for: ShieldConfigurationExtension.self), compatibleWith: nil) {
            return img
        }
        if let fallback = UIImage(named: "SakuraCatFocus", in: Bundle.main, compatibleWith: nil) {
            return fallback
        }
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 64, weight: .semibold)
        return UIImage(systemName: "cat.fill", withConfiguration: symbolConfig)?
            .withTintColor(Self.sakuraPink, renderingMode: .alwaysOriginal)
    }

    private func resolveAppId(for application: Application) -> String {
        if let bundleID = application.bundleIdentifier {
            if let match = repository.targetAppConfig(forAppId: bundleID) {
                return match.id
            }
            return bundleID
        }
        if let token = application.token {
            for cfg in repository.targetAppConfigs() {
                if let data = cfg.screenTimeTokenData,
                   let decoded = (try? JSONDecoder().decode(ApplicationToken.self, from: data))
                    ?? (try? PropertyListDecoder().decode(ApplicationToken.self, from: data)),
                   decoded == token {
                    return cfg.id
                }
            }
        }
        return application.localizedDisplayName ?? "unknown-app"
    }
}
