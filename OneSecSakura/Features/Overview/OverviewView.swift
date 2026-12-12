import SharedKit
import SwiftUI

public struct OverviewView: View {
    @ObservedObject var viewModel: AppStateViewModel
    @ObservedObject private var storeKit = StoreKitManager.shared

    @State private var selectedAppForConfig: TargetAppConfig?
    @State private var isAddAppSheetPresented: Bool = false
    @State private var customAppName: String = ""
    @State private var customAppScheme: String = ""
    @State private var customAppCategory: TargetAppCategory = .socialMedia
    @State private var customWebsiteHost: String = ""

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    private var greetingTitle: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 {
            return L10n.tr("overview.greeting.morning", defaultValue: "Good Morning!")
        } else if hour < 18 {
            return L10n.tr("overview.greeting.afternoon", defaultValue: "Stay Mindful")
        } else {
            return L10n.tr("overview.greeting.night", defaultValue: "Hello, Night Owl!")
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    heroHeaderCard

                    quickTestCard

                    if viewModel.isShowAutomationDiagnosticsInOverview {
                        automationDiagnosticsCard
                    }

                    targetAppsSection

                    studyChallengeCard
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
            .navigationTitle(L10n.Tabs.overview)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        viewModel.selectedTab = .customize
                        viewModel.customizeSection = .tips
                    } label: {
                        Label(L10n.Tabs.tips, systemImage: "lightbulb.fill")
                    }
                    .tint(SakuraTheme.sakuraPink)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 10) {
                        if !storeKit.hasProAccess {
                            Button {
                                viewModel.presentPaywall(for: nil)
                            } label: {
                                Text("PRO")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(SakuraTheme.brandGradient, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                        }

                        Button {
                            isAddAppSheetPresented = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(SakuraTheme.sakuraPink)
                        }
                    }
                }
            }
            .sheet(item: $selectedAppForConfig) { app in
                AppConfigurationSheet(appConfig: app, viewModel: viewModel)
            }
            .sheet(isPresented: $isAddAppSheetPresented) {
                addTargetAppSheet
            }
        }
    }

    private var heroHeaderCard: some View {
        HStack(spacing: 14) {
            AppIconArtworkView(option: viewModel.selectedAppIcon, size: 62)

            VStack(alignment: .leading, spacing: 4) {
                Text(greetingTitle)
                    .sakuraAccessibleFont(size: 19, weight: .bold)
                Text(L10n.Branding.tagline)
                    .sakuraAccessibleFont(size: 13)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Label(
                        "\(viewModel.statsSummary.totalPrevented) \(L10n.tr("stats.prevented_short", defaultValue: "prevented"))",
                        systemImage: "hand.raised.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SakuraTheme.sakuraPink)

                    Text("•")
                        .foregroundStyle(.secondary)

                    Label(
                        SakuraTheme.formatHoursMinutes(viewModel.statsSummary.estimatedTimeSavedSeconds),
                        systemImage: "clock.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SakuraTheme.matchaMint)
                }
            }
            Spacer()
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 22, tint: SakuraTheme.sakuraPink)
    }

    private var quickTestCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.tr("overview.test_title", defaultValue: "Live Intervention Preview"))
                    .sakuraAccessibleFont(size: 15, weight: .bold)
                Text(L10n.tr("overview.test_subtitle", defaultValue: "Practice a mindful pause right now with Mèo Sakura."))
                    .sakuraAccessibleFont(size: 12)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                viewModel.launchTestIntervention()
            } label: {
                Label(L10n.tr("overview.test_button", defaultValue: "Test Intervention"), systemImage: "wind")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(SakuraTheme.brandGradient, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 18, tint: SakuraTheme.oneSecCyan)
    }

    private var automationDiagnosticsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    L10n.tr("overview.diagnostics.title", defaultValue: "Automation & Shield Health"),
                    systemImage: "stethoscope"
                )
                .sakuraAccessibleFont(size: 14, weight: .bold)
                Spacer()
                Button {
                    viewModel.setShowDiagnosticsInOverview(false)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                diagnosticBadge(
                    title: "Shortcuts",
                    ok: !viewModel.targetApps.isEmpty,
                    icon: "bolt.fill"
                )
                diagnosticBadge(
                    title: "Screen Time",
                    ok: true,
                    icon: "hourglass"
                )
                diagnosticBadge(
                    title: "Safari Web",
                    ok: !viewModel.safariRules.isEmpty,
                    icon: "safari.fill"
                )
            }

            if viewModel.targetApps.isEmpty {
                Text(L10n.tr("overview.diagnostics.empty_hint", defaultValue: "Add your first app below and link it in Apple Shortcuts → Automation so interventions trigger automatically."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 18)
    }

    private func diagnosticBadge(title: String, ok: Bool, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? SakuraTheme.matchaMint : SakuraTheme.warmAmber)
            Text(title)
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(Color.secondary.opacity(0.10), in: Capsule())
    }

    private var targetAppsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.tr("overview.target_apps", defaultValue: "Target Apps & Websites"))
                    .sakuraAccessibleFont(size: 18, weight: .bold)
                Spacer()
                Button {
                    isAddAppSheetPresented = true
                } label: {
                    Label(L10n.tr("overview.add_target_app", defaultValue: "Add App"), systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SakuraTheme.sakuraPink)
                }
            }

            if viewModel.targetApps.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "cat.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(SakuraTheme.sakuraPink)
                    Text(L10n.tr("overview.empty_title", defaultValue: "No Target Apps Configured Yet"))
                        .sakuraAccessibleFont(size: 16, weight: .bold)
                    Text(L10n.tr("overview.empty_desc", defaultValue: "Pick distracting apps like Instagram, TikTok, or YouTube to add a mindful 1-second pause before opening."))
                        .sakuraAccessibleFont(size: 13)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button {
                        isAddAppSheetPresented = true
                    } label: {
                        Text(L10n.tr("overview.add_target_app", defaultValue: "Add Target App"))
                            .fontWeight(.bold)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(SakuraTheme.brandGradient, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .sakuraGlassCard(cornerRadius: 20)
            } else {
                ForEach(viewModel.targetApps) { app in
                    targetAppCard(app)
                }
            }
        }
    }

    private func targetAppCard(_ app: TargetAppConfig) -> some View {
        let attempts24h = viewModel.attemptsLast24h(for: app.id)
        let spent24h = viewModel.timeSpentLast24h(for: app.id)
        let lastOpened = viewModel.lastOpenedDate(for: app.id)

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(SakuraTheme.sakuraCardGradient)
                        .frame(width: 46, height: 46)
                    Image(systemName: app.isWebsite ? "safari.fill" : "app.fill")
                        .font(.title3)
                        .foregroundStyle(app.isEnabled ? SakuraTheme.sakuraPink : .secondary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(app.displayName)
                            .sakuraAccessibleFont(size: 16, weight: .bold)
                        Text(L10n.tr(app.interventionMode.titleKey, defaultValue: app.interventionMode.rawValue))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(SakuraTheme.oneSecCyan.opacity(0.18), in: Capsule())
                            .foregroundStyle(SakuraTheme.oneSecCyan)
                    }

                    HStack(spacing: 8) {
                        Text("\(attempts24h) \(L10n.tr("overview.attempts_24h", defaultValue: "attempts (24h)"))")
                        Text("•")
                        Text(SakuraTheme.formatHoursMinutes(spent24h))
                        if let lastOpened {
                            Text("•")
                            Text(lastOpened, style: .relative)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { app.isEnabled },
                    set: { enabled in
                        var updated = app
                        updated.isEnabled = enabled
                        viewModel.upsertTargetApp(updated)
                    }
                ))
                .labelsHidden()
                .tint(SakuraTheme.sakuraPink)
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.launchIntervention(for: app)
                } label: {
                    Label(L10n.tr("overview.test_short", defaultValue: "Test"), systemImage: "play.fill")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(SakuraTheme.sakuraPink.opacity(0.15), in: Capsule())
                        .foregroundStyle(SakuraTheme.sakuraPink)
                }
                .buttonStyle(.plain)

                Button {
                    selectedAppForConfig = app
                } label: {
                    Label(L10n.tr("overview.configure", defaultValue: "Configure"), systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)

                Spacer()

                if let firstExercise = app.selectedExerciseTypes.first {
                    Label(L10n.tr(firstExercise.titleKey, defaultValue: firstExercise.rawValue), systemImage: firstExercise.systemImage)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 20, tint: app.isEnabled ? SakuraTheme.sakuraPink : nil)
    }

    private var studyChallengeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    L10n.tr("overview.study_challenge", defaultValue: "Scientific Study Challenge"),
                    systemImage: "graduationcap.fill"
                )
                .sakuraAccessibleFont(size: 15, weight: .bold)
                .foregroundStyle(SakuraTheme.oneSecCyan)
                Spacer()
                if viewModel.studyChallengeOptedIn {
                    Text(L10n.tr("overview.study_enrolled", defaultValue: "Enrolled"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(SakuraTheme.matchaMint.opacity(0.2), in: Capsule())
                        .foregroundStyle(SakuraTheme.matchaMint)
                }
            }
            Text(L10n.tr("tips.pnas_finding", defaultValue: "Peer-reviewed PNAS 2023 & CHI 2024 research showed one sec reduces distracting app opens by 57%. Opt in to anonymous digital wellbeing research with Stanford & NHS partners."))
                .sakuraAccessibleFont(size: 12)
                .foregroundStyle(.secondary)

            Button {
                viewModel.setStudyChallengeOptIn(!viewModel.studyChallengeOptedIn)
            } label: {
                Text(viewModel.studyChallengeOptedIn
                     ? L10n.tr("overview.leave_study", defaultValue: "Opt Out of Study")
                     : L10n.tr("overview.join_study", defaultValue: "Participate Anonymously"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SakuraTheme.sakuraPink)
            }
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 18)
    }

    private var addTargetAppSheet: some View {
        NavigationStack {
            List {
                Section(L10n.tr("overview.popular_apps", defaultValue: "Popular Apps")) {
                    ForEach(CatalogAppTemplate.popularCatalog) { template in
                        let alreadyAdded = viewModel.targetApps.contains(where: { $0.id == template.id })
                        Button {
                            viewModel.addTargetAppFromTemplate(template)
                            if storeKit.hasProAccess || viewModel.targetApps.count <= StoreKitManager.freeAppLimit {
                                isAddAppSheetPresented = false
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: template.systemIcon)
                                    .foregroundStyle(SakuraTheme.sakuraPink)
                                    .frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(template.displayName).foregroundStyle(.primary)
                                    Text(template.urlScheme).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if alreadyAdded {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(SakuraTheme.matchaMint)
                                } else {
                                    Image(systemName: "plus.circle")
                                        .foregroundStyle(SakuraTheme.sakuraPink)
                                }
                            }
                        }
                    }
                }

                Section(L10n.tr("overview.custom_app_section", defaultValue: "Add Custom App (URL Scheme)")) {
                    TextField(L10n.tr("overview.custom_app_name", defaultValue: "App Name (e.g. Threads)"), text: $customAppName)
                    TextField(L10n.tr("overview.custom_app_scheme", defaultValue: "URL Scheme (e.g. barcelona://)"), text: $customAppScheme)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(L10n.tr("overview.add_custom_app_btn", defaultValue: "Add Custom App")) {
                        viewModel.addCustomTargetApp(name: customAppName, urlScheme: customAppScheme, category: customAppCategory)
                        customAppName = ""
                        customAppScheme = ""
                        isAddAppSheetPresented = false
                    }
                    .disabled(customAppName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section(L10n.tr("overview.safari_website_section", defaultValue: "Add Website for Safari Extension")) {
                    TextField("reddit.com", text: $customWebsiteHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(L10n.tr("safari.popup.add_website", defaultValue: "Add Website")) {
                        let host = SafariSiteRule.normalizeHost(customWebsiteHost)
                        guard !host.isEmpty else { return }
                        viewModel.upsertSafariRule(SafariSiteRule(host: host))
                        customWebsiteHost = ""
                        isAddAppSheetPresented = false
                    }
                    .disabled(customWebsiteHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle(L10n.tr("overview.add_target_app", defaultValue: "Add Target App"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.close", defaultValue: "Close")) {
                        isAddAppSheetPresented = false
                    }
                }
            }
        }
    }
}
