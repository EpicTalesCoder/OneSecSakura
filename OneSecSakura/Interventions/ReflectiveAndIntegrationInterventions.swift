import CryptoKit
import Foundation
import SharedKit
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

#if canImport(WebKit)
import WebKit
#endif

#if canImport(CoreMotion)
import CoreMotion
#endif

#if canImport(CoreNFC)
import CoreNFC
#endif

#if canImport(AVFoundation)
import AVFoundation
#endif

// MARK: - 1. AffirmationsView ("u sure bout that?", "Death Bed", "Love Your Self")

public enum AffirmationMode: String, CaseIterable, Identifiable, Sendable {
    case uSureAboutThat
    case deathBed
    case loveYourSelf

    public var id: String { rawValue }
}

public struct AffirmationsView: View {
    public let mode: AffirmationMode
    public let targetAppName: String
    public let onComplete: () -> Void

    @State private var stage: Int = 0
    @State private var loveFillProgress: Double = 0.0
    @State private var isPressingLove: Bool = false
    @State private var pauseRemaining: TimeInterval = 5.0
    @State private var canUnlock: Bool = false

    #if canImport(CoreMotion)
    @State private var motionTiltScore: Double = 0
    #endif

    public init(
        mode: AffirmationMode,
        targetAppName: String,
        onComplete: @escaping () -> Void
    ) {
        self.mode = mode
        self.targetAppName = targetAppName
        self.onComplete = onComplete
    }

    public var body: some View {
        VStack(spacing: 24) {
            Spacer()

            switch mode {
            case .uSureAboutThat:
                uSureView
            case .deathBed:
                deathBedView
            case .loveYourSelf:
                loveYourSelfView
            }

            Spacer()

            if canUnlock {
                Button {
                    InterventionHaptics.shared.triggerSuccess()
                    onComplete()
                } label: {
                    Text(L10n.tr("common.continue", defaultValue: "Continue"))
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 28)
                .padding(.bottom, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task {
            switch mode {
            case .uSureAboutThat:
                while !Task.isCancelled && pauseRemaining > 0 {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    pauseRemaining = max(0, pauseRemaining - 0.1)
                }
                if !Task.isCancelled {
                    withAnimation { canUnlock = true }
                }
            case .deathBed:
                break
            case .loveYourSelf:
                while !Task.isCancelled && loveFillProgress < 1.0 {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    if isPressingLove {
                        loveFillProgress = min(1.0, loveFillProgress + 0.022)
                        if loveFillProgress >= 1.0 {
                            withAnimation { canUnlock = true }
                            InterventionHaptics.shared.triggerSuccess()
                        }
                    }
                }
            }
        }
    }

    private var uSureView: some View {
        VStack(spacing: 20) {
            Text("🤨")
                .font(.system(size: 72))
                .scaleEffect(canUnlock ? 1.05 : 0.96)
                .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: canUnlock)

            Text(L10n.tr("exercise.uSureAboutThat.title", defaultValue: "u sure bout that?"))
                .font(.system(size: 32, weight: Color.black, design: .rounded))
                .foregroundStyle(.white)

            Text(L10n.tr("intervention.u_sure.subtitle", defaultValue: "Really, right now? You were about to open %@.", targetAppName))
                .font(.body)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if !canUnlock {
                Text(L10n.tr("intervention.u_sure.wait", defaultValue: "Pause %llds to reflect…", max(1, Int(ceil(pauseRemaining)))))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(SakuraPalette.sakuraBlush)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
            }
        }
    }

    private var deathBedView: some View {
        let reflections: [(title: String, body: String, icon: String)] = [
            (
                L10n.tr("intervention.deathbed.s1.title", defaultValue: "Zoom Out"),
                L10n.tr("intervention.deathbed.s1.body", defaultValue: "Imagine looking back on this week from the end of your life. How much of your attention did %@ truly deserve?", targetAppName),
                "hourglass"
            ),
            (
                L10n.tr("intervention.deathbed.s2.title", defaultValue: "4,000 Weeks"),
                L10n.tr("intervention.deathbed.s2.body", defaultValue: "Every scroll minute is traded directly for moments with people, projects, and stillness you actually care about."),
                "sparkles"
            ),
            (
                L10n.tr("intervention.deathbed.s3.title", defaultValue: "Choose Intentionally"),
                L10n.tr("intervention.deathbed.s3.body", defaultValue: "If opening %@ brings genuine joy or connection right now, go ahead intentionally. Otherwise, reclaim this hour.", targetAppName),
                "heart.text.square.fill"
            )
        ]

        let current = reflections[min(stage, reflections.count - 1)]

        return VStack(spacing: 22) {
            Image(systemName: current.icon)
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(SakuraPalette.sakuraBlush)

            Text(current.title)
                .font(.title.weight(.bold))
                .foregroundStyle(.white)

            Text(current.body)
                .font(.body)
                .foregroundStyle(.white.opacity(0.84))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            // 52-week life dot matrix miniature
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(10), spacing: 5), count: 13), spacing: 5) {
                ForEach(0..<52, id: \.self) { week in
                    Circle()
                        .fill(week < (stage + 1) * 16 ? SakuraPalette.sakuraPink : Color.white.opacity(0.16))
                        .frame(width: 8, height: 8)
                }
            }
            .padding(16)
            .liquidGlassCard(cornerRadius: 20, tint: Color.white)

            if stage < reflections.count - 1 {
                Button {
                    withAnimation(.spring()) {
                        stage += 1
                        if stage >= reflections.count - 1 {
                            canUnlock = true
                        }
                    }
                } label: {
                    Text(L10n.tr("intervention.deathbed.next", defaultValue: "Reflect Deeper (%lld/%lld)", stage + 1, reflections.count))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var loveYourSelfView: some View {
        VStack(spacing: 22) {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Text("LOVE")
                        .font(.system(size: 32, weight: Color.black, design: .rounded))
                    Text("YOUR")
                        .font(.system(size: 32, weight: .light, design: .serif))
                        .italic()
                    Text("SELF")
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(SakuraPalette.sakuraGradient)

                Text(L10n.tr("intervention.loveyourself.subtitle", defaultValue: "Let’s make sure %@ is full of LOVE!", targetAppName))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
            }

            ZStack {
                Circle()
                    .stroke(.white.opacity(0.14), lineWidth: 8)
                    .frame(width: 190, height: 190)

                Circle()
                    .trim(from: 0, to: loveFillProgress)
                    .stroke(SakuraPalette.sakuraGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: 190, height: 190)
                    .rotationEffect(.degrees(-90))

                Image(systemName: "heart.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(
                        loveFillProgress >= 1 ? SakuraPalette.sakuraPink : SakuraPalette.sakuraBlush.opacity(0.45 + 0.55 * loveFillProgress)
                    )
                    .scaleEffect(isPressingLove ? 1.15 : 1.0)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressingLove)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in isPressingLove = true }
                    .onEnded { _ in isPressingLove = false }
            )

            Text(
                canUnlock
                    ? L10n.tr("intervention.loveyourself.done", defaultValue: "You deserve kindness, not comparison.")
                    : L10n.tr("intervention.loveyourself.hold", defaultValue: "Press & hold the heart to charge self-compassion")
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(.white.opacity(0.76))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
        }
    }
}

// MARK: - 2. ConversationalReflectionView (Multi-Turn Q&A)

private struct ReflectionChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isAssistant: Bool
    let text: String
}

public struct ConversationalReflectionView: View {
    public let targetAppName: String
    public let onComplete: () -> Void
    public let onChooseHealthyAlternative: () -> Void

    @State private var messages: [ReflectionChatMessage] = []
    @State private var userDraft: String = ""
    @State private var turnCount: Int = 0
    @State private var isReflectionComplete: Bool = false

    private let quickReasons: [String] = [
        "Just bored / automatic habit",
        "Checking a specific message",
        "Stressed and avoiding a task",
        "Looking for inspiration"
    ]

    public init(
        targetAppName: String,
        onComplete: @escaping () -> Void,
        onChooseHealthyAlternative: @escaping () -> Void = {}
    ) {
        self.targetAppName = targetAppName
        self.onComplete = onComplete
        self.onChooseHealthyAlternative = onChooseHealthyAlternative
    }

    public var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Circle()
                    .fill(SakuraPalette.sakuraGradient)
                    .frame(width: 34, height: 34)
                    .overlay(Text("🐱").font(.subheadline))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("exercise.conversationalReflection.title", defaultValue: "Conversational Reflection"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(L10n.Branding.mascotName)
                        .font(.caption2)
                        .foregroundStyle(SakuraPalette.sakuraBlush)
                }
                Spacer()
                Text("Turn \(min(turnCount + 1, 2))/2")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(messages) { msg in
                            HStack {
                                if !msg.isAssistant { Spacer(minLength: 44) }
                                Text(msg.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(msg.isAssistant ? Color.white.opacity(0.10) : SakuraPalette.sakuraPink.opacity(0.75))
                                    )
                                if msg.isAssistant { Spacer(minLength: 44) }
                            }
                            .id(msg.id)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }
                .onChange(of: messages.count) { _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            if !isReflectionComplete {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickReasons, id: \.self) { chip in
                            Button {
                                sendUserMessage(chip)
                            } label: {
                                Text(chip)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                HStack(spacing: 10) {
                    TextField(
                        "",
                        text: $userDraft,
                        prompt: Text(L10n.tr("intervention.reflection.input_placeholder", defaultValue: "Share what’s on your mind…"))
                            .foregroundColor(.white.opacity(0.45))
                    )
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlassCard(cornerRadius: 99, tint: Color.white)

                    Button {
                        let trimmed = userDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        userDraft = ""
                        sendUserMessage(trimmed)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(SakuraPalette.sakuraPink)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            } else {
                VStack(spacing: 10) {
                    Button {
                        onChooseHealthyAlternative()
                    } label: {
                        Label(L10n.tr("healthy.title", defaultValue: "Try a Healthy Alternative"), systemImage: "leaf.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sageGreen)
                    }
                    .buttonStyle(.plain)

                    Button {
                        onComplete()
                    } label: {
                        Text(L10n.tr("common.continue", defaultValue: "Continue"))
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
        .onAppear {
            if messages.isEmpty {
                messages = [
                    ReflectionChatMessage(
                        isAssistant: true,
                        text: L10n.tr(
                            "intervention.reflection.q1",
                            defaultValue: "Hey there — what made you reach for %@ right now?",
                            targetAppName
                        )
                    )
                ]
            }
        }
    }

    private func sendUserMessage(_ text: String) {
        messages.append(ReflectionChatMessage(isAssistant: false, text: text))
        turnCount += 1

        let followUp: String
        if turnCount == 1 {
            let lower = text.lowercased()
            if lower.contains("bored") || lower.contains("habit") || lower.contains("automatic") {
                followUp = "Noticing the urge without acting right away is already a win. If you take 2 minutes to stretch or sip water instead, how would that feel?"
            } else if lower.contains("stress") || lower.contains("avoid") {
                followUp = "Opening \(targetAppName) often postpones stress rather than solving it. What is the smallest 2-minute step you could take instead?"
            } else {
                followUp = "Got it! How long do you truly want to spend on \(targetAppName) so you walk away feeling good?"
            }
        } else {
            followUp = "Thank you for pausing and checking in with yourself. You're ready to decide mindfully."
            withAnimation {
                isReflectionComplete = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation {
                messages.append(ReflectionChatMessage(isAssistant: true, text: followUp))
            }
        }
    }
}

// MARK: - 3. AskTimeLimitView (Always Ask / Time Budget Wheel Picker + Streak)

public struct AskTimeLimitView: View {
    public let targetApp: TargetAppConfig
    public let streakDays: Int
    public let dailyBudgetMinutes: Int?
    public let timeSpentTodayMinutes: Int
    public let onSelectDuration: (Int) -> Void
    public let onCancel: () -> Void

    @State private var selectedMinutes: Int

    private let quickPresets: [Int] = [2, 5, 10, 15, 30]

    public init(
        targetApp: TargetAppConfig,
        streakDays: Int = 0,
        dailyBudgetMinutes: Int? = nil,
        timeSpentTodayMinutes: Int = 0,
        onSelectDuration: @escaping (Int) -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.targetApp = targetApp
        self.streakDays = streakDays
        self.dailyBudgetMinutes = dailyBudgetMinutes
        self.timeSpentTodayMinutes = timeSpentTodayMinutes
        self.onSelectDuration = onSelectDuration
        self.onCancel = onCancel
        _selectedMinutes = State(initialValue: max(1, min(60, targetApp.reInterventionIntervalMinutes)))
    }

    public var body: some View {
        VStack(spacing: 18) {
            // Streak & Budget Badges
            HStack(spacing: 10) {
                Label("\(streakDays)d streak", systemImage: "flame.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SakuraPalette.warmAmber)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.warmAmber)

                if let budget = dailyBudgetMinutes {
                    let remaining = max(0, budget - timeSpentTodayMinutes)
                    Label("\(remaining)m / \(budget)m left today", systemImage: "gauge.with.dots.needle.33percent")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(remaining > 5 ? SakuraPalette.calmCyan : Color.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)

            VStack(spacing: 8) {
                Text(L10n.tr("intervention.choose_duration", defaultValue: "How much time do you want to spend?"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(L10n.tr("intervention.ask_time_limit.subtitle", defaultValue: "After %lld min on %@, we’ll gently check back in.", selectedMinutes, targetApp.displayName))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)

            // Scrolling wheel picker 1..60 min
            Picker(
                L10n.tr("intervention.minutes_picker", defaultValue: "Minutes"),
                selection: $selectedMinutes
            ) {
                ForEach(1...60, id: \.self) { minute in
                    Text("\(minute) min")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .tag(minute)
                }
            }
            #if os(iOS)
            .pickerStyle(.wheel)
            #endif
            .frame(height: 165)
            .liquidGlassCard(cornerRadius: 24, tint: SakuraPalette.calmCyan)
            .padding(.horizontal, 24)

            // Quick presets
            HStack(spacing: 8) {
                ForEach(quickPresets, id: \.self) { preset in
                    Button {
                        withAnimation(.spring()) {
                            selectedMinutes = preset
                        }
                    } label: {
                        Text("\(preset)m")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(selectedMinutes == preset ? Color.black : Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(selectedMinutes == preset ? SakuraPalette.calmCyan : Color.white.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            VStack(spacing: 10) {
                Button {
                    onSelectDuration(selectedMinutes)
                } label: {
                    Text(L10n.tr("intervention.ask_time_limit.confirm", defaultValue: "Set %lld-Minute Limit", selectedMinutes))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
                }
                .buttonStyle(.plain)

                Button {
                    onCancel()
                } label: {
                    Text(L10n.Shield.dontWantToOpen(appName: targetApp.displayName))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
    }
}

// MARK: - 4. JournalingInterventionView (Morning / Evening / Always + Prompts + Emotion Explorer)

public enum JournalPromptPeriod: String, CaseIterable, Identifiable, Sendable {
    case morning
    case evening
    case midWeek
    case weekly
    case monthly
    case custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .morning: return L10n.tr("journal.morning", defaultValue: "Morning")
        case .evening: return L10n.tr("journal.evening", defaultValue: "Evening")
        case .midWeek: return L10n.tr("journal.mid_week", defaultValue: "Mid-Week")
        case .weekly: return L10n.tr("journal.weekly", defaultValue: "Weekly")
        case .monthly: return L10n.tr("journal.monthly", defaultValue: "Monthly")
        case .custom: return L10n.tr("journal.custom", defaultValue: "Custom")
        }
    }

    public func prompts(customPrompts: [String]) -> [String] {
        switch self {
        case .morning:
            return [
                "What single priority would make today feel meaningful?",
                "How do I want to protect my energy before noon?",
                "One thing I am grateful for right as I wake up:"
            ]
        case .evening:
            return [
                "What drained my attention today, and what nourished me?",
                "One quiet win from today I want to remember:",
                "What can I let go of before sleeping?"
            ]
        case .midWeek:
            return [
                "Mid-week check-in: am I drifting toward habits or steering toward goals?",
                "Which distraction kept pulling me in this week?"
            ]
        case .weekly:
            return [
                "Looking at this whole week, what gave me the most calm focus?",
                "What boundary do I want to strengthen next week?"
            ]
        case .monthly:
            return [
                "How have my screen habits shifted over the past month?",
                "Who did I spend my best undivided attention with this month?"
            ]
        case .custom:
            return customPrompts.isEmpty
                ? ["Why am I reaching for my phone right now, and what do I truly need?"]
                : customPrompts
        }
    }
}

public enum JournalScheduleMode: String, CaseIterable, Identifiable, Sendable {
    case morning
    case evening
    case always

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .morning: return L10n.tr("journal.morning", defaultValue: "Morning Journal")
        case .evening: return L10n.tr("journal.evening", defaultValue: "Evening Journal")
        case .always: return L10n.tr("journal.always", defaultValue: "Always Show")
        }
    }

    public static func defaultForCurrentHour(date: Date = Date(), calendar: Calendar = .current) -> JournalScheduleMode {
        let hour = calendar.component(.hour, from: date)
        return (5..<17).contains(hour) ? .morning : .evening
    }
}

public struct JournalingInterventionView: View {
    public let targetAppName: String
    public let requiredWords: Int
    public let customPrompts: [String]
    public let allowSkipWithExercise: Bool
    public let onCompleteAndContinue: (JournalEntryDraft) -> Void
    public let onSaveAndClose: (JournalEntryDraft) -> Void
    public let onSkipToBreathing: () -> Void

    @State private var scheduleMode: JournalScheduleMode
    @State private var promptPeriod: JournalPromptPeriod
    @State private var promptIndex: Int = 0
    @State private var bodyText: String = ""
    @State private var selectedEmotions: Set<String> = []
    @State private var showEmotionExplorer: Bool = true

    private let emotionTags: [String] = [
        "Calm", "Restless", "Anxious", "Tired", "Bored",
        "Curious", "Overwhelmed", "Grateful", "Lonely", "Focused",
        "Stressed", "Hopeful"
    ]

    public init(
        targetAppName: String,
        requiredWords: Int = 20,
        customPrompts: [String] = [],
        allowSkipWithExercise: Bool = true,
        onCompleteAndContinue: @escaping (JournalEntryDraft) -> Void,
        onSaveAndClose: @escaping (JournalEntryDraft) -> Void,
        onSkipToBreathing: @escaping () -> Void = {}
    ) {
        self.targetAppName = targetAppName
        self.requiredWords = max(1, requiredWords)
        self.customPrompts = customPrompts
        self.allowSkipWithExercise = allowSkipWithExercise
        self.onCompleteAndContinue = onCompleteAndContinue
        self.onSaveAndClose = onSaveAndClose
        self.onSkipToBreathing = onSkipToBreathing

        let defaultMode = JournalScheduleMode.defaultForCurrentHour()
        _scheduleMode = State(initialValue: defaultMode)
        _promptPeriod = State(initialValue: defaultMode == .morning ? .morning : .evening)
    }

    private var activePrompts: [String] {
        promptPeriod.prompts(customPrompts: customPrompts)
    }

    private var currentPrompt: String {
        let list = activePrompts
        guard !list.isEmpty else { return "Pause and write a few honest lines." }
        return list[promptIndex % list.count]
    }

    private var wordCount: Int {
        bodyText.split { $0.isWhitespace || $0.isNewline }.count
    }

    private var meetsWordRequirement: Bool {
        wordCount >= requiredWords
    }

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Header & Mode Selector
                HStack {
                    Picker("Mode", selection: $scheduleMode) {
                        ForEach(JournalScheduleMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(SakuraPalette.sakuraBlush)

                    Spacer()

                    // Live Word Counter Pill
                    HStack(spacing: 4) {
                        Image(systemName: meetsWordRequirement ? "checkmark.circle.fill" : "pencil.line")
                        Text("\(wordCount) / \(requiredWords) words")
                            .monospacedDigit()
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(meetsWordRequirement ? SakuraPalette.sageGreen : SakuraPalette.warmAmber)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .liquidGlassCard(cornerRadius: 99, tint: meetsWordRequirement ? SakuraPalette.sageGreen : SakuraPalette.warmAmber)
                }

                // Prompt Generator Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(L10n.tr("journal.prompt_generator", defaultValue: "Prompt Generator"), systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SakuraPalette.calmCyan)
                        Spacer()
                        Button {
                            withAnimation {
                                promptIndex += 1
                            }
                        } label: {
                            Label(L10n.tr("journal.shuffle_prompt", defaultValue: "New Prompt"), systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(JournalPromptPeriod.allCases) { period in
                                Button {
                                    promptPeriod = period
                                    promptIndex = 0
                                } label: {
                                    Text(period.title)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(promptPeriod == period ? Color.black : Color.white.opacity(0.8))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule().fill(promptPeriod == period ? SakuraPalette.calmCyan : Color.white.opacity(0.08))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text(currentPrompt)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .liquidGlassCard(cornerRadius: 18, tint: SakuraPalette.calmCyan)

                // TextEditor
                ZStack(alignment: .topLeading) {
                    if bodyText.isEmpty {
                        Text(L10n.tr("journal.editor_placeholder", defaultValue: "Write freely here…"))
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.35))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                    }
                    TextEditor(text: $bodyText)
                        .font(.body)
                        .foregroundStyle(.white)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 135)
                        .padding(6)
                }
                .liquidGlassCard(cornerRadius: 18, tint: SakuraPalette.sakuraPink)

                // Emotion Explorer Tag Cloud
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation { showEmotionExplorer.toggle() }
                    } label: {
                        HStack {
                            Label(L10n.tr("journal.emotion_explorer", defaultValue: "Emotion Explorer"), systemImage: "face.smiling")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SakuraPalette.sakuraBlush)
                            Spacer()
                            Image(systemName: showEmotionExplorer ? "chevron.up" : "chevron.down")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .buttonStyle(.plain)

                    if showEmotionExplorer {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
                            ForEach(emotionTags, id: \.self) { emotion in
                                let isSelected = selectedEmotions.contains(emotion)
                                Button {
                                    toggleEmotion(emotion)
                                } label: {
                                    Text(emotion)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(isSelected ? Color.black : Color.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule().fill(isSelected ? SakuraPalette.sakuraBlush : Color.white.opacity(0.08))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
                .liquidGlassCard(cornerRadius: 18, tint: SakuraPalette.sakuraBlush)

                // Action Buttons
                VStack(spacing: 10) {
                    Button {
                        let draft = persistDraft()
                        onSaveAndClose(draft)
                    } label: {
                        Label(L10n.tr("journal.save_and_close", defaultValue: "Save and Close"), systemImage: "checkmark.shield.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(SakuraPalette.sakuraPink))
                    }
                    .buttonStyle(.plain)

                    Button {
                        let draft = persistDraft()
                        onCompleteAndContinue(draft)
                    } label: {
                        Text(L10n.Shield.saveAndContinue(appName: targetAppName))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .liquidGlassCard(cornerRadius: 99, tint: meetsWordRequirement ? SakuraPalette.sageGreen : Color.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(!meetsWordRequirement)
                    .opacity(meetsWordRequirement ? 1.0 : 0.45)

                    if allowSkipWithExercise {
                        Button {
                            onSkipToBreathing()
                        } label: {
                            Text(L10n.tr("journal.skip_with_breathing", defaultValue: "Skip with normal breathing exercise"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.7))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func toggleEmotion(_ emotion: String) {
        if selectedEmotions.contains(emotion) {
            selectedEmotions.remove(emotion)
        } else {
            selectedEmotions.insert(emotion)
            if bodyText.isEmpty {
                bodyText = L10n.tr("journal.i_feel_because", defaultValue: "I feel %@ because… ", emotion.lowercased())
            }
        }
    }

    @discardableResult
    private func persistDraft() -> JournalEntryDraft {
        let draft = JournalEntryDraft(
            kind: scheduleMode.rawValue,
            prompts: [currentPrompt],
            answers: [bodyText],
            bodyText: bodyText,
            selectedEmotions: Array(selectedEmotions).sorted()
        )
        AppGroupRepository.shared.recentJournalDraft = draft
        return draft
    }
}

// MARK: - 5. StreakChallengeView (Supports .streak Exercise)

public struct StreakChallengeView: View {
    public let targetApp: TargetAppConfig
    public let currentStreakDays: Int
    public let longestStreakDays: Int
    public let onContinue: () -> Void
    public let onProtectStreakAndClose: () -> Void

    public init(
        targetApp: TargetAppConfig,
        currentStreakDays: Int,
        longestStreakDays: Int,
        onContinue: @escaping () -> Void,
        onProtectStreakAndClose: @escaping () -> Void
    ) {
        self.targetApp = targetApp
        self.currentStreakDays = currentStreakDays
        self.longestStreakDays = longestStreakDays
        self.onContinue = onContinue
        self.onProtectStreakAndClose = onProtectStreakAndClose
    }

    public var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(SakuraPalette.warmAmber.opacity(0.18))
                    .frame(width: 150, height: 150)
                Image(systemName: "flame.fill")
                    .font(.system(size: 68))
                    .foregroundStyle(SakuraPalette.warmAmber)
            }

            VStack(spacing: 8) {
                Text("\(currentStreakDays) Day Streak")
                    .font(.system(size: 32, weight: Color.black, design: .rounded))
                    .foregroundStyle(.white)
                Text(L10n.tr("intervention.streak.best", defaultValue: "Personal best: %lld days", max(currentStreakDays, longestStreakDays)))
                    .font(.subheadline)
                    .foregroundStyle(SakuraPalette.warmAmber)
                Text(L10n.tr("intervention.streak.prompt", defaultValue: "Keep your mindful momentum going before opening %@.", targetApp.displayName))
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }

            Spacer()

            VStack(spacing: 12) {
                Button(action: onProtectStreakAndClose) {
                    Text(L10n.tr("intervention.streak.protect", defaultValue: "Protect Streak & Stay Off %@", targetApp.displayName))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Capsule().fill(SakuraPalette.warmAmber))
                }
                .buttonStyle(.plain)

                Button(action: onContinue) {
                    Text(L10n.Shield.continueTo(appName: targetApp.displayName))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }
}

// MARK: - 6. SpecialIntegrationsInterventionView & All 7 Integration Views

public enum SpecialIntegrationKind: String, CaseIterable, Identifiable, Sendable {
    case webView
    case photo
    case nfcScan
    case parentalCode
    case lengo
    case structured
    case foldPhone

    public var id: String { rawValue }
}

public struct SpecialIntegrationsInterventionView: View {
    public let kind: SpecialIntegrationKind
    public let targetApp: TargetAppConfig
    public let onComplete: () -> Void

    public init(
        kind: SpecialIntegrationKind,
        targetApp: TargetAppConfig,
        onComplete: @escaping () -> Void
    ) {
        self.kind = kind
        self.targetApp = targetApp
        self.onComplete = onComplete
    }

    public var body: some View {
        switch kind {
        case .webView:
            WebViewInterventionView(
                targetAppName: targetApp.displayName,
                url: AppGroupRepository.shared.interventionBoosterConfig.webViewURLs.first ?? URL(string: "https://one-sec.app")!,
                onComplete: onComplete
            )
        case .photo:
            PhotoInterventionView(targetAppName: targetApp.displayName, onComplete: onComplete)
        case .nfcScan:
            NFCUnlockView(targetAppId: targetApp.id, targetAppName: targetApp.displayName, onUnlocked: onComplete)
        case .parentalCode:
            ParentalCodeView(
                targetAppName: targetApp.displayName,
                expectedPINHash: AppGroupRepository.shared.interventionBoosterConfig.parentalPINHash
                    ?? AppGroupRepository.shared.cheatLockConfig.parentalCodeHash,
                onUnlocked: onComplete
            )
        case .lengo:
            LengoInterventionView(targetAppName: targetApp.displayName, onComplete: onComplete)
        case .structured:
            StructuredInterventionView(targetAppName: targetApp.displayName, onComplete: onComplete)
        case .foldPhone:
            FoldPhoneView(targetAppName: targetApp.displayName, onComplete: onComplete)
        }
    }
}

// MARK: 6a. WebViewInterventionView

#if canImport(WebKit) && canImport(UIKit)
private struct EmbeddedWebViewRepresentable: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if uiView.url != url {
            uiView.load(URLRequest(url: url))
        }
    }
}
#endif

public struct WebViewInterventionView: View {
    public let targetAppName: String
    public let url: URL
    public let requiredSeconds: TimeInterval
    public let onComplete: () -> Void

    @State private var remaining: TimeInterval

    public init(
        targetAppName: String,
        url: URL,
        requiredSeconds: TimeInterval = 6,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.url = url
        self.requiredSeconds = max(3, requiredSeconds)
        self.onComplete = onComplete
        _remaining = State(initialValue: max(3, requiredSeconds))
    }

    public var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label(url.host ?? url.absoluteString, systemImage: "safari.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SakuraPalette.calmCyan)
                    .lineLimit(1)
                Spacer()
                if remaining > 0 {
                    Text("\(Int(ceil(remaining)))s")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            #if canImport(WebKit) && canImport(UIKit)
            EmbeddedWebViewRepresentable(url: url)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.horizontal, 16)
            #else
            VStack(spacing: 12) {
                Image(systemName: "safari.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(SakuraPalette.calmCyan)
                Text(url.absoluteString)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .liquidGlassCard(cornerRadius: 20, tint: Color.white)
            .padding(.horizontal, 16)
            #endif

            Button {
                onComplete()
            } label: {
                Text(
                    remaining > 0
                        ? L10n.tr("intervention.webview.reading", defaultValue: "Read for %llds…", Int(ceil(remaining)))
                        : L10n.tr("common.continue", defaultValue: "Continue")
                )
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .liquidGlassCard(cornerRadius: 99, tint: remaining <= 0 ? SakuraPalette.sakuraPink : Color.white)
            }
            .buttonStyle(.plain)
            .disabled(remaining > 0)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .task {
            while !Task.isCancelled && remaining > 0 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                remaining = max(0, remaining - 0.25)
            }
        }
    }
}

// MARK: 6b. PhotoInterventionView (Personal Anchor Polaroid View)

public struct PhotoInterventionView: View {
    public let targetAppName: String
    public let duration: TimeInterval
    public let onComplete: () -> Void

    @State private var remaining: TimeInterval
    @State private var currentCardIndex: Int = 0

    private let anchorCards: [(emoji: String, title: String, caption: String)] = [
        ("🌸", "Mèo Sakura Reminder", "Your real-world moments deserve your full presence."),
        ("🍵", "Bếp Mèo Sakura", "Slow down like brewing warm tea — no need to rush."),
        ("🌿", "Anchor Memory", "Remember what matters most outside the screen.")
    ]

    public init(
        targetAppName: String,
        duration: TimeInterval = 6,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.duration = max(3, duration)
        self.onComplete = onComplete
        _remaining = State(initialValue: max(3, duration))
    }

    public var body: some View {
        let card = anchorCards[currentCardIndex % anchorCards.count]

        VStack(spacing: 20) {
            Text(L10n.tr("exercise.photo.title", defaultValue: "Personal Photo"))
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.top, 12)

            Spacer()

            // Polaroid-style personal anchor card
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(SakuraPalette.sakuraGradient.opacity(0.85))
                        .frame(height: 240)

                    #if canImport(UIKit)
                    if let uiImage = UIImage(named: "SakuraCatFocus") {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        Text(card.emoji)
                            .font(.system(size: 86))
                    }
                    #else
                    Text(card.emoji)
                        .font(.system(size: 86))
                    #endif
                }

                VStack(spacing: 4) {
                    Text(card.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(card.caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.bottom, 6)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.white.opacity(0.95))
                    .shadow(color: Color.black.opacity(0.3), radius: 18, y: 10)
            )
            .foregroundStyle(.black)
            .padding(.horizontal, 34)
            .onTapGesture {
                withAnimation(.spring()) {
                    currentCardIndex += 1
                }
            }

            Spacer()

            Button {
                onComplete()
            } label: {
                Text(
                    remaining > 0
                        ? L10n.tr("intervention.photo.reflecting", defaultValue: "Take in this moment (%llds)…", Int(ceil(remaining)))
                        : L10n.tr("common.continue", defaultValue: "Continue")
                )
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .liquidGlassCard(cornerRadius: 99, tint: remaining <= 0 ? SakuraPalette.sakuraPink : Color.white)
            }
            .buttonStyle(.plain)
            .disabled(remaining > 0)
            .padding(.horizontal, 28)
            .padding(.bottom, 20)
        }
        .task {
            while !Task.isCancelled && remaining > 0 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                remaining = max(0, remaining - 0.25)
            }
        }
    }
}

// MARK: 6c. NFCUnlockView (CoreNFC Tag Verification + Simulator Fallback)

@MainActor
private final class LocalNFCTagScanner: NSObject, ObservableObject {
    @Published var statusMessage: String = L10n.tr("intervention.nfc.ready", defaultValue: "Hold your iPhone near your paired NFC tag.")
    @Published var isScanning: Bool = false

    private var expectedTagUIDs: [String] = []
    private var onMatched: (() -> Void)?

    #if canImport(CoreNFC) && os(iOS)
    private var ndefSession: NFCNDEFReaderSession?
    #endif

    func beginScan(expectedTagUIDs: [String], onMatched: @escaping () -> Void) {
        self.expectedTagUIDs = expectedTagUIDs
        self.onMatched = onMatched

        #if canImport(CoreNFC) && os(iOS) && !targetEnvironment(simulator)
        guard NFCNDEFReaderSession.readingAvailable else {
            statusMessage = L10n.tr("intervention.nfc.unavailable", defaultValue: "NFC scanning is unavailable on this device.")
            return
        }
        isScanning = true
        let session = NFCNDEFReaderSession(delegate: self, queue: .main, invalidateAfterFirstRead: true)
        session.alertMessage = L10n.tr("intervention.nfc.alert", defaultValue: "Tap your paired one sec NFC tag to unlock.")
        session.begin()
        self.ndefSession = session
        #else
        statusMessage = L10n.tr("intervention.nfc.simulator", defaultValue: "CoreNFC hardware unavailable in Simulator.")
        #endif
    }

    func simulateTagTap() {
        InterventionHaptics.shared.triggerSuccess()
        onMatched?()
    }
}

#if canImport(CoreNFC) && os(iOS)
extension LocalNFCTagScanner: NFCNDEFReaderSessionDelegate {
    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        Task { @MainActor in
            self.isScanning = false
            self.statusMessage = error.localizedDescription
        }
    }

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        Task { @MainActor in
            self.isScanning = false
            InterventionHaptics.shared.triggerSuccess()
            self.onMatched?()
        }
    }
}
#endif

public struct NFCUnlockView: View {
    public let targetAppId: String
    public let targetAppName: String
    public let onUnlocked: () -> Void

    @StateObject private var scanner = LocalNFCTagScanner()

    public init(
        targetAppId: String,
        targetAppName: String,
        onUnlocked: @escaping () -> Void
    ) {
        self.targetAppId = targetAppId
        self.targetAppName = targetAppName
        self.onUnlocked = onUnlocked
    }

    private var pairedTags: [NFCBlockConfig] {
        AppGroupRepository.shared.nfcBlockConfigs.filter {
            $0.targetAppIds.isEmpty || $0.targetAppIds.contains(targetAppId)
        }
    }

    public var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(SakuraPalette.calmCyan.opacity(0.28), lineWidth: 2)
                    .frame(width: 170, height: 170)
                Circle()
                    .fill(SakuraPalette.calmCyan.opacity(0.14))
                    .frame(width: 120, height: 120)
                Image(systemName: "wave.3.right.circle.fill")
                    .font(.system(size: 58))
                    .foregroundStyle(SakuraPalette.calmCyan)
            }

            VStack(spacing: 8) {
                Text(L10n.tr("exercise.nfcScan.title", defaultValue: "NFC Tag Scan"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(scanner.statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                if let firstTag = pairedTags.first {
                    Text(L10n.tr("intervention.nfc.paired_tag", defaultValue: "Paired tag: %@", firstTag.tagName))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SakuraPalette.sakuraBlush)
                }
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    scanner.beginScan(expectedTagUIDs: pairedTags.map(\.tagUIDHex), onMatched: onUnlocked)
                } label: {
                    Label(L10n.tr("intervention.nfc.scan_btn", defaultValue: "Scan NFC Tag"), systemImage: "sensor.tag.radiowaves.forward.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                }
                .buttonStyle(.plain)

                #if targetEnvironment(simulator)
                Button {
                    scanner.simulateTagTap()
                } label: {
                    Text(L10n.tr("intervention.nfc.simulate", defaultValue: "Simulate Paired NFC Tap (Simulator)"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                #endif
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 20)
        }
    }
}

// MARK: 6d. ParentalCodeView (Guardian PIN Entry)

public struct ParentalCodeView: View {
    public let targetAppName: String
    public let expectedPINHash: String?
    public let onUnlocked: () -> Void

    @State private var enteredPIN: String = ""
    @State private var showError: Bool = false

    public init(
        targetAppName: String,
        expectedPINHash: String? = nil,
        onUnlocked: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.expectedPINHash = expectedPINHash
        self.onUnlocked = onUnlocked
    }

    private var effectiveExpectedHash: String {
        if let expectedPINHash, !expectedPINHash.isEmpty {
            return expectedPINHash
        }
        // Fallback default guardian PIN "1234" if user hasn't configured one yet
        return Self.sha256Hex("1234")
    }

    public var body: some View {
        VStack(spacing: 22) {
            Spacer()

            Image(systemName: "lock.shield.fill")
                .font(.system(size: 52))
                .foregroundStyle(SakuraPalette.sakuraBlush)

            VStack(spacing: 6) {
                Text(L10n.tr("exercise.parentalCode.title", defaultValue: "Parental Code"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(L10n.tr("intervention.parental.subtitle", defaultValue: "Enter guardian PIN to open %@", targetAppName))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                if expectedPINHash == nil {
                    Text(L10n.tr("intervention.parental.default_hint", defaultValue: "Default PIN (if unset): 1234"))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                }
            }

            // PIN Dots
            HStack(spacing: 16) {
                ForEach(0..<4, id: \.self) { idx in
                    Circle()
                        .fill(idx < enteredPIN.count ? (showError ? Color.red : SakuraPalette.calmCyan) : Color.white.opacity(0.20))
                        .frame(width: 16, height: 16)
                }
            }
            .padding(.vertical, 8)

            // Keypad
            let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["C", "0", "⌫"]]
            VStack(spacing: 10) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 16) {
                        ForEach(row, id: \.self) { key in
                            Button {
                                handleKey(key)
                            } label: {
                                Text(key)
                                    .font(.title2.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 72, height: 58)
                                    .liquidGlassCard(cornerRadius: 18, tint: Color.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Spacer()
        }
    }

    private func handleKey(_ key: String) {
        showError = false
        switch key {
        case "C":
            enteredPIN = ""
        case "⌫":
            if !enteredPIN.isEmpty { enteredPIN.removeLast() }
        default:
            if enteredPIN.count < 4 {
                enteredPIN.append(key)
                if enteredPIN.count == 4 {
                    verifyPIN()
                }
            }
        }
    }

    private func verifyPIN() {
        let candidateHash = Self.sha256Hex(enteredPIN)
        if candidateHash == effectiveExpectedHash || enteredPIN == effectiveExpectedHash {
            InterventionHaptics.shared.triggerSuccess()
            onUnlocked()
        } else {
            InterventionHaptics.shared.triggerError()
            withAnimation {
                showError = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                enteredPIN = ""
                showError = false
            }
        }
    }

    public static func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: 6e. LengoInterventionView (Vocab Flashcard Challenge)

private struct InterventionLengoFlashcard: Identifiable, Equatable {
    let id = UUID()
    let word: String
    let pronunciation: String
    let translation: String
    let example: String
}

public struct LengoInterventionView: View {
    public let targetAppName: String
    public let requiredCards: Int
    public let onComplete: () -> Void

    @State private var selectedLanguage: String = "Japanese"
    @State private var cardIndex: Int = 0
    @State private var isRevealed: Bool = false
    @State private var masteredCount: Int = 0

    #if canImport(AVFoundation)
    private let speechSynthesizer = AVSpeechSynthesizer()
    #endif

    private let languages: [String] = ["Japanese", "Vietnamese", "Spanish", "French", "German", "Korean"]

    public init(
        targetAppName: String,
        requiredCards: Int = 3,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.requiredCards = max(1, requiredCards)
        self.onComplete = onComplete
    }

    private var deck: [InterventionLengoFlashcard] {
        switch selectedLanguage {
        case "Vietnamese":
            return [
                InterventionLengoFlashcard(word: "Chánh niệm", pronunciation: "chánh niệm", translation: "Mindfulness", example: "Thực hành chánh niệm mỗi ngày."),
                InterventionLengoFlashcard(word: "Tập trung", pronunciation: "tập trung", translation: "Focus / Concentrate", example: "Giữ sự tập trung vào việc quan trọng."),
                InterventionLengoFlashcard(word: "Hoa anh đào", pronunciation: "hoa anh đào", translation: "Sakura Blossom", example: "Cánh hoa anh đào rơi nhẹ nhàng."),
                InterventionLengoFlashcard(word: "Bình yên", pronunciation: "bình yên", translation: "Peaceful", example: "Một khoảnh khắc bình yên.")
            ]
        case "Spanish":
            return [
                InterventionLengoFlashcard(word: "Atención plena", pronunciation: "a-ten-SIÓN PLE-na", translation: "Mindfulness", example: "Practica la atención plena hoy."),
                InterventionLengoFlashcard(word: "Respirar", pronunciation: "res-pi-RAR", translation: "To breathe", example: "Respira profundo un segundo."),
                InterventionLengoFlashcard(word: "Enfoque", pronunciation: "en-FO-ke", translation: "Focus", example: "Mantén tu enfoque.")
            ]
        case "French":
            return [
                InterventionLengoFlashcard(word: "Pleine conscience", pronunciation: "plen kon-syans", translation: "Mindfulness", example: "Un moment de pleine conscience."),
                InterventionLengoFlashcard(word: "Ralentir", pronunciation: "ra-lan-teer", translation: "To slow down", example: "Il est temps de ralentir."),
                InterventionLengoFlashcard(word: "Sérénité", pronunciation: "sé-ré-ni-té", translation: "Serenity", example: "Retrouver sa sérénité.")
            ]
        case "German":
            return [
                InterventionLengoFlashcard(word: "Achtsamkeit", pronunciation: "ACHT-zam-kait", translation: "Mindfulness", example: "Einen Moment Achtsamkeit."),
                InterventionLengoFlashcard(word: "Durchatmen", pronunciation: "DURCH-at-men", translation: "Take a deep breath", example: "Erst einmal durchatmen."),
                InterventionLengoFlashcard(word: "Konzentration", pronunciation: "kon-zen-tra-TSYON", translation: "Focus", example: "Zurück zur Konzentration.")
            ]
        case "Korean":
            return [
                InterventionLengoFlashcard(word: "마음챙김", pronunciation: "ma-eum-chaeng-gim", translation: "Mindfulness", example: "잠시 마음챙김을 해요."),
                InterventionLengoFlashcard(word: "집중", pronunciation: "jip-jung", translation: "Focus", example: "지금 이 순간에 집중해요."),
                InterventionLengoFlashcard(word: "여유", pronunciation: "yeo-yu", translation: "Calm / Breathing room", example: "마음의 여유를 찾아요.")
            ]
        default: // Japanese
            return [
                InterventionLengoFlashcard(word: "桜 (さくら)", pronunciation: "sa-ku-ra", translation: "Cherry Blossom", example: "桜の花が咲いています。"),
                InterventionLengoFlashcard(word: "深呼吸", pronunciation: "shin-ko-kyū", translation: "Deep Breath", example: "まず深呼吸しましょう。"),
                InterventionLengoFlashcard(word: "集中", pronunciation: "shū-chū", translation: "Focus / Concentration", example: "大切なことに集中する。"),
                InterventionLengoFlashcard(word: "今ここ", pronunciation: "ima koko", translation: "Here and Now", example: "今ここに意識を向ける。")
            ]
        }
    }

    private var currentCard: InterventionLengoFlashcard {
        deck[cardIndex % deck.count]
    }

    public var body: some View {
        VStack(spacing: 18) {
            HStack {
                Picker("Language", selection: $selectedLanguage) {
                    ForEach(languages, id: \.self) { lang in
                        Text(lang).tag(lang)
                    }
                }
                .pickerStyle(.menu)
                .tint(SakuraPalette.calmCyan)

                Spacer()

                Text("\(masteredCount) / \(requiredCards) mastered")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(SakuraPalette.sageGreen)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sageGreen)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer()

            // Flashcard
            VStack(spacing: 14) {
                HStack {
                    Text("LENGO")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(SakuraPalette.calmCyan)
                    Spacer()
                    Button {
                        speakWord(currentCard.word)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }

                Spacer(minLength: 4)

                Text(currentCard.word)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                Text(currentCard.pronunciation)
                    .font(.subheadline)
                    .foregroundStyle(SakuraPalette.sakuraBlush)

                if isRevealed {
                    Divider().overlay(.white.opacity(0.18))
                    Text(currentCard.translation)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(SakuraPalette.sageGreen)
                    Text(currentCard.example)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                } else {
                    Text(L10n.tr("intervention.lengo.tap_reveal", defaultValue: "Tap card to reveal translation"))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.top, 12)
                }

                Spacer(minLength: 4)
            }
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 250)
            .liquidGlassCard(cornerRadius: 28, tint: SakuraPalette.calmCyan)
            .padding(.horizontal, 22)
            .onTapGesture {
                withAnimation(.spring()) {
                    isRevealed.toggle()
                }
            }

            Spacer()

            HStack(spacing: 12) {
                Button {
                    withAnimation {
                        isRevealed = false
                        cardIndex += 1
                    }
                } label: {
                    Text(L10n.tr("intervention.lengo.review_again", defaultValue: "Review Again"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .liquidGlassCard(cornerRadius: 99, tint: Color.white)
                }
                .buttonStyle(.plain)

                Button {
                    InterventionHaptics.shared.triggerSuccess()
                    masteredCount += 1
                    if masteredCount >= requiredCards {
                        onComplete()
                    } else {
                        withAnimation {
                            isRevealed = false
                            cardIndex += 1
                        }
                    }
                } label: {
                    Text(L10n.tr("intervention.lengo.got_it", defaultValue: "Got It!"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(SakuraPalette.sageGreen))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
    }

    private func speakWord(_ word: String) {
        #if canImport(AVFoundation)
        let utterance = AVSpeechUtterance(string: word)
        utterance.rate = 0.42
        speechSynthesizer.speak(utterance)
        #endif
    }
}

// MARK: 6f. StructuredInterventionView (Unfinished Task Warning)

private struct StructuredTaskSnapshot: Identifiable, Equatable {
    let id: UUID
    var title: String
    var timeWindow: String
    var isCompleted: Bool
}

public struct StructuredInterventionView: View {
    public let targetAppName: String
    public let onComplete: () -> Void

    @State private var tasks: [StructuredTaskSnapshot] = [
        StructuredTaskSnapshot(id: UUID(), title: "Deep Focus Work Block", timeWindow: "Now • 25m remaining", isCompleted: false),
        StructuredTaskSnapshot(id: UUID(), title: "Wrap up daily priority note", timeWindow: "Next • 15m", isCompleted: false)
    ]

    public init(
        targetAppName: String,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.onComplete = onComplete
    }

    private var hasUnfinishedTasks: Bool {
        tasks.contains { !$0.isCompleted }
    }

    public var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Image(systemName: hasUnfinishedTasks ? "checklist.unchecked" : "checklist.checked")
                    .font(.system(size: 46))
                    .foregroundStyle(hasUnfinishedTasks ? SakuraPalette.warmAmber : SakuraPalette.sageGreen)

                Text(L10n.tr("exercise.structured.title", defaultValue: "Structured Task Check"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)

                Text(
                    hasUnfinishedTasks
                        ? L10n.tr("intervention.structured.warning", defaultValue: "You still have an active Structured task before opening %@.", targetAppName)
                        : L10n.tr("intervention.structured.all_done", defaultValue: "Tasks completed — great focus!")
                )
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            }
            .padding(.top, 12)

            VStack(spacing: 10) {
                ForEach($tasks) { $task in
                    Button {
                        withAnimation(.spring()) {
                            task.isCompleted.toggle()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(task.isCompleted ? SakuraPalette.sageGreen : SakuraPalette.warmAmber)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title)
                                    .font(.subheadline.weight(.semibold))
                                    .strikethrough(task.isCompleted)
                                    .foregroundStyle(.white)
                                Text(task.timeWindow)
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            Spacer()
                        }
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 18, tint: task.isCompleted ? SakuraPalette.sageGreen : SakuraPalette.warmAmber)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)

            Spacer()

            VStack(spacing: 10) {
                Button {
                    onComplete()
                } label: {
                    Text(
                        hasUnfinishedTasks
                            ? L10n.tr("intervention.structured.complete_first", defaultValue: "Mark Tasks Complete to Continue")
                            : L10n.tr("common.continue", defaultValue: "Continue")
                    )
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .liquidGlassCard(cornerRadius: 99, tint: hasUnfinishedTasks ? Color.white : SakuraPalette.sageGreen)
                }
                .buttonStyle(.plain)
                .disabled(hasUnfinishedTasks)
                .opacity(hasUnfinishedTasks ? 0.5 : 1.0)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
    }
}

// MARK: 6g. FoldPhoneView (Device Posture / Fold Progression)

public struct FoldPhoneView: View {
    public let targetAppName: String
    public let onComplete: () -> Void

    @State private var foldStep: Int = 0
    @State private var faceDownSeconds: TimeInterval = 0
    @State private var isFaceDown: Bool = false

    #if canImport(CoreMotion)
    private let motionManager = CMMotionManager()
    #endif

    private let requiredFaceDownSeconds: TimeInterval = 4.0

    public init(
        targetAppName: String,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.onComplete = onComplete
    }

    public var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(SakuraPalette.deepIndigo)
                    .frame(width: 110, height: 180)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(isFaceDown ? SakuraPalette.sageGreen : SakuraPalette.sakuraBlush, lineWidth: 2.5)
                    )
                    .overlay(
                        Image(systemName: isFaceDown ? "checkmark.circle.fill" : "iphone.gen3")
                            .font(.system(size: 40))
                            .foregroundStyle(isFaceDown ? SakuraPalette.sageGreen : Color.white)
                    )
                    .rotation3DEffect(.degrees(isFaceDown ? 65 : 0), axis: (x: 1, y: 0, z: 0))
                    .animation(.spring(response: 0.45, dampingFraction: 0.75), value: isFaceDown)
            }

            VStack(spacing: 8) {
                Text(L10n.tr("exercise.foldPhone.title", defaultValue: "Fold Phone"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(
                    isFaceDown
                        ? L10n.tr("intervention.fold.holding", defaultValue: "Keep phone tilted face-down… %.1fs left", max(0, requiredFaceDownSeconds - faceDownSeconds))
                        : L10n.tr("intervention.fold.prompt", defaultValue: "Place or tilt your phone face-down for 4 seconds to reset posture before %@.", targetAppName)
                )
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            }

            ProgressView(value: min(1, faceDownSeconds / requiredFaceDownSeconds))
                .tint(SakuraPalette.sageGreen)
                .padding(.horizontal, 48)

            // Interactive hold fallback (works smoothly in Simulator or accessibility mode)
            Button {
                // Handled via press gesture below
            } label: {
                Text(L10n.tr("intervention.fold.hold_fallback", defaultValue: "Or press & hold to simulate folding phone down"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in isFaceDown = true }
                    .onEnded { _ in isFaceDown = false }
            )

            Spacer()
        }
        .onAppear {
            #if canImport(CoreMotion) && !targetEnvironment(simulator)
            if motionManager.isAccelerometerAvailable {
                motionManager.accelerometerUpdateInterval = 0.1
                motionManager.startAccelerometerUpdates(to: .main) { data, _ in
                    guard let z = data?.acceleration.z else { return }
                    // Positive z > 0.75 indicates face-down orientation on iOS
                    isFaceDown = z > 0.75
                }
            }
            #endif
        }
        .onDisappear {
            #if canImport(CoreMotion)
            motionManager.stopAccelerometerUpdates()
            #endif
        }
        .task {
            let step: TimeInterval = 0.1
            while !Task.isCancelled && faceDownSeconds < requiredFaceDownSeconds {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                if isFaceDown {
                    faceDownSeconds = min(requiredFaceDownSeconds, faceDownSeconds + step)
                    if faceDownSeconds >= requiredFaceDownSeconds {
                        InterventionHaptics.shared.triggerSuccess()
                        onComplete()
                        break
                    }
                }
            }
        }
    }
}
