import SharedKit
import SwiftUI

public struct AppConfigurationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: AppStateViewModel
    @ObservedObject private var storeKit = StoreKitManager.shared

    @State private var config: TargetAppConfig
    @State private var booster: InterventionBoosterConfig
    @State private var newPhraseText: String = ""
    @State private var isAddingSchedule: Bool = false
    @State private var newScheduleName: String = ""
    @State private var newScheduleStartHour: Int = 9
    @State private var newScheduleEndHour: Int = 18
    @State private var newScheduleWeekdays: Set<Weekday> = Weekday.workdays
    @State private var isCustomizationLockAlertPresented: Bool = false

    public init(appConfig: TargetAppConfig, viewModel: AppStateViewModel) {
        self.viewModel = viewModel
        _config = State(initialValue: appConfig)
        _booster = State(initialValue: viewModel.boosterConfig)
    }

    private let colorSwatches: [(name: String, hex: String?)] = [
        ("Default", nil),
        ("Sakura Pink", "#E55C8A"),
        ("OneSec Cyan", "#52D6EB"),
        ("Midnight", "#141118"),
        ("Matcha", "#41BE91"),
        ("Deep Indigo", "#29274C")
    ]

    public var body: some View {
        NavigationStack {
            Form {
                appHeaderSection
                interventionModeSection
                exercisesSection
                guidedPatternsSection
                boosterCustomizationSection
                integrationsSection
                schedulesAndFocusSection
                actionsSection
            }
            .navigationTitle(config.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", defaultValue: "Cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.save", defaultValue: "Save")) {
                        saveChanges()
                    }
                    .fontWeight(.bold)
                }
            }
            .alert(L10n.tr("cheatlock.layer2.customization", defaultValue: "Customization Lock Active"), isPresented: $isCustomizationLockAlertPresented) {
                Button(L10n.tr("cheatlock.complete_exercise", defaultValue: "Run Unlock Intervention")) {
                    viewModel.launchIntervention(for: config, mode: .immediate, forcedExercise: .breathing)
                }
                Button(L10n.tr("common.cancel", defaultValue: "Cancel"), role: .cancel) {}
            } message: {
                Text(L10n.tr("cheatlock.customization_desc", defaultValue: "Customization Lock is enabled. Complete an enforced intervention before removing protected apps."))
            }
            .sheet(isPresented: $isAddingSchedule) {
                addScheduleSheet
            }
        }
    }

    private var appHeaderSection: some View {
        Section {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(SakuraTheme.sakuraCardGradient)
                        .frame(width: 48, height: 48)
                    Image(systemName: config.isWebsite ? "globe" : "app.badge.fill")
                        .font(.title3)
                        .foregroundStyle(SakuraTheme.sakuraPink)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(config.displayName)
                        .sakuraAccessibleFont(size: 17, weight: .bold)
                    Text(config.urlScheme ?? config.websiteHost ?? config.bundleIdentifier ?? config.id)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $config.isEnabled)
                    .labelsHidden()
                    .tint(SakuraTheme.sakuraPink)
            }

            HStack {
                Label(
                    L10n.tr("overview.attempts_24h_count", defaultValue: "24h Attempts: %lld", viewModel.attemptsLast24h(for: config.id)),
                    systemImage: "arrow.up.right.square"
                )
                Spacer()
                Text(SakuraTheme.formatHoursMinutes(viewModel.timeSpentLast24h(for: config.id)))
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
    }

    private var interventionModeSection: some View {
        Section(L10n.tr("config.section.mode", defaultValue: "Intervention Mode")) {
            ForEach(InterventionMode.allCases) { mode in
                let isLocked = !storeKit.isModeUnlocked(mode, currentAppCount: viewModel.targetApps.count)
                Button {
                    if isLocked {
                        viewModel.presentPaywall(for: .unlimitedApps)
                    } else {
                        config.interventionMode = mode
                        if mode == .delayed || mode == .alwaysAsk {
                            config.reInterventionEnabled = true
                        }
                    }
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: mode.systemImage)
                            .foregroundStyle(config.interventionMode == mode ? SakuraTheme.sakuraPink : .secondary)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(L10n.tr(mode.titleKey, defaultValue: mode.rawValue.capitalized))
                                    .foregroundStyle(.primary)
                                    .fontWeight(config.interventionMode == mode ? .bold : .regular)
                                if isLocked {
                                    Text("PRO")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                                        .foregroundStyle(SakuraTheme.sakuraPink)
                                }
                            }
                            Text(L10n.tr(mode.descriptionKey, defaultValue: mode.rawValue))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if config.interventionMode == mode {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(SakuraTheme.sakuraPink)
                        }
                    }
                }
            }

            if config.interventionMode == .delayed {
                Stepper(
                    L10n.tr("config.delayed_grace", defaultValue: "Grace Window: %lld min", config.delayedGraceMinutes),
                    value: $config.delayedGraceMinutes,
                    in: 1...30
                )
            }

            Toggle(
                L10n.tr("mode.reIntervention.title", defaultValue: "Re-Intervention (Doomscroll Brake)"),
                isOn: $config.reInterventionEnabled
            )
            .tint(SakuraTheme.sakuraPink)

            if config.reInterventionEnabled {
                Stepper(
                    L10n.tr("config.reintervention_interval", defaultValue: "Re-Intervene Every: %lld min", config.reInterventionIntervalMinutes),
                    value: $config.reInterventionIntervalMinutes,
                    in: 1...60
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L10n.tr("mode.intentionalSwitch.title", defaultValue: "Intentional App Switching"))
                    Spacer()
                    Text("\(Int(config.intentionalSwitchingWindowSeconds))s")
                        .foregroundStyle(.secondary)
                }
                Slider(value: $config.intentionalSwitchingWindowSeconds, in: 0...300, step: 15)
                    .tint(SakuraTheme.oneSecCyan)
            }
        }
    }

    private var exercisesSection: some View {
        Section {
            Toggle(L10n.tr("config.randomize_exercise", defaultValue: "Randomize Selected Exercises"), isOn: $config.randomizeExercise)
                .tint(SakuraTheme.sakuraPink)

            ForEach(InterventionExerciseType.selectableConcreteExercises) { exercise in
                let isSelected = config.selectedExerciseTypes.contains(exercise)
                let unlocked = storeKit.isExerciseUnlocked(exercise)

                Button {
                    if !unlocked {
                        viewModel.presentPaywall(for: .advancedExercises)
                        return
                    }
                    if isSelected {
                        if config.selectedExerciseTypes.count > 1 {
                            config.selectedExerciseTypes.removeAll { $0 == exercise }
                        }
                    } else {
                        config.selectedExerciseTypes.append(exercise)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: exercise.systemImage)
                            .foregroundStyle(isSelected ? SakuraTheme.sakuraPink : .secondary)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(L10n.tr(exercise.titleKey, defaultValue: exercise.rawValue))
                                    .foregroundStyle(.primary)
                                if !unlocked {
                                    Text("PRO")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                                        .foregroundStyle(SakuraTheme.sakuraPink)
                                }
                            }
                            Text(L10n.tr(exercise.descriptionKey, defaultValue: ""))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? SakuraTheme.sakuraPink : .secondary)
                    }
                }
            }
        } header: {
            Text(L10n.tr("config.section.exercises", defaultValue: "Intervention Exercises (Multi-Select)"))
        }
    }

    @ViewBuilder
    private var guidedPatternsSection: some View {
        if config.selectedExerciseTypes.contains(.guidedBreathwork) {
            Section(L10n.tr("config.section.guided_breathwork", defaultValue: "Guided Breathwork Patterns (9 ODR Audios)")) {
                ForEach(GuidedBreathingPattern.allCases) { pattern in
                    let selected = config.selectedGuidedPatterns.contains(pattern)
                    Button {
                        if selected {
                            if config.selectedGuidedPatterns.count > 1 {
                                config.selectedGuidedPatterns.removeAll { $0 == pattern }
                            }
                        } else {
                            config.selectedGuidedPatterns.append(pattern)
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr(pattern.titleKey, defaultValue: pattern.rawValue))
                                    .foregroundStyle(.primary)
                                Text(L10n.tr(pattern.subtitleKey, defaultValue: ""))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(SakuraTheme.sakuraPink)
                            }
                        }
                    }
                }
            }
        }
    }

    private var boosterCustomizationSection: some View {
        Section(L10n.tr("config.section.boosters", defaultValue: "Exercise Customization & Boosters")) {
            Picker(L10n.tr("config.breathing_duration", defaultValue: "Breathing Duration"), selection: $booster.breathingDurationPreset) {
                ForEach(BreathingDurationPreset.allCases) { preset in
                    Text(L10n.tr(preset.titleKey, defaultValue: preset.rawValue)).tag(preset)
                }
            }

            if booster.breathingDurationPreset == .custom {
                Stepper(
                    L10n.tr("config.custom_seconds", defaultValue: "Custom Duration: %llds", Int(booster.customBreathingDurationSeconds)),
                    value: $booster.customBreathingDurationSeconds,
                    in: 3...120,
                    step: 1
                )
            }

            Picker(L10n.tr("config.haptics", defaultValue: "Haptic Feedback"), selection: $booster.hapticStyle) {
                ForEach(HapticFeedbackStyle.allCases) { style in
                    Text(L10n.tr(style.titleKey, defaultValue: style.rawValue)).tag(style)
                }
            }

            Stepper(
                L10n.tr("config.rotate_count", defaultValue: "Rotate Phone Reps: %lldx", booster.rotatePhoneCount),
                value: $booster.rotatePhoneCount,
                in: 1...10
            )

            Picker(L10n.tr("config.math_difficulty", defaultValue: "Math Difficulty"), selection: $booster.mathDifficulty) {
                ForEach(MathDifficulty.allCases) { diff in
                    Text(L10n.tr(diff.titleKey, defaultValue: diff.rawValue)).tag(diff)
                }
            }

            Stepper(
                L10n.tr("config.random_text_length", defaultValue: "Random Text Length: %lld", booster.randomTextLength),
                value: $booster.randomTextLength,
                in: 6...32
            )

            Stepper(
                L10n.tr("config.journal_min_words", defaultValue: "Journaling Min Words: %lld", booster.journalingRequiredWords),
                value: $booster.journalingRequiredWords,
                in: 5...100,
                step: 5
            )

            Toggle(L10n.tr("config.escalate_24h", defaultValue: "Escalate Duration with 24h Usage"), isOn: $booster.escalateDurationWith24hUsage)
                .tint(SakuraTheme.sakuraPink)

            Toggle(L10n.tr("config.show_24h_stats", defaultValue: "Show 24h Stats During Exercise"), isOn: $config.show24HourStatsOnIntervention)
                .tint(SakuraTheme.sakuraPink)

            Toggle(L10n.tr("config.show_healthy_alt", defaultValue: "Show Healthy Alternatives"), isOn: $config.showHealthyAlternatives)
                .tint(SakuraTheme.sakuraPink)

            Toggle(L10n.tr("config.require_intention", defaultValue: "Ask Intention Before Opening"), isOn: $config.requireIntentionPicker)
                .tint(SakuraTheme.sakuraPink)

            Toggle(L10n.tr("config.require_mood", defaultValue: "Emotion / Mood Check-In"), isOn: $config.requireMoodCheckIn)
                .tint(SakuraTheme.sakuraPink)

            // Custom Background Color
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tr("config.bg_color", defaultValue: "Exercise Background Tint"))
                    .font(.subheadline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(colorSwatches, id: \.name) { swatch in
                            let selected = booster.backgroundHexColor == swatch.hex
                            Button {
                                booster.backgroundHexColor = swatch.hex
                            } label: {
                                Text(swatch.name)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selected ? SakuraTheme.sakuraPink : Color.secondary.opacity(0.15), in: Capsule())
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Custom Breathing Phrases
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tr("config.custom_phrases", defaultValue: "Custom Mindful Phrases"))
                    .font(.subheadline)
                HStack {
                    TextField(L10n.tr("config.phrase_placeholder", defaultValue: "e.g., Breathe with Mèo Sakura..."), text: $newPhraseText)
                    Button(L10n.tr("common.add", defaultValue: "Add")) {
                        let trimmed = newPhraseText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        config.customBreathingPhrases.append(trimmed)
                        newPhraseText = ""
                    }
                    .disabled(newPhraseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(config.customBreathingPhrases, id: \.self) { phrase in
                    HStack {
                        Text("“\(phrase)”")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            config.customBreathingPhrases.removeAll { $0 == phrase }
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                    }
                }
            }
        }
    }

    private var integrationsSection: some View {
        Section(L10n.tr("config.section.integrations", defaultValue: "Integrations")) {
            Toggle(isOn: $viewModel.lengoIntegrationEnabled) {
                Label(L10n.tr("exercise.lengo.title", defaultValue: "LENGO Vocabulary Gate"), systemImage: "character.book.closed.fill")
            }
            .tint(SakuraTheme.oneSecCyan)

            Toggle(isOn: $viewModel.structuredIntegrationEnabled) {
                Label(L10n.tr("exercise.structured.title", defaultValue: "Structured Task Contingency"), systemImage: "checklist")
            }
            .tint(SakuraTheme.oneSecCyan)

            Toggle(isOn: $config.enableMoneyCoachIntervention) {
                Label(L10n.tr("config.moneycoach", defaultValue: "MoneyCoach Budget Prompt"), systemImage: "dollarsign.circle")
            }
            .tint(SakuraTheme.oneSecCyan)
        }
    }

    private var schedulesAndFocusSection: some View {
        Section(L10n.tr("config.section.schedules_focus", defaultValue: "Intervention Schedules & Focus Filters")) {
            let appSchedules = viewModel.interventionSchedules.filter { $0.targetAppIds.isEmpty || $0.targetAppIds.contains(config.id) }
            if appSchedules.isEmpty {
                Text(L10n.tr("config.no_schedules", defaultValue: "Active 24/7 (no schedule filter applied)."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(appSchedules) { schedule in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(schedule.name).fontWeight(.semibold)
                            Text(String(format: "%02d:%02d – %02d:%02d", schedule.defaultWindow.startHour, schedule.defaultWindow.startMinute, schedule.defaultWindow.endHour, schedule.defaultWindow.endMinute))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: schedule.isEnabled ? "checkmark.circle.fill" : "pause.circle")
                            .foregroundStyle(schedule.isEnabled ? SakuraTheme.matchaMint : .secondary)
                    }
                }
            }

            Button {
                isAddingSchedule = true
            } label: {
                Label(L10n.tr("config.add_schedule", defaultValue: "Add Intervention Schedule"), systemImage: "calendar.badge.plus")
            }

            if !viewModel.focusFilterRules.isEmpty {
                ForEach(viewModel.focusFilterRules) { rule in
                    HStack {
                        Label(rule.focusName, systemImage: "moon.circle.fill")
                        Spacer()
                        Text(L10n.tr(rule.behavior.titleKey, defaultValue: rule.behavior.rawValue))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var actionsSection: some View {
        Section {
            Button {
                saveChanges(shouldDismiss: false)
                viewModel.launchIntervention(for: config, mode: config.interventionMode)
            } label: {
                Label(L10n.tr("overview.test_intervention", defaultValue: "Test This App's Intervention"), systemImage: "play.circle.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(SakuraTheme.sakuraPink)
            }

            Button(role: .destructive) {
                if viewModel.cheatLock.customizationLockEnabled {
                    isCustomizationLockAlertPresented = true
                } else {
                    viewModel.removeTargetApp(id: config.id)
                    dismiss()
                }
            } label: {
                Label(L10n.tr("config.remove_app", defaultValue: "Remove Target App"), systemImage: "trash")
            }
        }
    }

    private var addScheduleSheet: some View {
        NavigationStack {
            Form {
                TextField(L10n.tr("config.schedule_name", defaultValue: "Schedule Name (e.g. Work Hours)"), text: $newScheduleName)
                Stepper("Start Hour: \(newScheduleStartHour):00", value: $newScheduleStartHour, in: 0...23)
                Stepper("End Hour: \(newScheduleEndHour):00", value: $newScheduleEndHour, in: 0...23)
                VStack(alignment: .leading) {
                    Text("Weekdays").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        ForEach(Weekday.allCases) { day in
                            let active = newScheduleWeekdays.contains(day)
                            Button(L10n.tr(day.shortLocalizationKey, defaultValue: String(day.rawValue))) {
                                if active { newScheduleWeekdays.remove(day) } else { newScheduleWeekdays.insert(day) }
                            }
                            .font(.caption.weight(.bold))
                            .padding(8)
                            .background(active ? SakuraTheme.sakuraPink : Color.secondary.opacity(0.15), in: Circle())
                            .foregroundStyle(active ? .white : .primary)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(L10n.tr("config.add_schedule", defaultValue: "New Intervention Schedule"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", defaultValue: "Cancel")) { isAddingSchedule = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.add", defaultValue: "Add")) {
                        let schedule = InterventionSchedule(
                            name: newScheduleName.isEmpty ? "Focus Schedule" : newScheduleName,
                            targetAppIds: [config.id],
                            defaultWindow: TimeRange(startHour: newScheduleStartHour, endHour: newScheduleEndHour),
                            activeWeekdays: newScheduleWeekdays
                        )
                        var current = viewModel.interventionSchedules
                        current.append(schedule)
                        viewModel.saveInterventionSchedules(current)
                        isAddingSchedule = false
                    }
                }
            }
        }
    }

    private func saveChanges(shouldDismiss: Bool = true) {
        viewModel.saveBoosterConfig(booster)
        viewModel.upsertTargetApp(config)
        if shouldDismiss {
            dismiss()
        }
    }
}
