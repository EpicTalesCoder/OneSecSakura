import CoreData
import SharedKit
import SwiftUI

public struct CustomizeAndAlternativesView: View {
    @ObservedObject var viewModel: AppStateViewModel
    @ObservedObject private var storeKit = StoreKitManager.shared

    // Journaling States
    @State private var journalSubTab: JournalSubTab = .editor
    @State private var journalKind: String = "morning"
    @State private var currentPromptIndex: Int = 0
    @State private var journalBodyText: String = ""
    @State private var selectedEmotions: Set<String> = []
    @State private var customPromptText: String = ""
    @State private var customPrompts: [String] = []
    @State private var selectedCalendarDate: Date = Date()
    @State private var savedJournalEntries: [CDJournalEntry] = []

    // Healthy Alternatives States
    @State private var isAddingAlternative: Bool = false
    @State private var newAltTitle: String = ""
    @State private var newAltEmoji: String = "🌸"
    @State private var newAltCategory: HealthyAlternativeCategory = .activity
    @State private var newAltURLOrPhone: String = ""
    @State private var newReadingURL: String = ""
    @State private var newReadingTitle: String = ""
    @State private var readingListItems: [CDReadingListItem] = []

    // Safari Extension States
    @State private var newSafariHost: String = ""
    @State private var newSafariAllowlistToken: String = ""
    @State private var editingSafariRule: SafariSiteRule?

    // Tips Article Reader
    @State private var selectedArticle: WellnessArticle?

    public enum JournalSubTab: String, CaseIterable, Identifiable {
        case editor, calendar, prompts, history
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .editor: return L10n.tr("journal.tab.write", defaultValue: "Write")
            case .calendar: return L10n.tr("journal.tab.calendar", defaultValue: "Calendar")
            case .prompts: return L10n.tr("journal.prompt_generator", defaultValue: "Prompts")
            case .history: return L10n.tr("journal.tab.history", defaultValue: "History")
            }
        }
    }

    public struct WellnessArticle: Identifiable, Hashable {
        public let id: String
        public let title: String
        public let subtitle: String
        public let tag: String
        public let readMinutes: Int
        public let body: String
    }

    private let curatedPrompts: [String] = [
        "What would make today feel peaceful and intentional?",
        "What emotion am I trying to distract myself from right now?",
        "Which small offline action would my future self thank me for?",
        "What was one mindful win from this week?",
        "What is draining my attention, and what nourishes it?"
    ]

    private let emotionExplorerTags: [String] = [
        "Calm 🌸", "Focused 🎯", "Bored 🥱", "Anxious 😟",
        "Tired 😴", "Grateful 🙏", "Overwhelmed 🌊", "Curious ✨",
        "Lonely 🫂", "Motivated 🔥"
    ]

    private let articles: [WellnessArticle] = [
        WellnessArticle(
            id: "pnas-2023",
            title: "Why a 1-Second Pause Cuts Social Media Use by 57%",
            subtitle: "Peer-reviewed PNAS 2023 study findings",
            tag: "Science • PNAS",
            readMinutes: 4,
            body: "Unconscious app opening is driven by habit loops reinforced by instant variable rewards. Introducing a 3-to-10 second mindful breathing friction breaks automatic motor memory and activates prefrontal reflection, leading to a 57% reduction in distracting opens across 6 weeks."
        ),
        WellnessArticle(
            id: "chi-2024",
            title: "Design Friction & Intentional App Switching",
            subtitle: "CHI 2024 human-computer interaction insights",
            tag: "Research • CHI 2024",
            readMinutes: 3,
            body: "Overly aggressive blocks can backfire when users legitimately need 2FA codes or quick replies. Intentional App Switching measures brief close-and-reopen intervals so mindful workflows stay smooth while mindless loops are intercepted."
        ),
        WellnessArticle(
            id: "implementation-intentions",
            title: "Implementation Intentions & Healthy Alternatives",
            subtitle: "Replacing the cue instead of fighting willpower",
            tag: "Habit Science",
            readMinutes: 3,
            body: "When you pair an urge ('Whenever I reach for TikTok') with a concrete positive alternative ('I will sip tea or text a close friend'), habit replacement succeeds at nearly 2x the rate of pure restriction."
        ),
        WellnessArticle(
            id: "sleep-morning",
            title: "Phone-Free Mornings & Dopamine Baseline",
            subtitle: "Protecting the first 60 minutes after waking",
            tag: "Sleep & Circadian",
            readMinutes: 4,
            body: "Checking feeds within minutes of waking floods working memory with external urgency. Phone-Free Morning pairs HealthKit sleep detection with Screen Time shields so your morning starts in reality, not a feed."
        )
    ]

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CustomizeSectionTab.allCases) { section in
                            let selected = viewModel.customizeSection == section
                            Button {
                                viewModel.customizeSection = section
                            } label: {
                                Label(section.title, systemImage: section.systemImage)
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        selected ? AnyShapeStyle(SakuraTheme.brandGradient) : AnyShapeStyle(Color.secondary.opacity(0.12)),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }

                ScrollView {
                    VStack(spacing: 16) {
                        switch viewModel.customizeSection {
                        case .interventions:
                            interventionsGalleryContent
                        case .journaling:
                            journalingHubContent
                        case .healthyAlternatives:
                            healthyAlternativesContent
                        case .tips:
                            tipsReaderContent
                        case .safariExtension:
                            safariExtensionContent
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 100)
                }
            }
            .navigationTitle(L10n.Tabs.customize)
            .onAppear {
                refreshLocalData()
            }
            .sheet(isPresented: $isAddingAlternative) {
                addHealthyAlternativeSheet
            }
            .sheet(item: $editingSafariRule) { rule in
                safariRuleEditorSheet(rule)
            }
            .sheet(item: $selectedArticle) { article in
                articleDetailSheet(article)
            }
            .sheet(isPresented: $viewModel.isMorningJournalSheetPresented) {
                NavigationStack {
                    ScrollView {
                        journalingHubContent.padding()
                    }
                    .navigationTitle(L10n.tr("journal.morning", defaultValue: "Morning Journal"))
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(L10n.tr("common.done", defaultValue: "Done")) {
                                viewModel.isMorningJournalSheetPresented = false
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $viewModel.isLengoIntegrationSheetPresented) {
                lengoIntegrationSheet
            }
        }
    }

    // MARK: - 1. Interventions Gallery & Integrations

    private var interventionsGalleryContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("customize.gallery.title", defaultValue: "Intervention Exercise Gallery (27 Modes)"))
                    .sakuraAccessibleFont(size: 18, weight: .bold)
                Text(L10n.tr("customize.gallery.desc", defaultValue: "Tap any exercise to test it live with Mèo Sakura, or assign multiple exercises per app in Overview."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sakuraGlassCard(cornerRadius: 18, tint: SakuraTheme.sakuraPink)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(InterventionExerciseType.allCases) { exercise in
                    let unlocked = storeKit.isExerciseUnlocked(exercise)
                    Button {
                        if unlocked {
                            viewModel.launchTestIntervention(exercise: exercise)
                        } else {
                            viewModel.presentPaywall(for: .advancedExercises)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: exercise.systemImage)
                                    .font(.title3)
                                    .foregroundStyle(SakuraTheme.sakuraPink)
                                Spacer()
                                if !unlocked {
                                    Text("PRO")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                                        .foregroundStyle(SakuraTheme.sakuraPink)
                                }
                            }
                            Text(L10n.tr(exercise.titleKey, defaultValue: exercise.rawValue))
                                .sakuraAccessibleFont(size: 14, weight: .bold)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(L10n.tr(exercise.descriptionKey, defaultValue: ""))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                        .sakuraGlassCard(cornerRadius: 18)
                    }
                    .buttonStyle(.plain)
                }
            }

            integrationsCard
        }
    }

    private var integrationsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("customize.integrations", defaultValue: "Partner Integrations"))
                .sakuraAccessibleFont(size: 16, weight: .bold)

            Toggle(isOn: $viewModel.lengoIntegrationEnabled) {
                VStack(alignment: .leading) {
                    Text("LENGO Vocabulary (25+ Languages)").fontWeight(.semibold)
                    Text("Complete \(viewModel.lengoRequiredFlashcards) flashcards in \(viewModel.lengoTargetLanguage) to unlock").font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(SakuraTheme.oneSecCyan)

            Toggle(isOn: $viewModel.structuredIntegrationEnabled) {
                VStack(alignment: .leading) {
                    Text("Structured Day Planner").fontWeight(.semibold)
                    Text("Keep distracting apps paused until your current task finishes").font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(SakuraTheme.oneSecCyan)

            Toggle("stoic. Journaling Sync", isOn: $viewModel.stoicSyncEnabled)
                .tint(SakuraTheme.sakuraPink)
            Toggle("Reflective Companion iCloud Sync", isOn: $viewModel.reflectiveSyncEnabled)
                .tint(SakuraTheme.sakuraPink)
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    // MARK: - 2. Journaling Hub

    private var journalingHubContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $journalSubTab) {
                ForEach(JournalSubTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch journalSubTab {
            case .editor:
                journalEditorCard
            case .calendar:
                journalCalendarCard
            case .prompts:
                journalPromptsCard
            case .history:
                journalHistoryCard
            }
        }
    }

    private var journalEditorCard: some View {
        let activePrompt = (curatedPrompts + customPrompts)[safe: currentPromptIndex] ?? curatedPrompts[0]
        return VStack(alignment: .leading, spacing: 12) {
            Picker("Mode", selection: $journalKind) {
                Text(L10n.tr("journal.morning", defaultValue: "Morning")).tag("morning")
                Text(L10n.tr("journal.evening", defaultValue: "Evening")).tag("evening")
                Text("Mid-Week").tag("midWeek")
                Text("Weekly").tag("weekly")
                Text("Monthly").tag("monthly")
            }
            .pickerStyle(.segmented)

            HStack {
                Text(activePrompt)
                    .sakuraAccessibleFont(size: 15, weight: .bold)
                    .foregroundStyle(SakuraTheme.sakuraPink)
                Spacer()
                Button {
                    let total = curatedPrompts.count + customPrompts.count
                    currentPromptIndex = (currentPromptIndex + 1) % max(1, total)
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
            }

            Text(L10n.tr("journal.emotion_explorer", defaultValue: "Emotion Explorer"))
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(emotionExplorerTags, id: \.self) { tag in
                        let selected = selectedEmotions.contains(tag)
                        Button(tag) {
                            if selected { selectedEmotions.remove(tag) } else { selectedEmotions.insert(tag) }
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selected ? SakuraTheme.sakuraPink : Color.secondary.opacity(0.12), in: Capsule())
                        .foregroundStyle(selected ? .white : .primary)
                        .buttonStyle(.plain)
                    }
                }
            }

            TextEditor(text: $journalBodyText)
                .frame(minHeight: 140)
                .padding(8)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

            HStack {
                let words = journalBodyText.split { $0.isWhitespace || $0.isNewline }.count
                Text("\(words) words")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    viewModel.saveJournalEntry(
                        kind: journalKind,
                        prompts: [activePrompt],
                        answers: [journalBodyText],
                        bodyText: journalBodyText,
                        emotions: Array(selectedEmotions)
                    )
                    journalBodyText = ""
                    selectedEmotions = []
                    refreshLocalData()
                    journalSubTab = .history
                } label: {
                    Label(L10n.tr("journal.save_and_close", defaultValue: "Save Entry"), systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(SakuraTheme.brandGradient, in: Capsule())
                        .foregroundStyle(.white)
                }
                .disabled(journalBodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.sakuraPink)
    }

    private var journalCalendarCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker(
                L10n.tr("journal.calendar_pick", defaultValue: "Select Date"),
                selection: $selectedCalendarDate,
                displayedComponents: [.date]
            )
            .datePickerStyle(.graphical)
            .tint(SakuraTheme.sakuraPink)

            let dayEntries = savedJournalEntries.filter {
                guard let date = $0.creationDate else { return false }
                return Calendar.current.isDate(date, inSameDayAs: selectedCalendarDate)
            }

            if dayEntries.isEmpty {
                Text(L10n.tr("journal.no_entries_day", defaultValue: "No journal entries recorded on this day."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(dayEntries, id: \.objectID) { entry in
                    journalEntryRow(entry)
                }
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private var journalPromptsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("journal.prompt_generator", defaultValue: "Prompt Generator & Custom Prompts"))
                .sakuraAccessibleFont(size: 16, weight: .bold)

            HStack {
                TextField(L10n.tr("journal.add_prompt_placeholder", defaultValue: "Add your own reflection prompt..."), text: $customPromptText)
                    .textFieldStyle(.roundedBorder)
                Button(L10n.tr("common.add", defaultValue: "Add")) {
                    let trimmed = customPromptText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    customPrompts.append(trimmed)
                    customPromptText = ""
                }
            }

            ForEach(Array((curatedPrompts + customPrompts).enumerated()), id: \.offset) { index, prompt in
                Button {
                    currentPromptIndex = index
                    journalSubTab = .editor
                } label: {
                    HStack {
                        Text(prompt)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(SakuraTheme.sakuraPink)
                    }
                    .padding(10)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private var journalHistoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("journal.history_title", defaultValue: "Journal History"))
                .sakuraAccessibleFont(size: 16, weight: .bold)

            if savedJournalEntries.isEmpty {
                Text(L10n.tr("journal.history_empty", defaultValue: "Your saved Morning, Evening, and Intervention reflections will appear here."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(savedJournalEntries, id: \.objectID) { entry in
                    journalEntryRow(entry)
                }
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private func journalEntryRow(_ entry: CDJournalEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text((entry.type ?? "journal").capitalized)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(SakuraTheme.sakuraPink.opacity(0.16), in: Capsule())
                    .foregroundStyle(SakuraTheme.sakuraPink)
                Spacer()
                if let date = entry.creationDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            if let prompt = entry.prompts?.first {
                Text(prompt)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(entry.text ?? entry.textsForPrompts?.first ?? "")
                .font(.subheadline)
            if let emotions = entry.selectedEmotions, !emotions.isEmpty {
                Text(emotions.joined(separator: " • "))
                    .font(.caption2)
                    .foregroundStyle(SakuraTheme.oneSecCyan)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - 3. Healthy Alternatives & Reading List

    private var healthyAlternativesContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("healthy.title", defaultValue: "Healthy Alternatives"))
                        .sakuraAccessibleFont(size: 18, weight: .bold)
                    Text(L10n.tr("healthy.subtitle", defaultValue: "Suggested post-intervention instead of mindless scrolling"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    isAddingAlternative = true
                } label: {
                    Label(L10n.tr("healthy.add", defaultValue: "Add"), systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SakuraTheme.sakuraPink)
                }
            }

            ForEach(viewModel.healthyAlternatives) { item in
                HStack(spacing: 12) {
                    Text(item.emoji)
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .sakuraAccessibleFont(size: 15, weight: .semibold)
                        Text("\(L10n.tr(item.category.titleKey, defaultValue: item.category.rawValue))\(item.durationEstimateMinutes.map { " • \($0)m" } ?? "")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { item.isEnabled },
                        set: { enabled in
                            var items = viewModel.healthyAlternatives
                            if let idx = items.firstIndex(where: { $0.id == item.id }) {
                                items[idx].isEnabled = enabled
                                viewModel.saveHealthyAlternatives(items)
                            }
                        }
                    ))
                    .labelsHidden()
                    .tint(SakuraTheme.matchaMint)
                }
                .padding(12)
                .sakuraGlassCard(cornerRadius: 16)
            }

            // Reading List Card
            VStack(alignment: .leading, spacing: 10) {
                Label(L10n.tr("healthy.category.readingList", defaultValue: "one sec Reading List"), systemImage: "books.vertical.fill")
                    .sakuraAccessibleFont(size: 16, weight: .bold)
                    .foregroundStyle(SakuraTheme.oneSecCyan)

                HStack {
                    TextField("Article Title", text: $newReadingTitle)
                        .textFieldStyle(.roundedBorder)
                    TextField("https://...", text: $newReadingURL)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(L10n.tr("common.add", defaultValue: "Add")) {
                        if let url = URL(string: newReadingURL.hasPrefix("http") ? newReadingURL : "https://\(newReadingURL)") {
                            viewModel.addReadingListItem(url: url, title: newReadingTitle.isEmpty ? nil : newReadingTitle)
                            newReadingTitle = ""
                            newReadingURL = ""
                            refreshLocalData()
                        }
                    }
                    .disabled(newReadingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                ForEach(readingListItems, id: \.objectID) { item in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.title ?? "Saved Article").font(.subheadline.weight(.semibold))
                            if let url = item.url {
                                Text(url.absoluteString).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        if item.readDate != nil {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(SakuraTheme.matchaMint)
                        }
                    }
                }
            }
            .padding(16)
            .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.oneSecCyan)
        }
    }

    // MARK: - 4. Tips & Science Reader

    private var tipsReaderContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("tips.scientific_background", defaultValue: "Science-Backed Digital Wellbeing"))
                    .sakuraAccessibleFont(size: 18, weight: .bold)
                Text(L10n.tr("tips.pnas_finding", defaultValue: "Grounded in peer-reviewed psychology and HCI research."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sakuraGlassCard(cornerRadius: 18, tint: SakuraTheme.oneSecCyan)

            ForEach(articles) { article in
                Button {
                    selectedArticle = article
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(article.tag)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(SakuraTheme.sakuraPink.opacity(0.16), in: Capsule())
                                .foregroundStyle(SakuraTheme.sakuraPink)
                            Spacer()
                            Text("\(article.readMinutes) min read")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(article.title)
                            .sakuraAccessibleFont(size: 16, weight: .bold)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Text(article.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sakuraGlassCard(cornerRadius: 18)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 5. Safari Extension & Domain Rules

    private var safariExtensionContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Label(L10n.tr("safari.setup.title", defaultValue: "Safari Web Extension Setup"), systemImage: "safari.fill")
                    .sakuraAccessibleFont(size: 17, weight: .bold)
                    .foregroundStyle(SakuraTheme.oneSecCyan)
                Text(L10n.tr("safari.setup.steps", defaultValue: "1. Open iOS Settings → Safari → Extensions.\n2. Enable “one sec Safari Extension”.\n3. Set permission to “Allow” on All Websites so overlays & allowlists work seamlessly."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sakuraGlassCard(cornerRadius: 18, tint: SakuraTheme.oneSecCyan)

            HStack {
                TextField("Add domain (e.g. youtube.com)", text: $newSafariHost)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(L10n.tr("safari.popup.add_website", defaultValue: "Add Site")) {
                    let host = SafariSiteRule.normalizeHost(newSafariHost)
                    guard !host.isEmpty else { return }
                    viewModel.upsertSafariRule(SafariSiteRule(host: host))
                    newSafariHost = ""
                }
                .buttonStyle(.borderedProminent)
                .tint(SakuraTheme.sakuraPink)
                .disabled(newSafariHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ForEach(viewModel.safariRules) { rule in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.host)
                                .sakuraAccessibleFont(size: 15, weight: .bold)
                            Text("\(L10n.tr(rule.mode.titleKey, defaultValue: rule.mode.rawValue)) • \(rule.openAttemptsLast24h) attempts • \(Int(rule.consumedVisibleSecondsToday))s today")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { rule.isEnabled },
                            set: { enabled in
                                var updated = rule
                                updated.isEnabled = enabled
                                viewModel.upsertSafariRule(updated)
                            }
                        ))
                        .labelsHidden()
                        .tint(SakuraTheme.sakuraPink)
                    }

                    if !rule.allowedSubdomainsOrPaths.isEmpty {
                        Text("Allowlist: \(rule.allowedSubdomainsOrPaths.joined(separator: ", "))")
                            .font(.caption2)
                            .foregroundStyle(SakuraTheme.matchaMint)
                    }

                    HStack {
                        Button(L10n.tr("safari.edit_rule", defaultValue: "Edit Allowlist & Timer")) {
                            editingSafariRule = rule
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SakuraTheme.sakuraPink)

                        Spacer()

                        Button(L10n.tr("common.remove", defaultValue: "Remove"), role: .destructive) {
                            viewModel.removeSafariRule(id: rule.id)
                        }
                        .font(.caption)
                    }
                }
                .padding(14)
                .sakuraGlassCard(cornerRadius: 18)
            }
        }
    }

    // MARK: - Sub-Sheets

    private var addHealthyAlternativeSheet: some View {
        NavigationStack {
            Form {
                TextField("Title (e.g. Call Mom)", text: $newAltTitle)
                TextField("Emoji", text: $newAltEmoji)
                Picker("Category", selection: $newAltCategory) {
                    ForEach(HealthyAlternativeCategory.allCases) { cat in
                        Text(L10n.tr(cat.titleKey, defaultValue: cat.rawValue)).tag(cat)
                    }
                }
                TextField("URL Scheme / Phone / Shortcut Name (optional)", text: $newAltURLOrPhone)
                    .textInputAutocapitalization(.never)
            }
            .navigationTitle(L10n.tr("healthy.add", defaultValue: "Add Healthy Alternative"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", defaultValue: "Cancel")) { isAddingAlternative = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.add", defaultValue: "Add")) {
                        let item = HealthyAlternativeItem(
                            title: newAltTitle,
                            emoji: newAltEmoji.isEmpty ? "🌸" : newAltEmoji,
                            category: newAltCategory,
                            urlSchemeOrIdentifier: newAltURLOrPhone.isEmpty ? nil : newAltURLOrPhone
                        )
                        var current = viewModel.healthyAlternatives
                        current.append(item)
                        viewModel.saveHealthyAlternatives(current)
                        newAltTitle = ""
                        newAltURLOrPhone = ""
                        isAddingAlternative = false
                    }
                    .disabled(newAltTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func safariRuleEditorSheet(_ rule: SafariSiteRule) -> some View {
        NavigationStack {
            Form {
                Section(rule.host) {
                    Picker("Mode", selection: Binding(
                        get: { rule.mode },
                        set: { mode in
                            var updated = rule
                            updated.mode = mode
                            viewModel.upsertSafariRule(updated)
                            editingSafariRule = updated
                        }
                    )) {
                        Text(L10n.tr("mode.immediate.title", defaultValue: "Immediate")).tag(InterventionMode.immediate)
                        Text(L10n.tr("mode.delayed.title", defaultValue: "Delayed")).tag(InterventionMode.delayed)
                    }

                    Toggle("Re-Intervention Timer", isOn: Binding(
                        get: { rule.reInterventionEnabled },
                        set: { enabled in
                            var updated = rule
                            updated.reInterventionEnabled = enabled
                            viewModel.upsertSafariRule(updated)
                            editingSafariRule = updated
                        }
                    ))
                }

                Section(L10n.tr("safari.popup.allowlist_hint", defaultValue: "Allowlist Subdomains / Paths (e.g. studio.youtube.com)")) {
                    HStack {
                        TextField("studio.youtube.com", text: $newSafariAllowlistToken)
                            .textInputAutocapitalization(.never)
                        Button(L10n.tr("common.add", defaultValue: "Add")) {
                            let token = newSafariAllowlistToken.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !token.isEmpty else { return }
                            var updated = rule
                            updated.allowedSubdomainsOrPaths.append(token)
                            viewModel.upsertSafariRule(updated)
                            editingSafariRule = updated
                            newSafariAllowlistToken = ""
                        }
                    }

                    ForEach(rule.allowedSubdomainsOrPaths, id: \.self) { token in
                        HStack {
                            Text(token)
                            Spacer()
                            Button(role: .destructive) {
                                var updated = rule
                                updated.allowedSubdomainsOrPaths.removeAll { $0 == token }
                                viewModel.upsertSafariRule(updated)
                                editingSafariRule = updated
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle(rule.host)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) { editingSafariRule = nil }
                }
            }
        }
    }

    private func articleDetailSheet(_ article: WellnessArticle) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(article.tag)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                        .foregroundStyle(SakuraTheme.sakuraPink)

                    Text(article.title)
                        .sakuraAccessibleFont(size: 24, weight: .bold)

                    Text(article.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Divider()

                    Text(article.body)
                        .sakuraAccessibleFont(size: 16)
                        .lineSpacing(6)
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) { selectedArticle = nil }
                }
            }
        }
    }

    private var lengoIntegrationSheet: some View {
        NavigationStack {
            Form {
                Toggle("Enable LENGO Vocab Intervention", isOn: $viewModel.lengoIntegrationEnabled)
                Picker("Target Language", selection: $viewModel.lengoTargetLanguage) {
                    ForEach(["Japanese", "Vietnamese", "Spanish", "German", "French", "Korean"], id: \.self) { lang in
                        Text(lang).tag(lang)
                    }
                }
                Stepper("Flashcards per unlock: \(viewModel.lengoRequiredFlashcards)", value: $viewModel.lengoRequiredFlashcards, in: 1...20)
                Button("Test LENGO Flashcard Exercise") {
                    viewModel.isLengoIntegrationSheetPresented = false
                    viewModel.launchTestIntervention(exercise: .lengo)
                }
            }
            .navigationTitle("LENGO Integration")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) {
                        viewModel.isLengoIntegrationSheetPresented = false
                    }
                }
            }
        }
    }

    private func refreshLocalData() {
        savedJournalEntries = viewModel.fetchJournalEntries()
        readingListItems = viewModel.fetchReadingListItems()
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
