import Foundation
import SharedKit
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

#if canImport(CoreHaptics)
import CoreHaptics
#endif

// MARK: - Intervention Outcome

public struct InterventionOutcome: Sendable, Equatable {
    public let didProceed: Bool
    public let selectedDurationMinutes: Int?
    public let selectedIntention: IntentionEntry?
    public let moodBefore: MoodValence?
    public let moodAfter: MoodValence?
    public let exerciseUsed: InterventionExerciseType
    public let elapsedSeconds: TimeInterval

    public init(
        didProceed: Bool,
        selectedDurationMinutes: Int? = nil,
        selectedIntention: IntentionEntry? = nil,
        moodBefore: MoodValence? = nil,
        moodAfter: MoodValence? = nil,
        exerciseUsed: InterventionExerciseType,
        elapsedSeconds: TimeInterval
    ) {
        self.didProceed = didProceed
        self.selectedDurationMinutes = selectedDurationMinutes
        self.selectedIntention = selectedIntention
        self.moodBefore = moodBefore
        self.moodAfter = moodAfter
        self.exerciseUsed = exerciseUsed
        self.elapsedSeconds = elapsedSeconds
    }
}

// MARK: - Shared Sakura × one sec Design System & Utilities

public enum SakuraPalette {
    public static let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)     // #E55C8A
    public static let sakuraBlush = Color(red: 0.969, green: 0.659, blue: 0.769)    // #F7A8C4
    public static let sakuraPetal = Color(red: 0.992, green: 0.875, blue: 0.914)    // #FDDFE9
    public static let calmCyan = Color(red: 0.322, green: 0.839, blue: 0.922)       // #52D6EB
    public static let midnightSlate = Color(red: 0.071, green: 0.078, blue: 0.114)  // #12141D
    public static let deepIndigo = Color(red: 0.110, green: 0.125, blue: 0.188)     // #1C2030
    public static let sageGreen = Color(red: 0.255, green: 0.745, blue: 0.490)      // #41BE7D
    public static let warmAmber = Color(red: 0.957, green: 0.678, blue: 0.255)      // #F4AD41

    public static var sakuraGradient: LinearGradient {
        LinearGradient(
            colors: [sakuraPink, sakuraBlush, calmCyan],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var ambientBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                midnightSlate,
                deepIndigo,
                Color(red: 0.165, green: 0.114, blue: 0.180)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static func color(fromHex hex: String?) -> Color? {
        guard let hex else { return nil }
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

public enum InterventionTimerFormat {
    public static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else if minutes > 0 {
            return "\(minutes)m \(secs)s"
        } else {
            return "\(secs)s"
        }
    }

    public static func formatRelativeDate(_ date: Date?, now: Date = Date()) -> String {
        guard let date else {
            return L10n.tr("stats.never_opened", defaultValue: "Never")
        }
        let elapsed = max(0, now.timeIntervalSince(date))
        if elapsed < 60 {
            return L10n.tr("stats.just_now", defaultValue: "Just now")
        } else if elapsed < 3600 {
            let mins = Int(elapsed / 60)
            return L10n.tr("stats.minutes_ago", defaultValue: "%lldm ago", mins)
        } else if elapsed < 86_400 {
            let hrs = Int(elapsed / 3600)
            return L10n.tr("stats.hours_ago", defaultValue: "%lldh ago", hrs)
        } else {
            let days = Int(elapsed / 86_400)
            return L10n.tr("stats.days_ago", defaultValue: "%lldd ago", days)
        }
    }
}

public final class InterventionHaptics: @unchecked Sendable {
    public static let shared = InterventionHaptics()

    #if canImport(CoreHaptics)
    private var engine: CHHapticEngine?
    #endif

    private init() {
        prepareEngineIfNeeded()
    }

    private func prepareEngineIfNeeded() {
        #if canImport(CoreHaptics)
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.playsHapticsOnly = true
            try? engine?.start()
        }
        #endif
    }

    public func triggerPhaseCue(style: HapticFeedbackStyle, intensity: CGFloat = 0.65) {
        guard style != .disabled else { return }
        #if canImport(UIKit)
        DispatchQueue.main.async {
            let feedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle = style == .sharp ? .heavy : .soft
            let generator = UIImpactFeedbackGenerator(style: feedbackStyle)
            generator.prepare()
            generator.impactOccurred(intensity: style == .sharp ? min(1.0, intensity + 0.25) : intensity)
        }
        #endif
    }

    public func triggerSuccess() {
        #if canImport(UIKit)
        DispatchQueue.main.async {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.success)
        }
        #endif
    }

    public func triggerError() {
        #if canImport(UIKit)
        DispatchQueue.main.async {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.error)
        }
        #endif
    }
}

public struct LiquidGlassSurfaceModifier: ViewModifier {
    public var cornerRadius: CGFloat
    public var tint: Color

    public init(cornerRadius: CGFloat = 24, tint: Color = .white) {
        self.cornerRadius = cornerRadius
        self.tint = tint
    }

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tint.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.32), .white.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
            )
    }
}

public extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 24, tint: Color = .white) -> some View {
        modifier(LiquidGlassSurfaceModifier(cornerRadius: cornerRadius, tint: tint))
    }
}

// MARK: - Coordinator Flow Phase

private enum CoordinatorPhase: Equatable {
    case preDelay(remaining: TimeInterval)
    case reInterventionIntro
    case runningExercise(InterventionExerciseType)
    case delayedDurationPick
    case decisionHub
}

// MARK: - InterventionCoordinatorView

public struct InterventionCoordinatorView: View {
    public let targetApp: TargetAppConfig
    public let mode: InterventionMode
    public let forcedExercise: InterventionExerciseType?
    public let onComplete: (InterventionOutcome) -> Void

    private let repository: AppGroupRepository

    @State private var phase: CoordinatorPhase
    @State private var resolvedExercise: InterventionExerciseType
    @State private var boosterConfig: InterventionBoosterConfig
    @State private var effectiveDuration: TimeInterval
    @State private var attempts24h: Int
    @State private var timeSpent24h: TimeInterval
    @State private var lastOpenedAt: Date?

    @State private var selectedDurationMinutes: Int?
    @State private var selectedIntention: IntentionEntry?
    @State private var moodBefore: MoodValence?
    @State private var moodAfter: MoodValence?

    @State private var startDate: Date = Date()
    @State private var preDelayRemaining: TimeInterval = 0
    @State private var preDelayTotal: TimeInterval = 0
    @State private var showHealthyAlternativesSheet: Bool = false
    @State private var showIntentionModal: Bool = false
    @State private var activeFocusNote: String?

    @Environment(\.dismiss) private var dismiss

    public init(
        targetApp: TargetAppConfig,
        mode: InterventionMode = .immediate,
        forcedExercise: InterventionExerciseType? = nil,
        onComplete: @escaping (InterventionOutcome) -> Void
    ) {
        self.targetApp = targetApp
        self.mode = mode
        self.forcedExercise = forcedExercise
        self.onComplete = onComplete

        let repo = AppGroupRepository.shared
        self.repository = repo

        let booster = repo.interventionBoosterConfig
        let attempts = repo.openAttemptsLast24Hours(forAppId: targetApp.id)
        let spent = repo.timeSpentLast24Hours(forAppId: targetApp.id)
        let lastOpen = repo.lastOpenedDate(forAppId: targetApp.id)

        let now = Date()
        let activeSchedule = repo.interventionSchedules.first { $0.isActive(at: now, forAppId: targetApp.id) }
        let activeFocus = repo.focusFilterRules.first {
            $0.isActive && ($0.targetAppIds.isEmpty || $0.targetAppIds.contains(targetApp.id))
        }

        // Resolve concrete exercise
        let candidate: InterventionExerciseType
        if let forced = forcedExercise {
            if forced == .random {
                let pool = targetApp.selectedExerciseTypes.filter { $0 != .random }
                candidate = (pool.isEmpty ? InterventionExerciseType.selectableConcreteExercises : pool).randomElement() ?? .breathing
            } else {
                candidate = forced
            }
        } else if let override = activeSchedule?.overrideExerciseType {
            candidate = override == .random ? targetApp.resolvedExerciseType() : override
        } else if mode == .alwaysAsk {
            candidate = .askTimeLimit
        } else {
            candidate = targetApp.resolvedExerciseType()
        }

        // Compute effective exercise duration with escalation & schedule/focus boosters
        var baseDuration = activeSchedule?.overrideDurationSeconds
            ?? booster.effectiveBreathingDuration(forAppConfig: targetApp, attemptsLast24h: attempts)
        var extraPreDelay: TimeInterval = 0
        var focusNoteText: String?

        if let focus = activeFocus {
            switch focus.behavior {
            case .extraLongIntervention:
                baseDuration += focus.extraDurationSeconds
                extraPreDelay = min(5, max(0, focus.extraDurationSeconds / 3))
                focusNoteText = "\(focus.focusName): +\(Int(focus.extraDurationSeconds))s"
            case .blockCompletely:
                focusNoteText = focus.focusName
            case .standardIntervention, .allowWithoutIntervention:
                break
            }
        }

        // Initial phase
        let initialPhase: CoordinatorPhase
        if mode == .reIntervention {
            initialPhase = .reInterventionIntro
        } else if extraPreDelay > 0.5 && mode == .immediate {
            initialPhase = .preDelay(remaining: extraPreDelay)
        } else {
            initialPhase = .runningExercise(candidate)
        }

        _boosterConfig = State(initialValue: booster)
        _attempts24h = State(initialValue: attempts)
        _timeSpent24h = State(initialValue: spent)
        _lastOpenedAt = State(initialValue: lastOpen)
        _resolvedExercise = State(initialValue: candidate)
        _effectiveDuration = State(initialValue: max(3, baseDuration))
        _preDelayRemaining = State(initialValue: extraPreDelay)
        _preDelayTotal = State(initialValue: extraPreDelay)
        _phase = State(initialValue: initialPhase)
        _activeFocusNote = State(initialValue: focusNoteText)
        _selectedDurationMinutes = State(
            initialValue: mode == .delayed ? targetApp.delayedGraceMinutes : (targetApp.reInterventionEnabled ? targetApp.reInterventionIntervalMinutes : nil)
        )
    }

    private var backgroundStyle: LinearGradient {
        if let customColor = SakuraPalette.color(fromHex: boosterConfig.backgroundHexColor) {
            return LinearGradient(
                colors: [customColor.opacity(0.95), SakuraPalette.midnightSlate],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return SakuraPalette.ambientBackgroundGradient
    }

    public var body: some View {
        ZStack {
            backgroundStyle
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topStatusBar

                Group {
                    switch phase {
                    case .preDelay:
                        preExerciseBoosterView
                    case .reInterventionIntro:
                        ReInterventionOverlayView(
                            targetApp: targetApp,
                            attemptsLast24h: attempts24h,
                            timeSpentLast24h: timeSpent24h,
                            lastOpenedAt: lastOpenedAt,
                            currentIntention: repository.recentIntentions(limit: 1).first(where: { $0.originatingAppId == targetApp.id }),
                            onStartReExercise: {
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                                    phase = .runningExercise(resolvedExercise)
                                }
                            },
                            onCloseApp: {
                                finish(didProceed: false)
                            }
                        )
                    case .runningExercise(let exercise):
                        exerciseRunnerView(for: exercise)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    case .delayedDurationPick:
                        AskTimeLimitView(
                            targetApp: targetApp,
                            streakDays: repository.statsSummary().currentStreakDays,
                            dailyBudgetMinutes: targetApp.dailyTimeBudgetMinutes,
                            timeSpentTodayMinutes: Int(timeSpent24h / 60),
                            onSelectDuration: { minutes in
                                selectedDurationMinutes = minutes
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                                    phase = .decisionHub
                                }
                            },
                            onCancel: {
                                finish(didProceed: false)
                            }
                        )
                    case .decisionHub:
                        decisionHubView
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showHealthyAlternativesSheet) {
            HealthyAlternativesSheet(
                targetApp: targetApp,
                onSelectAlternative: { item in
                    handleHealthyAlternativeSelected(item)
                }
            )
        }
        .sheet(isPresented: $showIntentionModal) {
            NavigationStack {
                IntentionPickerView(
                    targetApp: targetApp,
                    streakDays: repository.statsSummary().currentStreakDays,
                    selectedIntention: $selectedIntention,
                    onConfirm: { entry in
                        selectedIntention = entry
                        showIntentionModal = false
                    }
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.tr("common.close", defaultValue: "Close")) {
                            showIntentionModal = false
                        }
                    }
                }
            }
        }
        .onAppear {
            startDate = Date()
        }
    }

    // MARK: - Top Status Header

    private var topStatusBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SakuraPalette.sakuraBlush)
                Text(targetApp.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)

            if let activeFocusNote {
                Text(activeFocusNote)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(SakuraPalette.calmCyan)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
            }

            Spacer()

            Text(L10n.tr(mode.titleKey, defaultValue: mode.rawValue.capitalized))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(0.08)))
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Pre-Exercise Booster Delay

    private var preExerciseBoosterView: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(.white.opacity(0.12), lineWidth: 6)
                    .frame(width: 120, height: 120)

                Circle()
                    .trim(from: 0, to: preDelayTotal > 0 ? CGFloat(1 - (preDelayRemaining / preDelayTotal)) : 1)
                    .stroke(SakuraPalette.sakuraGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 120, height: 120)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.1), value: preDelayRemaining)

                VStack(spacing: 2) {
                    Text("\(max(1, Int(ceil(preDelayRemaining))))s")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L10n.Branding.mascotName)
                        .font(.caption2)
                        .foregroundStyle(SakuraPalette.sakuraBlush)
                }
            }

            VStack(spacing: 8) {
                Text(L10n.tr("intervention.booster_delay.title", defaultValue: "Take a moment before starting…"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                Text(L10n.tr("intervention.booster_delay.subtitle", defaultValue: "Focus booster is adding a mindful pause."))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)

            Spacer()
        }
        .task {
            while preDelayRemaining > 0 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                preDelayRemaining = max(0, preDelayRemaining - 0.1)
            }
            withAnimation(.easeInOut(duration: 0.35)) {
                phase = .runningExercise(resolvedExercise)
            }
        }
    }

    // MARK: - Exercise Runner Router (All 26 Concrete Cases)

    @ViewBuilder
    private func exerciseRunnerView(for exercise: InterventionExerciseType) -> some View {
        switch exercise {
        case .breathing:
            BreathingInterventionView(
                targetAppName: targetApp.displayName,
                duration: effectiveDuration,
                phrases: targetApp.customBreathingPhrases,
                accentColor: SakuraPalette.color(fromHex: boosterConfig.backgroundHexColor) ?? SakuraPalette.sakuraPink,
                hapticStyle: boosterConfig.hapticStyle,
                onComplete: handleExerciseCompleted
            )

        case .minimalBreathing:
            MinimalBreathingView(
                targetAppName: targetApp.displayName,
                duration: effectiveDuration,
                customPrompt: targetApp.customBreathingPhrases.first,
                hapticStyle: boosterConfig.hapticStyle,
                onComplete: handleExerciseCompleted
            )

        case .guidedBreathwork:
            GuidedBreathingView(
                initialPattern: targetApp.selectedGuidedPatterns.first ?? .boxBreathing,
                availablePatterns: targetApp.selectedGuidedPatterns.isEmpty ? GuidedBreathingPattern.allCases : targetApp.selectedGuidedPatterns,
                hapticStyle: boosterConfig.hapticStyle,
                onComplete: handleExerciseCompleted
            )

        case .followTheDot:
            FollowTheDotView(
                targetAppName: targetApp.displayName,
                duration: max(4, boosterConfig.followTheDotDurationSeconds),
                hapticStyle: boosterConfig.hapticStyle,
                onComplete: handleExerciseCompleted
            )

        case .blackScreen:
            BlackScreenView(
                targetAppName: targetApp.displayName,
                duration: max(4, boosterConfig.blackScreenDurationSeconds),
                onComplete: handleExerciseCompleted
            )

        case .rotatePhone:
            RotatePhoneView(
                targetAppName: targetApp.displayName,
                requiredRotations: boosterConfig.rotatePhoneCount,
                hapticStyle: boosterConfig.hapticStyle,
                onComplete: handleExerciseCompleted
            )

        case .mirror:
            MirrorInterventionView(
                targetAppName: targetApp.displayName,
                duration: max(6, effectiveDuration),
                onComplete: handleExerciseCompleted
            )

        case .typeRandomText:
            TypeRandomTextView(
                targetAppName: targetApp.displayName,
                length: boosterConfig.randomTextLength,
                useDyslexicFont: boosterConfig.randomTextUseDyslexicFont,
                onComplete: handleExerciseCompleted
            )

        case .mathProblem:
            MathInterventionView(
                targetAppName: targetApp.displayName,
                difficulty: boosterConfig.mathDifficulty,
                problemCount: boosterConfig.mathProblemCount,
                onComplete: handleExerciseCompleted
            )

        case .touchGrass:
            TouchGrassView(
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .loveYourSelf:
            AffirmationsView(
                mode: .loveYourSelf,
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .uSureAboutThat:
            AffirmationsView(
                mode: .uSureAboutThat,
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .deathBed:
            AffirmationsView(
                mode: .deathBed,
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .conversationalReflection:
            ConversationalReflectionView(
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted,
                onChooseHealthyAlternative: {
                    showHealthyAlternativesSheet = true
                }
            )

        case .askTimeLimit, .timeBudget:
            AskTimeLimitView(
                targetApp: targetApp,
                streakDays: repository.statsSummary().currentStreakDays,
                dailyBudgetMinutes: targetApp.dailyTimeBudgetMinutes,
                timeSpentTodayMinutes: Int(timeSpent24h / 60),
                onSelectDuration: { minutes in
                    selectedDurationMinutes = minutes
                    handleExerciseCompleted()
                },
                onCancel: {
                    finish(didProceed: false)
                }
            )

        case .streak:
            StreakChallengeView(
                targetApp: targetApp,
                currentStreakDays: repository.statsSummary().currentStreakDays,
                longestStreakDays: repository.statsSummary().longestStreakDays,
                onContinue: handleExerciseCompleted,
                onProtectStreakAndClose: {
                    finish(didProceed: false)
                }
            )

        case .journaling:
            JournalingInterventionView(
                targetAppName: targetApp.displayName,
                requiredWords: boosterConfig.journalingRequiredWords,
                customPrompts: boosterConfig.customPrompts,
                allowSkipWithExercise: SharedStore.primary.bool(forKey: SharedDefaultsKey.allowSkipWithIntervention, default: true),
                onCompleteAndContinue: { _ in
                    handleExerciseCompleted()
                },
                onSaveAndClose: { _ in
                    finish(didProceed: false)
                },
                onSkipToBreathing: {
                    withAnimation {
                        resolvedExercise = .breathing
                        phase = .runningExercise(.breathing)
                    }
                }
            )

        case .webView:
            WebViewInterventionView(
                targetAppName: targetApp.displayName,
                url: boosterConfig.webViewURLs.first ?? URL(string: "https://one-sec.app")!,
                onComplete: handleExerciseCompleted
            )

        case .photo:
            PhotoInterventionView(
                targetAppName: targetApp.displayName,
                duration: max(5, effectiveDuration),
                onComplete: handleExerciseCompleted
            )

        case .nfcScan:
            NFCUnlockView(
                targetAppId: targetApp.id,
                targetAppName: targetApp.displayName,
                onUnlocked: handleExerciseCompleted
            )

        case .parentalCode:
            ParentalCodeView(
                targetAppName: targetApp.displayName,
                expectedPINHash: boosterConfig.parentalPINHash ?? repository.cheatLockConfig.parentalCodeHash,
                onUnlocked: handleExerciseCompleted
            )

        case .lengo:
            LengoInterventionView(
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .structured:
            StructuredInterventionView(
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .foldPhone:
            FoldPhoneView(
                targetAppName: targetApp.displayName,
                onComplete: handleExerciseCompleted
            )

        case .emotionCheckIn:
            DeltaMoodCheckView(
                targetAppName: targetApp.displayName,
                moodBefore: $moodBefore,
                moodAfter: $moodAfter,
                isStandaloneExercise: true,
                onCompleteCheckIn: handleExerciseCompleted
            )

        case .random:
            BreathingInterventionView(
                targetAppName: targetApp.displayName,
                duration: effectiveDuration,
                phrases: targetApp.customBreathingPhrases,
                accentColor: SakuraPalette.sakuraPink,
                hapticStyle: boosterConfig.hapticStyle,
                onComplete: handleExerciseCompleted
            )
        }
    }

    private func handleExerciseCompleted() {
        InterventionHaptics.shared.triggerSuccess()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            if mode == .delayed && selectedDurationMinutes == nil {
                phase = .delayedDurationPick
            } else {
                phase = .decisionHub
            }
        }
    }

    // MARK: - Post-Exercise Decision Hub

    private var decisionHubView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                // Header
                VStack(spacing: 6) {
                    Text("🌸")
                        .font(.system(size: 38))
                    Text(L10n.tr("intervention.decision.title", defaultValue: "Pause complete"))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    if let minutes = selectedDurationMinutes {
                        Text(L10n.tr("intervention.decision.budget_pill", defaultValue: "Planned limit: %lld min", minutes))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SakuraPalette.calmCyan)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(SakuraPalette.calmCyan.opacity(0.16)))
                    }
                }
                .padding(.top, 8)

                // 24h Attempt & Time-Spent Summary + Time Since Last Use
                if targetApp.show24HourStatsOnIntervention && boosterConfig.show24hUsageStats {
                    usageSummary24hCard
                }

                // Optional Mood / Delta Mood Check
                if targetApp.requireMoodCheckIn || mode == .reIntervention {
                    DeltaMoodCheckView(
                        targetAppName: targetApp.displayName,
                        moodBefore: $moodBefore,
                        moodAfter: $moodAfter,
                        isStandaloneExercise: false,
                        onCompleteCheckIn: nil
                    )
                }

                // Optional Intention Picker
                if targetApp.requireIntentionPicker {
                    intentionSummaryCard
                }

                // Optional Healthy Alternatives Carousel
                if targetApp.showHealthyAlternatives && boosterConfig.showHealthyAlternatives {
                    healthyAlternativesCarousel
                }

                // Primary & Secondary Decision Buttons
                decisionButtonsSection
                    .padding(.top, 4)
                    .padding(.bottom, 28)
            }
            .padding(.horizontal, 20)
        }
    }

    private var usageSummary24hCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    L10n.tr("intervention.stats24h.header", defaultValue: "Last 24 Hours on %@", targetApp.displayName),
                    systemImage: "chart.bar.xaxis"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.78))
                Spacer()
            }

            HStack(spacing: 12) {
                statPill(
                    value: "\(attempts24h)",
                    label: L10n.tr("intervention.stats24h.attempts", defaultValue: "Open attempts"),
                    tint: SakuraPalette.sakuraBlush
                )
                statPill(
                    value: InterventionTimerFormat.formatDuration(timeSpent24h),
                    label: L10n.tr("intervention.stats24h.time_spent", defaultValue: "Time spent"),
                    tint: SakuraPalette.calmCyan
                )
                statPill(
                    value: InterventionTimerFormat.formatRelativeDate(lastOpenedAt),
                    label: L10n.tr("intervention.stats24h.last_used", defaultValue: "Last used"),
                    tint: SakuraPalette.warmAmber
                )
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, tint: SakuraPalette.sakuraPink)
    }

    private func statPill(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.68))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.06)))
    }

    private var intentionSummaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("intervention.intention_question", defaultValue: "What’s your intention of opening %@ this time?", targetApp.displayName))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    showIntentionModal = true
                } label: {
                    Text(selectedIntention == nil ? L10n.tr("common.pick", defaultValue: "Pick") : L10n.tr("common.edit", defaultValue: "Edit"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SakuraPalette.sakuraBlush)
                }
            }

            if let intention = selectedIntention {
                HStack(spacing: 10) {
                    Text(intention.emoji)
                        .font(.title2)
                    Text(intention.intentionText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(SakuraPalette.sageGreen)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SakuraPalette.sageGreen.opacity(0.14)))
            } else {
                IntentionPickerView(
                    targetApp: targetApp,
                    streakDays: repository.statsSummary().currentStreakDays,
                    selectedIntention: $selectedIntention,
                    isCompact: true,
                    onConfirm: { entry in
                        selectedIntention = entry
                    }
                )
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, tint: SakuraPalette.calmCyan)
    }

    private var healthyAlternativesCarousel: some View {
        let items = HealthyAlternativesCatalog.resolvedItems(from: repository)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("healthy.title", defaultValue: "Healthy Alternatives"), systemImage: "leaf.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SakuraPalette.sageGreen)
                Spacer()
                Button {
                    showHealthyAlternativesSheet = true
                } label: {
                    Text(L10n.tr("healthy.see_all", defaultValue: "See all"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items.prefix(6)) { item in
                        Button {
                            handleHealthyAlternativeSelected(item)
                        } label: {
                            HStack(spacing: 8) {
                                Text(item.emoji)
                                    .font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if let mins = item.durationEstimateMinutes {
                                        Text("\(mins)m")
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.65))
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(.white.opacity(0.12), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, tint: SakuraPalette.sageGreen)
    }

    private var decisionButtonsSection: some View {
        VStack(spacing: 12) {
            // Featured Primary Action: Don't open [App]
            Button {
                finish(didProceed: false)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "hand.raised.slash.fill")
                        .font(.headline)
                    Text(L10n.Shield.dontWantToOpen(appName: targetApp.displayName))
                        .font(.headline.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [SakuraPalette.sakuraPink, Color(red: 0.78, green: 0.25, blue: 0.45)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .shadow(color: SakuraPalette.sakuraPink.opacity(0.42), radius: 14, y: 6)
                )
            }
            .buttonStyle(.plain)

            // Secondary Action: I want to open [App]
            Button {
                finish(didProceed: true)
            } label: {
                HStack(spacing: 8) {
                    Text(L10n.tr("intervention.action.want_to_open", defaultValue: "I want to open %@", targetApp.displayName))
                        .font(.subheadline.weight(.medium))
                    if let minutes = selectedDurationMinutes {
                        Text("(\(minutes)m)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
                .foregroundStyle(.white.opacity(0.84))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    Capsule(style: .continuous)
                        .fill(.white.opacity(0.08))
                        .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
            .disabled(targetApp.requireIntentionPicker && selectedIntention == nil)
            .opacity(targetApp.requireIntentionPicker && selectedIntention == nil ? 0.5 : 1.0)
        }
    }

    // MARK: - Logging & Completion

    private func handleHealthyAlternativeSelected(_ item: HealthyAlternativeItem) {
        showHealthyAlternativesSheet = false
        if let scheme = item.urlSchemeOrIdentifier, let url = URL(string: scheme) {
            #if canImport(UIKit)
            UIApplication.shared.open(url)
            #endif
        }
        finish(didProceed: false)
    }

    private func finish(didProceed: Bool) {
        let elapsed = max(1, Date().timeIntervalSince(startDate))
        let now = Date()

        // Persist intention with final outcome & mood metadata
        var finalIntention = selectedIntention
        if var intention = finalIntention {
            intention.didContinueToApp = didProceed
            intention.moodBefore = moodBefore
            intention.moodAfter = moodAfter
            repository.saveIntention(intention)
            finalIntention = intention
        }

        if didProceed {
            let estimatedDuration = TimeInterval((selectedDurationMinutes ?? targetApp.reInterventionIntervalMinutes) * 60)
            repository.recordOpenAttempt(
                appId: targetApp.id,
                didContinue: true,
                durationSeconds: estimatedDuration,
                estimatedSecondsSaved: 0,
                at: now
            )

            // Schedule re-intervention deadline when applicable
            if targetApp.reInterventionEnabled || mode == .delayed || mode == .alwaysAsk || mode == .reIntervention {
                let sliceMinutes = selectedDurationMinutes ?? targetApp.reInterventionIntervalMinutes
                let deadline = now.addingTimeInterval(TimeInterval(max(1, sliceMinutes) * 60))
                repository.setReInterventionDeadline(deadline, forAppId: targetApp.id)
            }
        } else {
            repository.recordPreventedAttempt(
                appId: targetApp.id,
                estimatedSecondsSaved: 180,
                at: now
            )
            repository.clearReInterventionDeadline(forAppId: targetApp.id)
        }

        // Accumulate mindful minutes into SharedStore for Stats & Widgets
        logMindfulSeconds(elapsed)

        let outcome = InterventionOutcome(
            didProceed: didProceed,
            selectedDurationMinutes: selectedDurationMinutes,
            selectedIntention: finalIntention,
            moodBefore: moodBefore,
            moodAfter: moodAfter,
            exerciseUsed: resolvedExercise,
            elapsedSeconds: elapsed
        )

        onComplete(outcome)
        dismiss()
    }

    private func logMindfulSeconds(_ seconds: TimeInterval) {
        let mindfulMinutesToAdd = max(0.05, seconds / 60.0)
        var metrics = repository.dailyMetrics(days: 30)
        let todayStart = Calendar.current.startOfDay(for: Date())
        if let idx = metrics.firstIndex(where: { $0.appId == targetApp.id && Calendar.current.isDate($0.date, inSameDayAs: todayStart) }) {
            metrics[idx].mindfulMinutes += mindfulMinutesToAdd
            SharedStore.primary.setCodable(metrics, forKey: SharedDefaultsKey.dailyAttemptMetrics)
        }
    }
}
