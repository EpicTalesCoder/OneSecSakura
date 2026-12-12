import Charts
import SharedKit
import SwiftUI

public struct StatsView: View {
    @ObservedObject var viewModel: AppStateViewModel

    @State private var chartWindowDays: Int = 7
    @State private var isYearInReviewPresented: Bool = false
    @State private var selectedStudyID: String?

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    private var summary: StatsSummary {
        viewModel.statsSummary
    }

    private var filteredMetrics: [DailyAttemptMetric] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -chartWindowDays, to: Date()) ?? Date()
        return viewModel.dailyMetrics.filter { $0.date >= cutoff }
    }

    private var aggregatedByDay: [(date: Date, prevented: Int, continued: Int, savedMinutes: Double)] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredMetrics) { calendar.startOfDay(for: $0.date) }
        return (0..<chartWindowDays).reversed().compactMap { offset -> (Date, Int, Int, Double)? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: Date())) else {
                return nil
            }
            let items = grouped[day] ?? []
            let prevented = items.reduce(0) { $0 + $1.preventedCount }
            let continued = items.reduce(0) { $0 + $1.continuedCount }
            let savedMins = items.reduce(0.0) { $0 + $1.estimatedTimeSavedSeconds } / 60.0
            return (day, prevented, continued, savedMins)
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    heroStatsGrid

                    last24hBreakdownCard

                    dailyAttemptsChartCard

                    streakAndIntentionCard

                    yearInReviewBanner

                    researchStudiesCard
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
            .navigationTitle(L10n.Tabs.stats)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isYearInReviewPresented = true
                    } label: {
                        Label(L10n.tr("stats.year_in_review", defaultValue: "Year in Review"), systemImage: "photo.stack.fill")
                    }
                    .tint(SakuraTheme.sakuraPink)
                }
            }
            .sheet(isPresented: $isYearInReviewPresented) {
                yearInReviewModal
            }
        }
    }

    private var heroStatsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            heroCard(
                title: L10n.tr("stats.prevented_attempts", defaultValue: "Prevented Opens"),
                value: "\(summary.totalPrevented)",
                subtitle: "\(summary.totalOpenAttempts) total attempts",
                icon: "hand.raised.fill",
                tint: SakuraTheme.sakuraPink
            )

            heroCard(
                title: L10n.tr("stats.time_saved", defaultValue: "Time Saved"),
                value: SakuraTheme.formatHoursMinutes(summary.estimatedTimeSavedSeconds),
                subtitle: String(format: "%.0f%% %@", summary.preventionRate * 100, L10n.tr("stats.prevention_rate", defaultValue: "prevented")),
                icon: "clock.badge.checkmark.fill",
                tint: SakuraTheme.matchaMint
            )
        }
    }

    private func heroCard(title: String, value: String, subtitle: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Spacer()
            }
            Text(value)
                .sakuraAccessibleFont(size: 26, weight: .bold)
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            Text(title)
                .sakuraAccessibleFont(size: 13, weight: .semibold)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sakuraGlassCard(cornerRadius: 20, tint: tint)
    }

    private var last24hBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("stats.last_24h", defaultValue: "Last 24 Hours"), systemImage: "gauge.with.dots.needle.33percent")
                    .sakuraAccessibleFont(size: 16, weight: .bold)
                Spacer()
                Text("\(summary.last24HoursAttempts) attempts • \(SakuraTheme.formatHoursMinutes(summary.last24HoursTimeSpentSeconds))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if viewModel.targetApps.isEmpty {
                Text(L10n.tr("stats.no_apps", defaultValue: "Add target apps in Overview to track per-app attempts & time saved."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.targetApps) { app in
                    let count = viewModel.attemptsLast24h(for: app.id)
                    let spent = viewModel.timeSpentLast24h(for: app.id)
                    HStack {
                        Text(app.displayName)
                            .sakuraAccessibleFont(size: 14, weight: .medium)
                        Spacer()
                        Text("\(count)x")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(SakuraTheme.sakuraPink.opacity(0.15), in: Capsule())
                            .foregroundStyle(SakuraTheme.sakuraPink)
                        Text(SakuraTheme.formatHoursMinutes(spent))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 58, alignment: .trailing)
                    }
                }
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private var dailyAttemptsChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.tr("stats.daily_chart_title", defaultValue: "Daily Mindful Pauses"))
                    .sakuraAccessibleFont(size: 16, weight: .bold)
                Spacer()
                Picker("", selection: $chartWindowDays) {
                    Text("7D").tag(7)
                    Text("14D").tag(14)
                    Text("30D").tag(30)
                }
                .pickerStyle(.segmented)
                .frame(width: 145)
            }

            Chart {
                ForEach(aggregatedByDay, id: \.date) { day in
                    BarMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Prevented", day.prevented)
                    )
                    .foregroundStyle(SakuraTheme.sakuraPink.gradient)
                    .cornerRadius(4)

                    BarMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Continued", day.continued)
                    )
                    .foregroundStyle(SakuraTheme.oneSecCyan.opacity(0.65).gradient)
                    .cornerRadius(4)
                }
            }
            .frame(height: 185)
            .chartXAxis {
                AxisMarks(values: .stride(by: chartWindowDays > 14 ? .day : .day, count: chartWindowDays > 14 ? 5 : 1)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }

            HStack(spacing: 16) {
                Label(L10n.tr("stats.legend.prevented", defaultValue: "Prevented"), systemImage: "square.fill")
                    .font(.caption)
                    .foregroundStyle(SakuraTheme.sakuraPink)
                Label(L10n.tr("stats.legend.continued", defaultValue: "Continued"), systemImage: "square.fill")
                    .font(.caption)
                    .foregroundStyle(SakuraTheme.oneSecCyan)
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private var streakAndIntentionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.tr("stats.current_streak", defaultValue: "Mindful Streak & Intentions"), systemImage: "flame.fill")
                    .sakuraAccessibleFont(size: 16, weight: .bold)
                    .foregroundStyle(SakuraTheme.warmAmber)
                Spacer()
                Text("\(summary.currentStreakDays)d (Best: \(summary.longestStreakDays)d)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            if viewModel.intentions.isEmpty {
                Text(L10n.tr("stats.no_intentions", defaultValue: "Enable Intention Tracking in App Settings to see why you open apps and how they affect your mood."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.intentions.prefix(5)) { entry in
                    HStack(spacing: 10) {
                        Text(entry.emoji)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.intentionText)
                                .sakuraAccessibleFont(size: 14, weight: .semibold)
                            Text("\(entry.originatingAppName ?? entry.originatingAppId) • \(entry.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let before = entry.moodBefore, let after = entry.moodAfter {
                            Text("\(before.defaultEmoji) → \(after.defaultEmoji)")
                                .font(.caption)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private var yearInReviewBanner: some View {
        Button {
            isYearInReviewPresented = true
        } label: {
            HStack(spacing: 14) {
                AppIconArtworkView(option: .sakuraCatFocus, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.tr("stats.year_in_review", defaultValue: "Year in Review Polaroids"))
                        .sakuraAccessibleFont(size: 16, weight: .bold)
                        .foregroundStyle(.primary)
                    Text(L10n.tr("stats.year_in_review_sub", defaultValue: "Swipe your Sakura Cat Focus highlights, hours reclaimed & top intentions."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(SakuraTheme.sakuraPink)
            }
            .padding(14)
            .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.sakuraPink)
        }
        .buttonStyle(.plain)
    }

    private var researchStudiesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.tr("stats.research_title", defaultValue: "Science & Research Studies"), systemImage: "atom")
                .sakuraAccessibleFont(size: 16, weight: .bold)
                .foregroundStyle(SakuraTheme.oneSecCyan)

            Text(L10n.tr("stats.research_desc", defaultValue: "Join peer-reviewed studies (Stanford, NHS, University of Barcelona) by sharing anonymized confrontation metrics."))
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle(L10n.tr("overview.join_study", defaultValue: "Opt In to Academic Research"), isOn: Binding(
                get: { viewModel.studyChallengeOptedIn },
                set: { viewModel.setStudyChallengeOptIn($0) }
            ))
            .tint(SakuraTheme.oneSecCyan)
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20, tint: SakuraTheme.oneSecCyan)
    }

    private var yearInReviewModal: some View {
        NavigationStack {
            TabView {
                polaroidCard(
                    title: "2026 Mindful Reclaim",
                    metric: SakuraTheme.formatHoursMinutes(summary.estimatedTimeSavedSeconds),
                    caption: "\(summary.totalPrevented) unconscious opens transformed into real-world moments.",
                    emoji: "🌸"
                )
                polaroidCard(
                    title: "Longest Focus Streak",
                    metric: "\(max(1, summary.longestStreakDays)) Days",
                    caption: "Mèo Sakura cheered you on every morning without doomscrolling.",
                    emoji: "🐱"
                )
                polaroidCard(
                    title: "Top Mindful Intention",
                    metric: viewModel.intentions.first.map { "\($0.emoji) \($0.intentionText)" } ?? "💬 Connect Mindfully",
                    caption: "Conscious awareness beats autopilot every single time.",
                    emoji: "✨"
                )
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .navigationTitle(L10n.tr("stats.year_in_review", defaultValue: "Year in Review"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) { isYearInReviewPresented = false }
                }
            }
        }
    }

    private func polaroidCard(title: String, metric: String, caption: String, emoji: String) -> some View {
        VStack(spacing: 18) {
            Text(emoji)
                .font(.system(size: 56))
            Text(title)
                .sakuraAccessibleFont(size: 18, weight: .bold)
                .foregroundStyle(.secondary)
            Text(metric)
                .sakuraAccessibleFont(size: 32, weight: .bold)
                .multilineTextAlignment(.center)
                .foregroundStyle(SakuraTheme.sakuraPink)
            Text(caption)
                .sakuraAccessibleFont(size: 14)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: 380)
        .sakuraGlassCard(cornerRadius: 28, tint: SakuraTheme.sakuraPink)
        .padding(24)
    }
}
