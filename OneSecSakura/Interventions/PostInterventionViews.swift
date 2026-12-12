import Foundation
import SharedKit
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

// MARK: - 1. IntentionPickerView

public struct IntentionPickerView: View {
    public let targetApp: TargetAppConfig
    public let streakDays: Int
    @Binding public var selectedIntention: IntentionEntry?
    public let isCompact: Bool
    public let onConfirm: (IntentionEntry) -> Void

    @State private var customText: String = ""
    @State private var selectedEmoji: String = "💬"
    @State private var recentEntries: [IntentionEntry] = []

    private let emojiChoices: [String] = ["💬", "🔍", "🎨", "📰", "✨", "😌", "📸", "🛒", "🎵", "📚"]

    private let defaultPresets: [(emoji: String, text: String)] = [
        ("💬", "Reply to a message"),
        ("🔍", "Look up specific info"),
        ("🎨", "Find creative inspiration"),
        ("✨", "Post or share something"),
        ("📰", "Quick 2-min update"),
        ("😌", "Take a short break")
    ]

    public init(
        targetApp: TargetAppConfig,
        streakDays: Int = 0,
        selectedIntention: Binding<IntentionEntry?>,
        isCompact: Bool = false,
        onConfirm: @escaping (IntentionEntry) -> Void
    ) {
        self.targetApp = targetApp
        self.streakDays = streakDays
        self._selectedIntention = selectedIntention
        self.isCompact = isCompact
        self.onConfirm = onConfirm
    }

    private var mergedPresets: [(emoji: String, text: String)] {
        var seen: Set<String> = []
        var combined: [(emoji: String, text: String)] = []

        for entry in recentEntries where entry.originatingAppId == targetApp.id {
            let key = entry.intentionText.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                combined.append((entry.emoji, entry.intentionText))
            }
        }
        for preset in defaultPresets {
            let key = preset.text.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                combined.append(preset)
            }
        }
        return Array(combined.prefix(8))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !isCompact {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.tr("intervention.intention_question", defaultValue: "What’s your intention of opening %@ this time?", targetApp.displayName))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                        Text(L10n.tr("intervention.intention.subtitle", defaultValue: "Naming why helps avoid mindless scrolling."))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer()
                    streakBadge
                }
            } else {
                HStack {
                    Spacer()
                    streakBadge
                }
            }

            // Emoji-matched quick intention grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Array(mergedPresets.enumerated()), id: \.offset) { _, preset in
                    let isSelected = selectedIntention?.intentionText == preset.text
                    Button {
                        selectPreset(emoji: preset.emoji, text: preset.text)
                    } label: {
                        HStack(spacing: 8) {
                            Text(preset.emoji)
                                .font(.body)
                            Text(preset.text)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? SakuraPalette.sakuraPink.opacity(0.45) : Color.white.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isSelected ? SakuraPalette.sakuraBlush : Color.white.opacity(0.10), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Custom typed intention row
            HStack(spacing: 8) {
                Menu {
                    ForEach(emojiChoices, id: \.self) { emoji in
                        Button(emoji) {
                            selectedEmoji = emoji
                        }
                    }
                } label: {
                    Text(selectedEmoji)
                        .font(.title3)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(.white.opacity(0.10)))
                }

                TextField(
                    "",
                    text: $customText,
                    prompt: Text(L10n.tr("intervention.intention.custom_placeholder", defaultValue: "Or type custom intention…"))
                        .foregroundColor(.white.opacity(0.42))
                )
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
                .onChange(of: customText) { value in
                    selectedEmoji = Self.matchedEmoji(for: value, fallback: selectedEmoji)
                }

                Button {
                    let trimmed = customText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    selectPreset(emoji: selectedEmoji, text: trimmed)
                    customText = ""
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(customText.trimmingCharacters(in: .whitespaces).isEmpty ? Color.white.opacity(0.3) : SakuraPalette.calmCyan)
                }
                .disabled(customText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(isCompact ? 0 : 20)
        .onAppear {
            recentEntries = AppGroupRepository.shared.recentIntentions(limit: 25)
        }
    }

    private var streakBadge: some View {
        Label("\(streakDays)d", systemImage: "flame.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(SakuraPalette.warmAmber)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(SakuraPalette.warmAmber.opacity(0.16)))
    }

    private func selectPreset(emoji: String, text: String) {
        let entry = IntentionEntry(
            emoji: emoji,
            intentionText: text,
            originatingAppId: targetApp.id,
            originatingAppName: targetApp.displayName
        )
        selectedIntention = entry
        AppGroupRepository.shared.saveIntention(entry)
        InterventionHaptics.shared.triggerPhaseCue(style: .soft, intensity: 0.5)
        onConfirm(entry)
    }

    public static func matchedEmoji(for text: String, fallback: String) -> String {
        let lower = text.lowercased()
        if lower.contains("msg") || lower.contains("reply") || lower.contains("chat") || lower.contains("dm") { return "💬" }
        if lower.contains("search") || lower.contains("look") || lower.contains("find") { return "🔍" }
        if lower.contains("art") || lower.contains("design") || lower.contains("inspo") { return "🎨" }
        if lower.contains("news") || lower.contains("read") { return "📰" }
        if lower.contains("shop") || lower.contains("buy") { return "🛒" }
        if lower.contains("music") || lower.contains("song") { return "🎵" }
        if lower.contains("photo") || lower.contains("pic") { return "📸" }
        return fallback
    }
}

// MARK: - 2. DeltaMoodCheckView (Before / After Mood Valence Slider & Pills)

public struct DeltaMoodCheckView: View {
    public let targetAppName: String
    @Binding public var moodBefore: MoodValence?
    @Binding public var moodAfter: MoodValence?
    public let isStandaloneExercise: Bool
    public let onCompleteCheckIn: (() -> Void)?

    @State private var sliderValue: Double = 2.0

    public init(
        targetAppName: String,
        moodBefore: Binding<MoodValence?>,
        moodAfter: Binding<MoodValence?>,
        isStandaloneExercise: Bool = false,
        onCompleteCheckIn: (() -> Void)? = nil
    ) {
        self.targetAppName = targetAppName
        self._moodBefore = moodBefore
        self._moodAfter = moodAfter
        self.isStandaloneExercise = isStandaloneExercise
        self.onCompleteCheckIn = onCompleteCheckIn
    }

    private let allMoods = MoodValence.allCases

    private func score(for mood: MoodValence) -> Int {
        switch mood {
        case .veryUnpleasant: return 0
        case .unpleasant: return 1
        case .neutral: return 2
        case .pleasant: return 3
        case .veryPleasant: return 4
        }
    }

    private func deltaBadgeText() -> (text: String, color: Color)? {
        guard let before = moodBefore, let after = moodAfter else { return nil }
        let diff = score(for: after) - score(for: before)
        if diff > 0 {
            return ("+\(diff) Improved", SakuraPalette.sageGreen)
        } else if diff < 0 {
            return ("\(diff) Drained", SakuraPalette.sakuraPink)
        } else {
            return ("Steady", SakuraPalette.calmCyan)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    L10n.tr("intervention.mood_question", defaultValue: "How did %@ make you feel?", targetAppName),
                    systemImage: "face.smiling"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                Spacer()
                if let delta = deltaBadgeText() {
                    Text(delta.text)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(delta.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(delta.color.opacity(0.18)))
                }
            }

            // Before Mood Row
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("intervention.mood.before", defaultValue: "Before"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.65))
                moodPillsRow(selection: $moodBefore)
            }

            // After / Current Mood Row + Interactive Valence Slider
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("intervention.mood.after", defaultValue: "Right now"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.65))
                moodPillsRow(selection: $moodAfter)

                Slider(value: $sliderValue, in: 0...4, step: 1)
                    .tint(SakuraPalette.sakuraBlush)
                    .onChange(of: sliderValue) { newVal in
                        let idx = min(allMoods.count - 1, max(0, Int(newVal.rounded())))
                        moodAfter = allMoods[idx]
                    }
            }

            if isStandaloneExercise, let onCompleteCheckIn {
                Button {
                    if moodBefore == nil { moodBefore = .neutral }
                    if moodAfter == nil { moodAfter = .neutral }
                    InterventionHaptics.shared.triggerSuccess()
                    onCompleteCheckIn()
                } label: {
                    Text(L10n.tr("intervention.mood.save_checkin", defaultValue: "Save Mood Check-In"))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, tint: SakuraPalette.sakuraBlush)
        .padding(.horizontal, isStandaloneExercise ? 20 : 0)
    }

    private func moodPillsRow(selection: Binding<MoodValence?>) -> some View {
        HStack(spacing: 8) {
            ForEach(allMoods) { mood in
                let isSelected = selection.wrappedValue == mood
                Button {
                    selection.wrappedValue = mood
                    if selection.wrappedValue == moodAfter {
                        sliderValue = Double(score(for: mood))
                    }
                    InterventionHaptics.shared.triggerPhaseCue(style: .soft, intensity: 0.4)
                } label: {
                    VStack(spacing: 3) {
                        Text(mood.defaultEmoji)
                            .font(.title3)
                        Text(L10n.tr(mood.titleKey, defaultValue: mood.rawValue))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(isSelected ? 1 : 0.68))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? SakuraPalette.sakuraPink.opacity(0.45) : Color.white.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? SakuraPalette.sakuraBlush : Color.clear, lineWidth: 1.2)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 3. HealthyAlternativesSheet

public enum HealthyAlternativesCatalog {
    public static let defaults: [HealthyAlternativeItem] = [
        HealthyAlternativeItem(
            title: "Take a 5-min walk outside",
            subtitle: "Fresh air & sunlight reset",
            emoji: "🚶",
            category: .activity,
            durationEstimateMinutes: 5
        ),
        HealthyAlternativeItem(
            title: "Brew warm tea with Mèo Sakura",
            subtitle: "Mindful hydration break",
            emoji: "🍵",
            category: .activity,
            durationEstimateMinutes: 3
        ),
        HealthyAlternativeItem(
            title: "Stretch shoulders & neck",
            subtitle: "Release screen posture tension",
            emoji: "🧘",
            category: .activity,
            durationEstimateMinutes: 3
        ),
        HealthyAlternativeItem(
            title: "Call a close friend",
            subtitle: "Real voice connection",
            emoji: "📞",
            category: .contactCall,
            urlSchemeOrIdentifier: "tel://",
            durationEstimateMinutes: 10
        ),
        HealthyAlternativeItem(
            title: "Text family hello",
            subtitle: "Send a quick thoughtful note",
            emoji: "💌",
            category: .contactText,
            urlSchemeOrIdentifier: "sms://",
            durationEstimateMinutes: 2
        ),
        HealthyAlternativeItem(
            title: "Saved Reading List",
            subtitle: "Open your intentional articles",
            emoji: "📖",
            category: .readingList,
            urlSchemeOrIdentifier: "onesec://reading-list",
            durationEstimateMinutes: 8
        ),
        HealthyAlternativeItem(
            title: "Open Kindle / Books",
            subtitle: "Read a chapter instead",
            emoji: "📚",
            category: .goodApp,
            urlSchemeOrIdentifier: "ibooks://",
            durationEstimateMinutes: 15
        ),
        HealthyAlternativeItem(
            title: "Practice LENGO Vocab",
            subtitle: "Learn 5 new words",
            emoji: "🗣️",
            category: .goodApp,
            urlSchemeOrIdentifier: "lengo://",
            durationEstimateMinutes: 5
        ),
        HealthyAlternativeItem(
            title: "Run Mindful Shortcut",
            subtitle: "Trigger Apple Shortcuts routine",
            emoji: "⚡️",
            category: .shortcut,
            urlSchemeOrIdentifier: "shortcuts://",
            durationEstimateMinutes: 3
        )
    ]

    public static func resolvedItems(from repository: AppGroupRepository = .shared) -> [HealthyAlternativeItem] {
        let saved = repository.healthyAlternatives().filter(\.isEnabled)
        return saved.isEmpty ? defaults : saved
    }
}

public struct HealthyAlternativesSheet: View {
    public let targetApp: TargetAppConfig
    public let onSelectAlternative: (HealthyAlternativeItem) -> Void

    @State private var selectedCategory: HealthyAlternativeCategory?
    @State private var items: [HealthyAlternativeItem] = []
    @State private var newCustomTitle: String = ""
    @State private var newCustomEmoji: String = "🌿"
    @Environment(\.dismiss) private var dismiss

    private let featuredCategories: [HealthyAlternativeCategory] = [
        .activity, .contactCall, .contactText, .readingList, .goodApp, .shortcut
    ]

    public init(
        targetApp: TargetAppConfig,
        onSelectAlternative: @escaping (HealthyAlternativeItem) -> Void
    ) {
        self.targetApp = targetApp
        self.onSelectAlternative = onSelectAlternative
    }

    private var filteredItems: [HealthyAlternativeItem] {
        guard let selectedCategory else { return items }
        return items.filter { $0.category == selectedCategory }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                SakuraPalette.ambientBackgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.tr("healthy.sheet.subtitle", defaultValue: "Choose something nourishing instead of %@:", targetApp.displayName))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.78))
                            .padding(.horizontal, 20)

                        // Category filter pills
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                categoryPill(title: L10n.tr("common.all", defaultValue: "All"), category: nil)
                                ForEach(featuredCategories) { category in
                                    categoryPill(
                                        title: L10n.tr(category.titleKey, defaultValue: category.rawValue),
                                        category: category
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                        }

                        // Items List
                        VStack(spacing: 10) {
                            ForEach(filteredItems) { item in
                                Button {
                                    onSelectAlternative(item)
                                } label: {
                                    HStack(spacing: 14) {
                                        Text(item.emoji)
                                            .font(.title2)
                                            .frame(width: 44, height: 44)
                                            .background(Circle().fill(.white.opacity(0.08)))

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.white)
                                            if let subtitle = item.subtitle {
                                                Text(subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(.white.opacity(0.65))
                                            }
                                        }

                                        Spacer()

                                        if let mins = item.durationEstimateMinutes {
                                            Text("\(mins)m")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(SakuraPalette.sageGreen)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(Capsule().fill(SakuraPalette.sageGreen.opacity(0.16)))
                                        }
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white.opacity(0.5))
                                    }
                                    .padding(14)
                                    .liquidGlassCard(cornerRadius: 18, tint: SakuraPalette.sageGreen)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)

                        // Quick Add Custom Activity
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.tr("healthy.add", defaultValue: "Add Healthy Alternatives"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SakuraPalette.sakuraBlush)

                            HStack(spacing: 8) {
                                TextField(
                                    "",
                                    text: $newCustomTitle,
                                    prompt: Text(L10n.tr("healthy.add_placeholder", defaultValue: "e.g. Play guitar for 10m"))
                                        .foregroundColor(.white.opacity(0.42))
                                )
                                .font(.subheadline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))

                                Button {
                                    addCustomAlternative()
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(SakuraPalette.sageGreen)
                                }
                                .disabled(newCustomTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        }
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 18, tint: Color.white)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                    }
                    .padding(.top, 8)
                }
            }
            .navigationTitle(L10n.tr("healthy.title", defaultValue: "Healthy Alternatives"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.close", defaultValue: "Close")) {
                        dismiss()
                    }
                    .foregroundStyle(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            items = HealthyAlternativesCatalog.resolvedItems()
        }
    }

    private func categoryPill(title: String, category: HealthyAlternativeCategory?) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            withAnimation { selectedCategory = category }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? Color.black : Color.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isSelected ? SakuraPalette.sageGreen : Color.white.opacity(0.10))
                )
        }
        .buttonStyle(.plain)
    }

    private func addCustomAlternative() {
        let trimmed = newCustomTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let newItem = HealthyAlternativeItem(
            title: trimmed,
            subtitle: "Custom healthy activity",
            emoji: newCustomEmoji,
            category: selectedCategory ?? .activity,
            durationEstimateMinutes: 5
        )
        items.insert(newItem, at: 0)
        AppGroupRepository.shared.saveHealthyAlternatives(items)
        newCustomTitle = ""
    }
}

// MARK: - 4. ReInterventionOverlayView ("Doomscroll Emergency Brake")

public struct ReInterventionOverlayView: View {
    public let targetApp: TargetAppConfig
    public let attemptsLast24h: Int
    public let timeSpentLast24h: TimeInterval
    public let lastOpenedAt: Date?
    public let currentIntention: IntentionEntry?
    public let onStartReExercise: () -> Void
    public let onCloseApp: () -> Void

    public init(
        targetApp: TargetAppConfig,
        attemptsLast24h: Int,
        timeSpentLast24h: TimeInterval,
        lastOpenedAt: Date?,
        currentIntention: IntentionEntry? = nil,
        onStartReExercise: @escaping () -> Void,
        onCloseApp: @escaping () -> Void
    ) {
        self.targetApp = targetApp
        self.attemptsLast24h = attemptsLast24h
        self.timeSpentLast24h = timeSpentLast24h
        self.lastOpenedAt = lastOpenedAt
        self.currentIntention = currentIntention
        self.onStartReExercise = onStartReExercise
        self.onCloseApp = onCloseApp
    }

    public var body: some View {
        VStack(spacing: 22) {
            Spacer()

            ZStack {
                Circle()
                    .fill(SakuraPalette.sakuraPink.opacity(0.18))
                    .frame(width: 116, height: 116)
                Image(systemName: "hourglass.bottomhalf.filled")
                    .font(.system(size: 48))
                    .foregroundStyle(SakuraPalette.sakuraBlush)
            }

            VStack(spacing: 8) {
                Text(L10n.tr("mode.reIntervention.title", defaultValue: "Doomscroll Emergency Brake"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SakuraPalette.warmAmber)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(SakuraPalette.warmAmber.opacity(0.16)))

                Text(L10n.Shield.youAgain)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text(L10n.Shield.spentTime(duration: InterventionTimerFormat.formatDuration(timeSpentLast24h), appName: targetApp.displayName))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)

            // Summary Card
            VStack(alignment: .leading, spacing: 12) {
                if let intention = currentIntention {
                    HStack(spacing: 10) {
                        Text(intention.emoji)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.Notifications.stillFollowingIntention)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(SakuraPalette.calmCyan)
                            Text("“\(intention.intentionText)”")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                        }
                    }
                    Divider().overlay(.white.opacity(0.12))
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(attemptsLast24h)×")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(SakuraPalette.sakuraBlush)
                        Text(L10n.tr("intervention.stats24h.attempts", defaultValue: "Opens (24h)"))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(InterventionTimerFormat.formatDuration(timeSpentLast24h))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(SakuraPalette.calmCyan)
                        Text(L10n.tr("intervention.stats24h.time_spent", defaultValue: "Time spent"))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(InterventionTimerFormat.formatRelativeDate(lastOpenedAt))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(SakuraPalette.warmAmber)
                        Text(L10n.tr("intervention.stats24h.last_used", defaultValue: "Last used"))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
            .padding(18)
            .liquidGlassCard(cornerRadius: 22, tint: SakuraPalette.sakuraPink)
            .padding(.horizontal, 22)

            Spacer()

            VStack(spacing: 12) {
                Button(action: onCloseApp) {
                    Label(L10n.Shield.dontWantToOpen(appName: targetApp.displayName), systemImage: "hand.raised.slash.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Capsule().fill(SakuraPalette.sakuraPink))
                }
                .buttonStyle(.plain)

                Button(action: onStartReExercise) {
                    Label(L10n.tr("intervention.reintervention.unlock_more", defaultValue: "Complete Quick Exercise for More Time"), systemImage: "wind")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
    }
}
