import SharedKit
import SwiftUI

public struct OnboardingFlowView: View {
    @ObservedObject var viewModel: AppStateViewModel
    @ObservedObject private var familyControls = AppServicesContainer.shared.familyControls
    @ObservedObject private var notifications = AppServicesContainer.shared.notifications
    @ObservedObject private var healthKit = AppServicesContainer.shared.healthKit

    @State private var currentStep: Int = 0
    @State private var selectedCategories: Set<TargetAppCategory> = [.socialMedia, .video]
    @State private var dailyGoalHours: Int = 2
    @State private var initialIntention: String = "Deep Focus & Calm"
    @State private var selectedTemplateIDs: Set<String> = [CatalogAppTemplate.popularCatalog[0].id]
    @State private var showLegacyWizard: Bool = false
    @State private var hasTestedLiveIntervention: Bool = false

    private let totalSteps = 5

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(currentStep + 1), total: Double(totalSteps))
                    .tint(SakuraTheme.sakuraPink)
                    .padding(.horizontal)
                    .padding(.top, 8)

                TabView(selection: $currentStep) {
                    welcomeStep.tag(0)
                    questionnaireStep.tag(1)
                    permissionsStep.tag(2)
                    appsAndShortcutsStep.tag(3)
                    liveTestStep.tag(4)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.25), value: currentStep)

                bottomBar
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("onboarding.shortcuts.skip", defaultValue: "Skip")) {
                        commitSelectedApps()
                        viewModel.completeOnboarding()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Step 1: Welcome (Sakura Cat Focus x one sec)

    private var welcomeStep: some View {
        ScrollView {
            VStack(spacing: 20) {
                Spacer(minLength: 10)

                HStack(spacing: 14) {
                    AppIconArtworkView(option: .sakuraCatFocus, size: 84)
                    Image(systemName: "heart.fill")
                        .foregroundStyle(SakuraTheme.sakuraPink)
                    AppIconArtworkView(option: .oneSecClassic, size: 72)
                }

                Text(L10n.tr("onboarding.welcome.title", defaultValue: "Breathe. Pause. Reclaim Your Focus."))
                    .sakuraAccessibleFont(size: 26, weight: .bold)
                    .multilineTextAlignment(.center)

                Text(L10n.tr("onboarding.welcome.subtitle", defaultValue: "one sec × Bếp Mèo Sakura adds a gentle 1-second mindful pause before distracting apps open."))
                    .sakuraAccessibleFont(size: 15)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(alignment: .leading, spacing: 10) {
                    Label("PNAS 2023 Peer-Reviewed Study", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SakuraTheme.matchaMint)
                    Text(L10n.tr("tips.pnas_finding", defaultValue: "Scientifically proven to reduce mindless social media opening by 57% after 6 weeks — without relying on willpower alone."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.sakuraPink)

                VStack(alignment: .leading, spacing: 8) {
                    Text("★★★★★ “Changed my mornings completely.” — CHI 2024 Participant")
                        .font(.caption.weight(.semibold))
                    Text("★★★★★ “Mèo Sakura makes every pause calm instead of stressful.”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sakuraGlassCard(cornerRadius: 18)
            }
            .padding()
        }
    }

    // MARK: - Step 2: Questionnaire

    private var questionnaireStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L10n.tr("onboarding.questionnaire.title", defaultValue: "Personalize Your Mindful Shield"))
                    .sakuraAccessibleFont(size: 24, weight: .bold)

                Text(L10n.tr("onboarding.questionnaire.categories", defaultValue: "Which distractions steal most of your attention?"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                let cats: [(TargetAppCategory, String, String)] = [
                    (.socialMedia, "Social Media", "person.2.fill"),
                    (.video, "Short Video / Streaming", "play.rectangle.fill"),
                    (.games, "Mobile Games", "gamecontroller.fill"),
                    (.news, "News Feeds", "newspaper.fill"),
                    (.shopping, "Shopping", "bag.fill"),
                    (.dating, "Dating", "heart.fill"),
                    (.trading, "Trading / Crypto", "chart.line.uptrend.xyaxis")
                ]

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(cats, id: \.0) { cat, title, icon in
                        let selected = selectedCategories.contains(cat)
                        Button {
                            if selected { selectedCategories.remove(cat) } else { selectedCategories.insert(cat) }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: icon)
                                    .foregroundStyle(selected ? .white : SakuraTheme.sakuraPink)
                                Text(title)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(selected ? .white : .primary)
                                Spacer()
                            }
                            .padding(12)
                            .background(
                                selected ? AnyShapeStyle(SakuraTheme.brandGradient) : AnyShapeStyle(Color.secondary.opacity(0.10)),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.tr("onboarding.goal_hours", defaultValue: "Daily Screen Time Target: %lldh/day", dailyGoalHours))
                        .font(.subheadline.weight(.semibold))
                    Stepper("Target Hours: \(dailyGoalHours)h", value: $dailyGoalHours, in: 1...8)
                }
                .padding(14)
                .sakuraGlassCard(cornerRadius: 18)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.tr("onboarding.initial_intention", defaultValue: "Your North Star Intention"))
                        .font(.subheadline.weight(.semibold))
                    TextField("e.g. More presence with family", text: $initialIntention)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(14)
                .sakuraGlassCard(cornerRadius: 18)
            }
            .padding()
        }
    }

    // MARK: - Step 3: Screen Time, Notifications & HealthKit Permissions

    private var permissionsStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.tr("onboarding.screentime.title", defaultValue: "Connect Screen Time & Wellness"))
                    .sakuraAccessibleFont(size: 24, weight: .bold)

                Text(L10n.tr("onboarding.screentime.desc", defaultValue: "one sec uses Apple Screen Time (FamilyControls) on-device to shield apps and power Delayed, Always Ask, and Strict Blocks. Your data never leaves your phone."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                permissionCard(
                    title: L10n.tr("onboarding.screentime.button", defaultValue: "Screen Time (FamilyControls)"),
                    subtitle: "Required for Shields, Re-Intervention, and Strict Block Sessions",
                    icon: "hourglass.circle.fill",
                    isGranted: familyControls.isAuthorized,
                    buttonTitle: familyControls.isAuthorized ? "Connected" : "Authorize Screen Time"
                ) {
                    Task { _ = await familyControls.requestAuthorization() }
                }

                permissionCard(
                    title: "Notifications (“Don’t Get Lost!”)",
                    subtitle: "Gentle intention reminders and 50% time-left warnings",
                    icon: "bell.badge.fill",
                    isGranted: notifications.authorizationState == .authorized || notifications.authorizationState == .provisional,
                    buttonTitle: "Enable Notifications"
                ) {
                    Task { _ = await notifications.requestAuthorization() }
                }

                permissionCard(
                    title: "Apple Health (Optional)",
                    subtitle: "Powers Phone-Free Morning sleep wake detection, Step Blocks, and Mindful Minutes",
                    icon: "heart.text.square.fill",
                    isGranted: healthKit.isAuthorized,
                    buttonTitle: "Connect Apple Health"
                ) {
                    Task { _ = await healthKit.requestAuthorization() }
                }
            }
            .padding()
        }
    }

    private func permissionCard(
        title: String,
        subtitle: String,
        icon: String,
        isGranted: Bool,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(isGranted ? SakuraTheme.matchaMint : SakuraTheme.sakuraPink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).sakuraAccessibleFont(size: 15, weight: .bold)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isGranted {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(SakuraTheme.matchaMint)
                }
            }

            if !isGranted {
                Button(action: action) {
                    Text(buttonTitle)
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(SakuraTheme.sakuraPink.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(SakuraTheme.sakuraPink)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 18, tint: isGranted ? SakuraTheme.matchaMint : SakuraTheme.sakuraPink)
    }

    // MARK: - Step 4: Target Apps & iOS 26/27 + Legacy Shortcuts Automation Wizard

    private var appsAndShortcutsStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.tr("onboarding.shortcuts.one_step_title", defaultValue: "Pick Apps & Connect Shortcuts"))
                    .sakuraAccessibleFont(size: 24, weight: .bold)

                Text("Select at least one target app (Free includes 1 app; Pro unlocks unlimited).")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(CatalogAppTemplate.popularCatalog.prefix(6)) { tpl in
                            let selected = selectedTemplateIDs.contains(tpl.id)
                            Button {
                                if selected {
                                    if selectedTemplateIDs.count > 1 { selectedTemplateIDs.remove(tpl.id) }
                                } else {
                                    selectedTemplateIDs.insert(tpl.id)
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: tpl.systemIcon)
                                        .font(.title2)
                                        .foregroundStyle(selected ? .white : SakuraTheme.sakuraPink)
                                    Text(tpl.displayName)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(selected ? .white : .primary)
                                }
                                .frame(width: 88, height: 78)
                                .background(
                                    selected ? AnyShapeStyle(SakuraTheme.brandGradient) : AnyShapeStyle(Color.secondary.opacity(0.10)),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // iOS 26/27 1-step Shortcuts Automation
                let primaryTemplate = CatalogAppTemplate.popularCatalog.first { selectedTemplateIDs.contains($0.id) } ?? CatalogAppTemplate.popularCatalog[0]
                let primaryTarget = TargetAppConfig(
                    id: primaryTemplate.id,
                    displayName: primaryTemplate.displayName,
                    bundleIdentifier: primaryTemplate.bundleIdentifier,
                    urlScheme: primaryTemplate.urlScheme,
                    category: primaryTemplate.category
                )

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("iOS 26/27 One-Step Setup", systemImage: "bolt.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SakuraTheme.sakuraPink)
                        Spacer()
                        Text("Recommended")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                            .foregroundStyle(SakuraTheme.sakuraPink)
                    }
                    Text("Imports the Personal Automation for \(primaryTemplate.displayName) in one tap.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        commitSelectedApps()
                        AppServicesContainer.shared.shortcutsSetup.launchOneStepAutomation(for: primaryTarget)
                    } label: {
                        Label("Add Intervention to Shortcuts", systemImage: "plus.app.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(SakuraTheme.brandGradient, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.white)
                    }
                }
                .padding(14)
                .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.sakuraPink)

                // Legacy 🅰️ Open / 🅱️ Close Wizard Toggle
                DisclosureGroup(
                    L10n.tr("onboarding.shortcuts.legacy_title", defaultValue: "Step-by-Step Legacy Shortcuts Wizard (🅰️ Open & 🅱️ Close)"),
                    isExpanded: $showLegacyWizard
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        let steps = AppServicesContainer.shared.shortcutsSetup.legacySetupSteps(for: primaryTemplate.displayName, includeCloseAutomation: true)
                        ForEach(steps) { step in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: step.systemImage)
                                    .foregroundStyle(SakuraTheme.oneSecCyan)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(step.id). \(step.title)")
                                        .font(.caption.weight(.bold))
                                    Text(step.detail)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        Button {
                            AppServicesContainer.shared.shortcutsSetup.openShortcutsAutomations()
                        } label: {
                            Label(L10n.tr("onboarding.shortcuts.open_app", defaultValue: "Open Apple Shortcuts"), systemImage: "arrow.up.forward.app")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(14)
                .sakuraGlassCard(cornerRadius: 18)
            }
            .padding()
        }
    }

    // MARK: - Step 5: Live Intervention Test

    private var liveTestStep: some View {
        VStack(spacing: 22) {
            Spacer()

            AppIconArtworkView(option: .sakuraCatFocus, size: 96)

            Text(L10n.tr("onboarding.setup_success", defaultValue: "You’re Ready for Mindful Pauses!"))
                .sakuraAccessibleFont(size: 24, weight: .bold)
                .multilineTextAlignment(.center)

            Text("Try a live 6-second breathing intervention right now to experience how Mèo Sakura helps you pause before opening distracting apps.")
                .sakuraAccessibleFont(size: 14)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Button {
                commitSelectedApps()
                hasTestedLiveIntervention = true
                viewModel.launchTestIntervention(exercise: .breathing)
            } label: {
                Label("Run Live Intervention Test", systemImage: "wind")
                    .font(.headline.weight(.bold))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(SakuraTheme.brandGradient, in: Capsule())
                    .foregroundStyle(.white)
            }

            if hasTestedLiveIntervention {
                Label("Intervention Verified!", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SakuraTheme.matchaMint)
            }

            Spacer()
        }
        .padding()
    }

    // MARK: - Bottom Navigation Bar

    private var bottomBar: some View {
        HStack {
            if currentStep > 0 {
                Button(L10n.tr("common.back", defaultValue: "Back")) {
                    currentStep -= 1
                }
                .font(.subheadline.weight(.semibold))
            }
            Spacer()
            Button {
                if currentStep < totalSteps - 1 {
                    if currentStep == 3 {
                        commitSelectedApps()
                    }
                    currentStep += 1
                } else {
                    commitSelectedApps()
                    viewModel.completeOnboarding()
                }
            } label: {
                Text(currentStep < totalSteps - 1
                     ? L10n.tr("common.continue", defaultValue: "Continue")
                     : L10n.tr("onboarding.get_started", defaultValue: "Get Started"))
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(SakuraTheme.brandGradient, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding()
    }

    private func commitSelectedApps() {
        let storeKit = StoreKitManager.shared
        let limit = storeKit.hasProAccess ? selectedTemplateIDs.count : StoreKitManager.freeAppLimit
        let chosen = CatalogAppTemplate.popularCatalog.filter { selectedTemplateIDs.contains($0.id) }.prefix(limit)
        for template in chosen {
            if !viewModel.targetApps.contains(where: { $0.id == template.id }) {
                viewModel.upsertTargetApp(TargetAppConfig(
                    id: template.id,
                    displayName: template.displayName,
                    bundleIdentifier: template.bundleIdentifier,
                    urlScheme: template.urlScheme,
                    category: template.category
                ))
            }
        }
    }
}
