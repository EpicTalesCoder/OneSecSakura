import SharedKit
import SwiftUI

public struct BlockTabView: View {
    @ObservedObject var viewModel: AppStateViewModel
    @ObservedObject private var storeKit = StoreKitManager.shared

    @State private var showTimelineView: Bool = true
    @State private var isNewBlockSheetPresented: Bool = false
    @State private var isBlockSettingsPresented: Bool = false
    @State private var isRecurringEditorPresented: Bool = false
    @State private var isSmartTriggersPresented: Bool = false
    @State private var selectedSmartTriggerTab: SmartTriggerSubTab = .morning
    @State private var inspectedSession: BlockSession?

    // Manual Block Builder State (up to 200h)
    @State private var manualName: String = "Deep Focus"
    @State private var manualHours: Int = 1
    @State private var manualMinutes: Int = 0
    @State private var manualScope: BlockScope = .blockSelected
    @State private var manualStrictness: BlockStrictness = .soft
    @State private var manualSelectedAppIDs: Set<String> = []
    @State private var manualExemptAppIDs: Set<String> = []
    @State private var manualDomainsText: String = ""

    // Recurring Schedule Editor State
    @State private var recurringName: String = "Workday Focus"
    @State private var recurringStartHour: Int = 9
    @State private var recurringStartMinute: Int = 0
    @State private var recurringEndHour: Int = 17
    @State private var recurringEndMinute: Int = 0
    @State private var recurringWeekdays: Set<Weekday> = Weekday.workdays
    @State private var recurringStrictness: BlockStrictness = .soft
    @State private var recurringScope: BlockScope = .blockSelected
    @State private var recurringNeverActiveGroup: Bool = false

    // Location & NFC & Detox input states
    @State private var newLocationName: String = ""
    @State private var newLocationLat: String = "10.7769"
    @State private var newLocationLon: String = "106.7009"
    @State private var newLocationRadius: Double = 150
    @State private var newLocationMode: LocationTriggerMode = .blockInside
    @State private var newNFCTagName: String = ""
    @State private var newNFCMode: NFCActionMode = .toggleBlock
    @State private var newDetoxURL: String = ""

    public enum SmartTriggerSubTab: String, CaseIterable, Identifiable {
        case morning, steps, location, nfc, adultDetox
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .morning: return L10n.tr("block.kind.phoneFreeMorning", defaultValue: "Morning")
            case .steps: return L10n.tr("block.kind.stepCount", defaultValue: "Steps")
            case .location: return L10n.tr("block.kind.location", defaultValue: "Location")
            case .nfc: return L10n.tr("block.kind.nfc", defaultValue: "NFC")
            case .adultDetox: return L10n.tr("block.kind.adultDetox", defaultValue: "Detox")
            }
        }
    }

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    quickActionsHeader

                    if showTimelineView {
                        timelineDayCard
                    }

                    activeSessionsSection

                    recurringSchedulesSection

                    smartTriggersGridSection
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
            .navigationTitle(L10n.Tabs.block)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Picker("", selection: $showTimelineView) {
                        Image(systemName: "calendar.day.timeline.leading").tag(true)
                        Image(systemName: "list.bullet").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 92)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 10) {
                        Button {
                            isBlockSettingsPresented = true
                        } label: {
                            Image(systemName: "bell.slash.circle")
                        }
                        Button {
                            prepareNewManualBlock()
                            isNewBlockSheetPresented = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(SakuraTheme.sakuraPink)
                        }
                    }
                }
            }
            .sheet(isPresented: $isNewBlockSheetPresented) {
                newBlockBuilderSheet
            }
            .sheet(isPresented: $isRecurringEditorPresented) {
                recurringScheduleSheet
            }
            .sheet(isPresented: $isBlockSettingsPresented) {
                blockSettingsSheet
            }
            .sheet(isPresented: $isSmartTriggersPresented) {
                smartTriggersDetailSheet
            }
            .sheet(item: $inspectedSession) { session in
                sessionDetailSheet(session)
            }
            .onChange(of: viewModel.selectedBlockSessionID) { sessionID in
                if let sessionID, let match = viewModel.blockSessions.first(where: { $0.id == sessionID }) {
                    inspectedSession = match
                    viewModel.selectedBlockSessionID = nil
                }
            }
        }
    }

    // MARK: - Header & Timeline

    private var quickActionsHeader: some View {
        HStack(spacing: 12) {
            Button {
                prepareNewManualBlock()
                isNewBlockSheetPresented = true
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "bolt.shield.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                    Text(L10n.tr("block.start_session", defaultValue: "Start Manual Block"))
                        .sakuraAccessibleFont(size: 15, weight: .bold)
                        .foregroundStyle(.white)
                    Text(L10n.tr("block.max_hours_hint", defaultValue: "Up to 200h • Soft or Strict"))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.88))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(SakuraTheme.brandGradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                isRecurringEditorPresented = true
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.title2)
                        .foregroundStyle(SakuraTheme.sakuraPink)
                    Text(L10n.tr("block.add_recurring", defaultValue: "Recurring Schedule"))
                        .sakuraAccessibleFont(size: 15, weight: .bold)
                        .foregroundStyle(.primary)
                    Text("\(viewModel.recurringSchedules.count) \(L10n.tr("block.schedules_count", defaultValue: "configured"))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.sakuraPink)
            }
            .buttonStyle(.plain)
        }
    }

    private var timelineDayCard: some View {
        let currentHour = Calendar.current.component(.hour, from: Date())
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("block.timeline_today", defaultValue: "Today's Block Timeline"), systemImage: "clock.fill")
                    .sakuraAccessibleFont(size: 15, weight: .bold)
                Spacer()
                Text("\(currentHour):00")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(SakuraTheme.sakuraPink)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.secondary.opacity(0.14))
                        .frame(height: 28)

                    ForEach(viewModel.recurringSchedules.filter { $0.isEnabled && !$0.isNeverActiveGroupForShortcuts }) { schedule in
                        let startFrac = Double(schedule.defaultWindow.startMinutesFromMidnight) / 1440.0
                        let endFrac = Double(schedule.defaultWindow.endMinutesFromMidnight) / 1440.0
                        let widthFrac = max(0.04, endFrac > startFrac ? (endFrac - startFrac) : (1.0 - startFrac))
                        RoundedRectangle(cornerRadius: 8)
                            .fill(schedule.strictness == .strict ? SakuraTheme.strictCrimson.opacity(0.75) : SakuraTheme.oneSecCyan.opacity(0.75))
                            .frame(width: geo.size.width * widthFrac, height: 24)
                            .offset(x: geo.size.width * startFrac)
                    }

                    if !viewModel.bannerVisibleBlockSessions.isEmpty {
                        let nowFrac = Double(currentHour) / 24.0
                        RoundedRectangle(cornerRadius: 8)
                            .fill(SakuraTheme.sakuraPink.opacity(0.85))
                            .frame(width: max(22, geo.size.width * 0.14), height: 24)
                            .offset(x: min(geo.size.width - 22, geo.size.width * nowFrac))
                    }

                    Rectangle()
                        .fill(Color.primary)
                        .frame(width: 2, height: 34)
                        .offset(x: geo.size.width * (Double(currentHour) / 24.0))
                }
            }
            .frame(height: 34)

            HStack {
                Text("00:00")
                Spacer()
                Text("06:00")
                Spacer()
                Text("12:00")
                Spacer()
                Text("18:00")
                Spacer()
                Text("24:00")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 20)
    }

    // MARK: - Active & Simultaneous Sessions

    private var activeSessionsSection: some View {
        let sessions = viewModel.blockSessions
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("block.sessions_title", defaultValue: "Block Sessions"))
                    .sakuraAccessibleFont(size: 17, weight: .bold)
                Spacer()
                Text("\(viewModel.bannerVisibleBlockSessions.count) \(L10n.tr("block.active_count", defaultValue: "active"))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SakuraTheme.sakuraPink)
            }

            if sessions.isEmpty {
                Text(L10n.tr("block.no_sessions", defaultValue: "No manual block sessions running. Start one above (simultaneous blocks supported!)."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sakuraGlassCard(cornerRadius: 16)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    ForEach(sessions) { session in
                        sessionRowCard(session, at: context.date)
                    }
                }
            }
        }
    }

    private func sessionRowCard(_ session: BlockSession, at date: Date) -> some View {
        let remaining = session.remainingSeconds(at: date)
        let active = session.isCurrentlyActive(at: date) || session.status == .paused

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(session.name)
                            .sakuraAccessibleFont(size: 16, weight: .bold)
                        Text(session.isStrict
                             ? L10n.tr("block.strictness.strict", defaultValue: "Strict")
                             : L10n.tr("block.strictness.soft", defaultValue: "Soft"))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background((session.isStrict ? SakuraTheme.strictCrimson : SakuraTheme.matchaMint).opacity(0.18), in: Capsule())
                            .foregroundStyle(session.isStrict ? SakuraTheme.strictCrimson : SakuraTheme.matchaMint)
                    }

                    Text("\(L10n.tr(session.scope.titleKey, defaultValue: session.scope.rawValue)) • \(active ? SakuraTheme.formatDuration(remaining) : session.status.rawValue.capitalized)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if session.allowsPause && (session.status == .active || session.status == .paused) {
                    Button {
                        if session.status == .paused {
                            viewModel.resumeBlockSession(id: session.id)
                        } else {
                            viewModel.pauseBlockSession(id: session.id)
                        }
                    } label: {
                        Image(systemName: session.status == .paused ? "play.circle.fill" : "pause.circle.fill")
                            .font(.title2)
                            .foregroundStyle(SakuraTheme.sakuraPink)
                    }
                    .buttonStyle(.plain)
                }
            }

            if active {
                ProgressView(value: session.progress(at: date))
                    .tint(session.isStrict ? SakuraTheme.strictCrimson : SakuraTheme.sakuraPink)
            }

            HStack {
                Button(L10n.tr("common.details", defaultValue: "Details")) {
                    inspectedSession = session
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(SakuraTheme.oneSecCyan)

                Spacer()

                if !session.isStrict {
                    if active {
                        Button(L10n.tr("block.end_session", defaultValue: "End Early")) {
                            viewModel.endBlockSession(id: session.id)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                    } else {
                        Button(L10n.tr("common.delete", defaultValue: "Delete")) {
                            viewModel.deleteBlockSession(id: session.id)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    }
                } else if active {
                    Label(L10n.tr("block.strict_locked_hint", defaultValue: "Locked until timer ends"), systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(SakuraTheme.strictCrimson)
                }
            }
        }
        .padding(14)
        .sakuraGlassCard(cornerRadius: 18, tint: session.isStrict ? SakuraTheme.strictCrimson : SakuraTheme.sakuraPink)
    }

    // MARK: - Recurring Schedules

    private var recurringSchedulesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("block.kind.recurring", defaultValue: "Recurring Schedules"))
                    .sakuraAccessibleFont(size: 17, weight: .bold)
                Spacer()
                Button(L10n.tr("common.add", defaultValue: "Add")) {
                    isRecurringEditorPresented = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SakuraTheme.sakuraPink)
            }

            if viewModel.recurringSchedules.isEmpty {
                Text(L10n.tr("block.no_recurring", defaultValue: "Create named schedules (e.g. Deep Work, Sleep Wind-down) or Shortcuts-triggered app groups."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sakuraGlassCard(cornerRadius: 16)
            } else {
                ForEach(viewModel.recurringSchedules) { schedule in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(schedule.name)
                                .sakuraAccessibleFont(size: 15, weight: .bold)
                            Text(String(format: "%02d:%02d – %02d:%02d • %@", schedule.defaultWindow.startHour, schedule.defaultWindow.startMinute, schedule.defaultWindow.endHour, schedule.defaultWindow.endMinute, schedule.strictness == .strict ? "Strict" : "Soft"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { schedule.isEnabled },
                            set: { enabled in
                                var list = viewModel.recurringSchedules
                                if let idx = list.firstIndex(where: { $0.id == schedule.id }) {
                                    list[idx].isEnabled = enabled
                                    viewModel.saveRecurringSchedules(list)
                                }
                            }
                        ))
                        .labelsHidden()
                        .tint(SakuraTheme.sakuraPink)
                    }
                    .padding(14)
                    .sakuraGlassCard(cornerRadius: 16)
                }
            }
        }
    }

    // MARK: - Smart Triggers Grid

    private var smartTriggersGridSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("block.smart_triggers", defaultValue: "Smart Triggers & Detox"))
                .sakuraAccessibleFont(size: 17, weight: .bold)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                smartTriggerCard(
                    title: L10n.tr("block.kind.phoneFreeMorning", defaultValue: "Phone-Free Morning"),
                    subtitle: viewModel.phoneFreeMorning.isEnabled ? "\(viewModel.phoneFreeMorning.blockDurationMinutes)m after wake" : "Off",
                    icon: "sunrise.fill",
                    active: viewModel.phoneFreeMorning.isEnabled,
                    tab: .morning
                )
                smartTriggerCard(
                    title: L10n.tr("block.kind.stepCount", defaultValue: "Step Count Block"),
                    subtitle: viewModel.stepCountBlock.isEnabled ? "\(viewModel.stepCountBlock.currentStepsToday)/\(viewModel.stepCountBlock.dailyStepGoal)" : "Off",
                    icon: "figure.walk",
                    active: viewModel.stepCountBlock.isEnabled,
                    tab: .steps
                )
                smartTriggerCard(
                    title: L10n.tr("block.kind.location", defaultValue: "Location Geofence"),
                    subtitle: "\(viewModel.locationBlocks.count) places",
                    icon: "location.fill",
                    active: viewModel.locationBlocks.contains(where: { $0.isEnabled }),
                    tab: .location
                )
                smartTriggerCard(
                    title: L10n.tr("block.kind.nfc", defaultValue: "NFC Tag Block"),
                    subtitle: "\(viewModel.nfcBlocks.count) tags",
                    icon: "wave.3.right.circle.fill",
                    active: viewModel.nfcBlocks.contains(where: { $0.isBlockActive }),
                    tab: .nfc
                )
            }

            Button {
                selectedSmartTriggerTab = .adultDetox
                isSmartTriggersPresented = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.title2)
                        .foregroundStyle(SakuraTheme.sakuraPink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("block.kind.adultDetox", defaultValue: "Adult Content Detox"))
                            .sakuraAccessibleFont(size: 15, weight: .bold)
                            .foregroundStyle(.primary)
                        Text("\(viewModel.adultDetox.isEnabled ? "Active" : "Inactive") • \(viewModel.adultDetox.additionalBlockedURLs.count)/\(AdultDetoxConfig.maxCustomURLs) URLs")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .sakuraGlassCard(cornerRadius: 18, tint: viewModel.adultDetox.isEnabled ? SakuraTheme.sakuraPink : nil)
            }
            .buttonStyle(.plain)
        }
    }

    private func smartTriggerCard(title: String, subtitle: String, icon: String, active: Bool, tab: SmartTriggerSubTab) -> some View {
        Button {
            selectedSmartTriggerTab = tab
            isSmartTriggersPresented = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(active ? SakuraTheme.sakuraPink : .secondary)
                    Spacer()
                    Circle()
                        .fill(active ? SakuraTheme.matchaMint : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
                Text(title)
                    .sakuraAccessibleFont(size: 14, weight: .bold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sakuraGlassCard(cornerRadius: 18, tint: active ? SakuraTheme.sakuraPink : nil)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sheets

    private var newBlockBuilderSheet: some View {
        NavigationStack {
            Form {
                Section(L10n.tr("block.builder.info", defaultValue: "Session Name & Duration (Up to 200h)")) {
                    TextField(L10n.tr("block.builder.name", defaultValue: "Session Name"), text: $manualName)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([15, 30, 60, 120, 240, 720, 1440, 12000], id: \.self) { mins in
                                let label = mins >= 60 ? "\(mins / 60)h" : "\(mins)m"
                                Button(label) {
                                    manualHours = mins / 60
                                    manualMinutes = mins % 60
                                }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(SakuraTheme.sakuraPink.opacity(0.15), in: Capsule())
                                .foregroundStyle(SakuraTheme.sakuraPink)
                            }
                        }
                    }

                    HStack {
                        Picker("Hours", selection: $manualHours) {
                            ForEach(0...BlockSession.maxManualHours, id: \.self) { h in
                                Text("\(h) h").tag(h)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 110)

                        Picker("Minutes", selection: $manualMinutes) {
                            ForEach(0..<60, id: \.self) { m in
                                Text("\(m) m").tag(m)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 110)
                    }
                }

                Section(L10n.tr("block.builder.scope_strictness", defaultValue: "Scope & Strictness")) {
                    Picker(L10n.tr("block.builder.scope", defaultValue: "Scope"), selection: $manualScope) {
                        ForEach(BlockScope.allCases) { scope in
                            Text(L10n.tr(scope.titleKey, defaultValue: scope.rawValue)).tag(scope)
                        }
                    }

                    Picker(L10n.tr("block.builder.strictness", defaultValue: "Mode"), selection: $manualStrictness) {
                        ForEach(BlockStrictness.allCases) { strictness in
                            Text(L10n.tr(strictness.titleKey, defaultValue: strictness.rawValue)).tag(strictness)
                        }
                    }
                    .pickerStyle(.segmented)

                    if manualStrictness == .strict && !storeKit.isUnlocked(.strictBlocking) {
                        Text(L10n.tr("block.strict_pro_note", defaultValue: "Strict Block requires one sec pro."))
                            .font(.caption)
                            .foregroundStyle(SakuraTheme.sakuraPink)
                    }
                }

                Section(manualScope == .blockSelected
                        ? L10n.tr("block.builder.select_apps", defaultValue: "Select Apps to Block")
                        : L10n.tr("block.builder.select_exemptions", defaultValue: "Select Exempt Apps (Allowed)")) {
                    if viewModel.targetApps.isEmpty {
                        Text(L10n.tr("block.builder.no_apps_hint", defaultValue: "Add target apps in Overview or enter domains below."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.targetApps) { app in
                            let isChosen = manualScope == .blockSelected
                                ? manualSelectedAppIDs.contains(app.id)
                                : manualExemptAppIDs.contains(app.id)
                            Button {
                                if manualScope == .blockSelected {
                                    if isChosen { manualSelectedAppIDs.remove(app.id) } else { manualSelectedAppIDs.insert(app.id) }
                                } else {
                                    if isChosen { manualExemptAppIDs.remove(app.id) } else { manualExemptAppIDs.insert(app.id) }
                                }
                            } label: {
                                HStack {
                                    Text(app.displayName).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isChosen ? SakuraTheme.sakuraPink : .secondary)
                                }
                            }
                        }
                    }

                    TextField("Blocked domains (comma-separated, e.g. reddit.com)", text: $manualDomainsText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(L10n.tr("block.start_session", defaultValue: "New Block Session"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", defaultValue: "Cancel")) { isNewBlockSheetPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("block.start_btn", defaultValue: "Start")) {
                        let totalSeconds = TimeInterval(max(60, manualHours * 3600 + manualMinutes * 60))
                        let domains = manualDomainsText
                            .split(separator: ",")
                            .map { SafariSiteRule.normalizeHost(String($0)) }
                            .filter { !$0.isEmpty }
                        viewModel.startManualBlock(
                            name: manualName,
                            durationSeconds: totalSeconds,
                            scope: manualScope,
                            strictness: manualStrictness,
                            targetAppIds: Array(manualSelectedAppIDs),
                            exemptAppIds: Array(manualExemptAppIDs),
                            blockedDomains: domains,
                            muteNotifications: viewModel.muteNotificationsOfBlockedApps
                        )
                        isNewBlockSheetPresented = false
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }

    private var recurringScheduleSheet: some View {
        NavigationStack {
            Form {
                TextField(L10n.tr("block.recurring.name", defaultValue: "Schedule Name"), text: $recurringName)
                Picker("Scope", selection: $recurringScope) {
                    ForEach(BlockScope.allCases) { scope in
                        Text(L10n.tr(scope.titleKey, defaultValue: scope.rawValue)).tag(scope)
                    }
                }
                Picker("Strictness", selection: $recurringStrictness) {
                    ForEach(BlockStrictness.allCases) { strictness in
                        Text(L10n.tr(strictness.titleKey, defaultValue: strictness.rawValue)).tag(strictness)
                    }
                }
                .pickerStyle(.segmented)

                Stepper("Start: \(String(format: "%02d:%02d", recurringStartHour, recurringStartMinute))", value: $recurringStartHour, in: 0...23)
                Stepper("End: \(String(format: "%02d:%02d", recurringEndHour, recurringEndMinute))", value: $recurringEndHour, in: 0...23)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.tr("block.recurring.weekdays", defaultValue: "Active Days")).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        ForEach(Weekday.allCases) { day in
                            let selected = recurringWeekdays.contains(day)
                            Button(L10n.tr(day.shortLocalizationKey, defaultValue: String(day.rawValue))) {
                                if selected { recurringWeekdays.remove(day) } else { recurringWeekdays.insert(day) }
                            }
                            .font(.caption.weight(.bold))
                            .padding(8)
                            .background(selected ? SakuraTheme.sakuraPink : Color.secondary.opacity(0.15), in: Circle())
                            .foregroundStyle(selected ? .white : .primary)
                            .buttonStyle(.plain)
                        }
                    }
                }

                Toggle(L10n.tr("block.recurring.shortcuts_only", defaultValue: "Never Active (Trigger via Apple Shortcuts)"), isOn: $recurringNeverActiveGroup)
                    .tint(SakuraTheme.oneSecCyan)
            }
            .navigationTitle(L10n.tr("block.add_recurring", defaultValue: "Add Recurring Block"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", defaultValue: "Cancel")) { isRecurringEditorPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.save", defaultValue: "Save")) {
                        let schedule = RecurringBlockSchedule(
                            name: recurringName.isEmpty ? "Focus Schedule" : recurringName,
                            isEnabled: true,
                            scope: recurringScope,
                            strictness: recurringStrictness,
                            defaultWindow: TimeRange(startHour: recurringStartHour, startMinute: recurringStartMinute, endHour: recurringEndHour, endMinute: recurringEndMinute),
                            weekdays: recurringWeekdays,
                            targetAppIds: viewModel.targetApps.map(\.id),
                            isNeverActiveGroupForShortcuts: recurringNeverActiveGroup,
                            muteNotifications: viewModel.muteNotificationsOfBlockedApps
                        )
                        var current = viewModel.recurringSchedules
                        current.append(schedule)
                        viewModel.saveRecurringSchedules(current)
                        isRecurringEditorPresented = false
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }

    private var blockSettingsSheet: some View {
        NavigationStack {
            Form {
                Toggle(
                    L10n.tr("block.mute_notifications", defaultValue: "Mute Notifications of Blocked Apps"),
                    isOn: Binding(
                        get: { viewModel.muteNotificationsOfBlockedApps },
                        set: { viewModel.setMuteNotificationsOfBlockedApps($0) }
                    )
                )
                .tint(SakuraTheme.sakuraPink)

                Text(L10n.tr("block.mute_notifications_desc", defaultValue: "Suppresses distracting notification banners from shielded apps while a Block Session is active."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle(L10n.tr("block.settings_title", defaultValue: "Block Settings"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) { isBlockSettingsPresented = false }
                }
            }
        }
    }

    private var smartTriggersDetailSheet: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $selectedSmartTriggerTab) {
                    ForEach(SmartTriggerSubTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                Form {
                    switch selectedSmartTriggerTab {
                    case .morning:
                        phoneFreeMorningEditor
                    case .steps:
                        stepCountEditor
                    case .location:
                        locationGeofenceEditor
                    case .nfc:
                        nfcEditor
                    case .adultDetox:
                        adultDetoxEditor
                    }
                }
            }
            .navigationTitle(selectedSmartTriggerTab.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) { isSmartTriggersPresented = false }
                }
            }
        }
    }

    @ViewBuilder
    private var phoneFreeMorningEditor: some View {
        Section {
            Toggle(L10n.tr("block.morning.enable", defaultValue: "Enable Phone-Free Morning"), isOn: Binding(
                get: { viewModel.phoneFreeMorning.isEnabled },
                set: { var c = viewModel.phoneFreeMorning; c.isEnabled = $0; viewModel.savePhoneFreeMorning(c) }
            ))
            .tint(SakuraTheme.sakuraPink)

            Toggle(L10n.tr("block.morning.ignore_power_naps", defaultValue: "Ignore Power Naps (<3h)"), isOn: Binding(
                get: { viewModel.phoneFreeMorning.ignorePowerNaps },
                set: { var c = viewModel.phoneFreeMorning; c.ignorePowerNaps = $0; viewModel.savePhoneFreeMorning(c) }
            ))

            Stepper("Block Duration: \(viewModel.phoneFreeMorning.blockDurationMinutes) min", value: Binding(
                get: { viewModel.phoneFreeMorning.blockDurationMinutes },
                set: { var c = viewModel.phoneFreeMorning; c.blockDurationMinutes = $0; viewModel.savePhoneFreeMorning(c) }
            ), in: 10...240, step: 5)

            Toggle(L10n.tr("block.morning.journal_prompt", defaultValue: "Prompt Morning Journal on Unlock"), isOn: Binding(
                get: { viewModel.phoneFreeMorning.promptMorningJournalOnUnlock },
                set: { var c = viewModel.phoneFreeMorning; c.promptMorningJournalOnUnlock = $0; viewModel.savePhoneFreeMorning(c) }
            ))
        } footer: {
            Text(L10n.tr("block.morning.desc", defaultValue: "Uses Apple HealthKit Sleep Analysis to automatically shield distracting apps as soon as you wake up."))
        }
    }

    @ViewBuilder
    private var stepCountEditor: some View {
        Section {
            Toggle(L10n.tr("block.steps.enable", defaultValue: "Enable Step Count Goal Block"), isOn: Binding(
                get: { viewModel.stepCountBlock.isEnabled },
                set: { var c = viewModel.stepCountBlock; c.isEnabled = $0; viewModel.saveStepCountBlock(c) }
            ))
            .tint(SakuraTheme.sakuraPink)

            Stepper("Daily Goal: \(viewModel.stepCountBlock.dailyStepGoal) steps", value: Binding(
                get: { viewModel.stepCountBlock.dailyStepGoal },
                set: { var c = viewModel.stepCountBlock; c.dailyStepGoal = $0; viewModel.saveStepCountBlock(c) }
            ), in: 500...30000, step: 500)

            ProgressView(
                value: Double(min(viewModel.stepCountBlock.currentStepsToday, viewModel.stepCountBlock.dailyStepGoal)),
                total: Double(max(1, viewModel.stepCountBlock.dailyStepGoal))
            )
            .tint(SakuraTheme.matchaMint)

            Text("\(viewModel.stepCountBlock.currentStepsToday) / \(viewModel.stepCountBlock.dailyStepGoal) steps today")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var locationGeofenceEditor: some View {
        Section(L10n.tr("block.location.add", defaultValue: "Add Location Geofence")) {
            TextField("Location Name (e.g. Office, Library)", text: $newLocationName)
            TextField("Latitude", text: $newLocationLat).keyboardType(.decimalPad)
            TextField("Longitude", text: $newLocationLon).keyboardType(.decimalPad)
            Stepper("Radius: \(Int(newLocationRadius))m", value: $newLocationRadius, in: 50...2000, step: 50)
            Picker("Trigger Mode", selection: $newLocationMode) {
                ForEach(LocationTriggerMode.allCases) { mode in
                    Text(L10n.tr(mode.titleKey, defaultValue: mode.rawValue)).tag(mode)
                }
            }
            Button(L10n.tr("common.add", defaultValue: "Add Location")) {
                let loc = LocationBlockConfig(
                    name: newLocationName.isEmpty ? "Focus Zone" : newLocationName,
                    latitude: Double(newLocationLat) ?? 10.7769,
                    longitude: Double(newLocationLon) ?? 106.7009,
                    radiusMeters: newLocationRadius,
                    triggerMode: newLocationMode
                )
                var list = viewModel.locationBlocks
                list.append(loc)
                viewModel.saveLocationBlocks(list)
                newLocationName = ""
            }
        }

        Section(L10n.tr("block.location.saved", defaultValue: "Saved Geofences")) {
            ForEach(viewModel.locationBlocks) { loc in
                HStack {
                    VStack(alignment: .leading) {
                        Text(loc.name).fontWeight(.semibold)
                        Text("\(Int(loc.radiusMeters))m • \(L10n.tr(loc.triggerMode.titleKey, defaultValue: loc.triggerMode.rawValue))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { loc.isEnabled },
                        set: { enabled in
                            var list = viewModel.locationBlocks
                            if let idx = list.firstIndex(where: { $0.id == loc.id }) {
                                list[idx].isEnabled = enabled
                                viewModel.saveLocationBlocks(list)
                            }
                        }
                    ))
                    .labelsHidden()
                }
            }
        }
    }

    @ViewBuilder
    private var nfcEditor: some View {
        Section(L10n.tr("block.nfc.pair", defaultValue: "Pair Physical NFC Tag")) {
            TextField("Tag Name (e.g. Desk Tag)", text: $newNFCTagName)
            Picker("Action Mode", selection: $newNFCMode) {
                ForEach(NFCActionMode.allCases) { mode in
                    Text(L10n.tr(mode.titleKey, defaultValue: mode.rawValue)).tag(mode)
                }
            }
            Button(L10n.tr("block.nfc.scan_pair", defaultValue: "Scan & Pair NFC Tag")) {
                let tagName = newNFCTagName.isEmpty ? "Sakura NFC Tag" : newNFCTagName
                Task {
                    let outcome = await AppServicesContainer.shared.nfc.beginScan(
                        purpose: .registerNewTag(name: tagName, actionMode: newNFCMode, strictness: .strict)
                    )
                    if case .failed = outcome {
                        let fallbackTag = NFCBlockConfig(
                            tagName: tagName,
                            tagUIDHex: String(UUID().uuidString.prefix(8)),
                            actionMode: newNFCMode
                        )
                        var list = viewModel.nfcBlocks
                        list.append(fallbackTag)
                        viewModel.saveNFCBlocks(list)
                    } else {
                        viewModel.reloadAllState()
                        AppServicesContainer.shared.refreshAllBlockingAndSchedules()
                    }
                    newNFCTagName = ""
                }
            }
        }

        Section(L10n.tr("block.nfc.saved", defaultValue: "Paired Tags")) {
            ForEach(viewModel.nfcBlocks) { tag in
                HStack {
                    VStack(alignment: .leading) {
                        Text(tag.tagName).fontWeight(.semibold)
                        Text("UID: \(tag.tagUIDHex) • \(L10n.tr(tag.actionMode.titleKey, defaultValue: tag.actionMode.rawValue))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(tag.isBlockActive ? "Unlock" : "Lock") {
                        var list = viewModel.nfcBlocks
                        if let idx = list.firstIndex(where: { $0.id == tag.id }) {
                            list[idx].isBlockActive.toggle()
                            list[idx].lastScannedAt = Date()
                            viewModel.saveNFCBlocks(list)
                        }
                    }
                    .font(.caption.weight(.bold))
                }
            }
        }
    }

    @ViewBuilder
    private var adultDetoxEditor: some View {
        let locked = viewModel.adultDetox.isLocked()
        Section {
            Toggle(L10n.tr("block.detox.enable", defaultValue: "Enable System Adult Content Filter"), isOn: Binding(
                get: { viewModel.adultDetox.isEnabled },
                set: { newValue in
                    guard !locked else { return }
                    var c = viewModel.adultDetox
                    c.isEnabled = newValue
                    if newValue, let secs = c.lockDuration.durationSeconds {
                        c.lockedUntil = Date().addingTimeInterval(secs)
                    }
                    viewModel.saveAdultDetox(c)
                }
            ))
            .disabled(locked)
            .tint(SakuraTheme.sakuraPink)

            Picker(L10n.tr("block.detox.lock_duration", defaultValue: "Lock Settings For"), selection: Binding(
                get: { viewModel.adultDetox.lockDuration },
                set: { newValue in
                    guard !locked else { return }
                    var c = viewModel.adultDetox
                    c.lockDuration = newValue
                    c.lockedUntil = newValue.durationSeconds.map { Date().addingTimeInterval($0) }
                    viewModel.saveAdultDetox(c)
                }
            )) {
                ForEach(AdultDetoxLockDuration.allCases) { dur in
                    Text(L10n.tr(dur.titleKey, defaultValue: dur.rawValue)).tag(dur)
                }
            }
            .disabled(locked)

            if viewModel.adultDetox.isEnabled && !locked {
                Toggle(L10n.tr("block.detox.temp_pause", defaultValue: "Temporary Pause (15 min)"), isOn: Binding(
                    get: { viewModel.adultDetox.isTemporarilyPaused },
                    set: { paused in
                        var c = viewModel.adultDetox
                        c.isTemporarilyPaused = paused
                        c.pausedUntil = paused ? Date().addingTimeInterval(900) : nil
                        viewModel.saveAdultDetox(c)
                    }
                ))
            }
        } footer: {
            Text(L10n.tr("block.detox.footer", defaultValue: "Applies system-wide Screen Time web filter across Safari, Chrome, Firefox, and in-app WebViews."))
        }

        Section(L10n.tr("block.detox.custom_urls", defaultValue: "Custom Blocked URLs (%lld/%lld)", viewModel.adultDetox.additionalBlockedURLs.count, AdultDetoxConfig.maxCustomURLs)) {
            HStack {
                TextField("example.com", text: $newDetoxURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(L10n.tr("block.detox.add_url", defaultValue: "Add URL")) {
                    let normalized = SafariSiteRule.normalizeHost(newDetoxURL)
                    guard !normalized.isEmpty, viewModel.adultDetox.additionalBlockedURLs.count < AdultDetoxConfig.maxCustomURLs else { return }
                    var c = viewModel.adultDetox
                    if !c.additionalBlockedURLs.contains(normalized) {
                        c.additionalBlockedURLs.append(normalized)
                        viewModel.saveAdultDetox(c)
                    }
                    newDetoxURL = ""
                }
                .disabled(viewModel.adultDetox.additionalBlockedURLs.count >= AdultDetoxConfig.maxCustomURLs || newDetoxURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ForEach(viewModel.adultDetox.additionalBlockedURLs, id: \.self) { url in
                HStack {
                    Text(url)
                    Spacer()
                    if !locked {
                        Button(role: .destructive) {
                            var c = viewModel.adultDetox
                            c.additionalBlockedURLs.removeAll { $0 == url }
                            viewModel.saveAdultDetox(c)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }

    private func sessionDetailSheet(_ session: BlockSession) -> some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Name", value: session.name)
                    LabeledContent("Strictness", value: session.isStrict ? "Strict" : "Soft")
                    LabeledContent("Scope", value: L10n.tr(session.scope.titleKey, defaultValue: session.scope.rawValue))
                    LabeledContent("Time Left", value: SakuraTheme.formatDuration(session.remainingSeconds()))
                }
                if !session.targetAppIds.isEmpty {
                    Section("Target Apps") {
                        ForEach(session.targetAppIds, id: \.self) { appId in
                            Text(viewModel.targetApps.first(where: { $0.id == appId })?.displayName ?? appId)
                        }
                    }
                }
            }
            .navigationTitle(session.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) { inspectedSession = nil }
                }
            }
        }
    }

    private func prepareNewManualBlock() {
        if manualSelectedAppIDs.isEmpty {
            manualSelectedAppIDs = Set(viewModel.targetApps.map(\.id))
        }
    }
}
