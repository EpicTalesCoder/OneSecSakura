import AppIntents
import Foundation
import SharedKit
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry & Provider

public struct OneSecWidgetEntry: TimelineEntry {
    public let date: Date
    public let stats: StatsSummary
    public let activeBlock: BlockSession?
    public let phoneFreeMorningUntil: Date?
    public let configuredAppCount: Int

    public static var placeholder: OneSecWidgetEntry {
        OneSecWidgetEntry(
            date: Date(),
            stats: StatsSummary(
                totalOpenAttempts: 24,
                totalPrevented: 18,
                totalContinued: 6,
                estimatedTimeSavedSeconds: 3240,
                currentStreakDays: 7,
                longestStreakDays: 14,
                last24HoursAttempts: 5,
                last24HoursTimeSpentSeconds: 900
            ),
            activeBlock: nil,
            phoneFreeMorningUntil: nil,
            configuredAppCount: 3
        )
    }
}

public struct OneSecTimelineProvider: TimelineProvider {
    private let repository = AppGroupRepository.shared

    public init() {}

    public func placeholder(in context: Context) -> OneSecWidgetEntry {
        .placeholder
    }

    public func getSnapshot(in context: Context, completion: @escaping (OneSecWidgetEntry) -> Void) {
        completion(loadEntry(at: Date()))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<OneSecWidgetEntry>) -> Void) {
        let now = Date()
        let entry = loadEntry(at: now)
        let nextRefresh: Date
        if let endsAt = entry.activeBlock?.endsAt, endsAt > now {
            nextRefresh = min(endsAt, now.addingTimeInterval(300))
        } else {
            nextRefresh = now.addingTimeInterval(900)
        }
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry(at date: Date) -> OneSecWidgetEntry {
        let stats = repository.statsSummary(at: date)
        let activeBlock = repository.activeBlockSessions(at: date).first
            ?? repository.allBlockSessions().first { $0.status == .paused }
        let morning = repository.phoneFreeMorningConfig
        let morningUntil = morning.isBlockingActive(at: date) ? morning.activeUntil : nil
        return OneSecWidgetEntry(
            date: date,
            stats: stats,
            activeBlock: activeBlock,
            phoneFreeMorningUntil: morningUntil,
            configuredAppCount: repository.configuredAppCount
        )
    }
}

// MARK: - 1. Prevented Opens & Time Saved Widget (Home + Lock Screen)

public struct PreventedOpensWidget: Widget {
    public let kind = "OneSecPreventedOpensWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OneSecTimelineProvider()) { entry in
            PreventedOpensWidgetView(entry: entry)
        }
        .configurationDisplayName("Prevented Opens × Sakura")
        .description("Track prevented app opens, time saved, and mindful streak.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        if #available(iOS 16.0, *) {
            return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        }
        return [.systemSmall, .systemMedium]
    }
}

private struct PreventedOpensWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OneSecWidgetEntry

    private let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)
    private let oneSecCyan = Color(red: 0.322, green: 0.839, blue: 0.922)

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    Gauge(value: entry.stats.preventionRate) {
                        Image(systemName: "cat.fill")
                    } currentValueLabel: {
                        Text("\(entry.stats.totalPrevented)")
                            .font(.caption.bold())
                    }
                    .gaugeStyle(.accessoryCircular)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("one sec × Sakura", systemImage: "leaf.fill")
                        .font(.caption2.bold())
                    Text("\(entry.stats.totalPrevented) prevented")
                        .font(.headline)
                    Text("\(formattedTime(entry.stats.estimatedTimeSavedSeconds)) saved • 🔥 \(entry.stats.currentStreakDays)d")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            case .accessoryInline:
                Label(
                    "\(entry.stats.totalPrevented) prevented • \(formattedTime(entry.stats.estimatedTimeSavedSeconds))",
                    systemImage: "sparkles"
                )
            case .systemMedium:
                mediumView
            default:
                smallView
            }
        }
        .containerBackgroundIfAvailable(
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.10, blue: 0.18),
                    Color(red: 0.16, green: 0.14, blue: 0.24)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image("SakuraCatFocus")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                Spacer()
                Text("🔥 \(entry.stats.currentStreakDays)d")
                    .font(.caption2.bold())
                    .foregroundStyle(sakuraPink)
            }
            Spacer()
            Text("\(entry.stats.totalPrevented)")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(oneSecCyan)
            Text(L10n.tr("stats.prevented_attempts", defaultValue: "Prevented opens"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
            Text("\(formattedTime(entry.stats.estimatedTimeSavedSeconds)) saved")
                .font(.caption2)
                .foregroundStyle(sakuraPink)
        }
        .padding(12)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image("SakuraCatFocus")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text("one sec × Sakura")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                Text("\(entry.stats.totalPrevented)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(oneSecCyan)
                Text(L10n.tr("stats.prevented_attempts", defaultValue: "Prevented opens"))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.78))
            }

            Divider().overlay(.white.opacity(0.15))

            VStack(alignment: .leading, spacing: 8) {
                metricRow(icon: "clock.badge.checkmark", title: "Time Saved", value: formattedTime(entry.stats.estimatedTimeSavedSeconds), tint: sakuraPink)
                metricRow(icon: "flame.fill", title: "Streak", value: "\(entry.stats.currentStreakDays) days", tint: .orange)
                metricRow(icon: "chart.line.uptrend.xyaxis", title: "24h Opens", value: "\(entry.stats.last24HoursAttempts)×", tint: oneSecCyan)
            }
        }
        .padding(14)
    }

    private func metricRow(icon: String, title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
            Text(value)
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    private func formattedTime(_ seconds: TimeInterval) -> String {
        let mins = max(0, Int(seconds) / 60)
        let hours = mins / 60
        let rem = mins % 60
        return hours > 0 ? "\(hours)h \(rem)m" : "\(mins)m"
    }
}

// MARK: - 2. Active Block Status Widget (Home + Lock Screen)

public struct ActiveBlockStatusWidget: Widget {
    public let kind = "OneSecActiveBlockStatusWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: OneSecTimelineProvider()) { entry in
            ActiveBlockStatusWidgetView(entry: entry)
        }
        .configurationDisplayName("Active Focus Block")
        .description("Live status and remaining time for your current Sakura Focus Block.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        if #available(iOS 16.0, *) {
            return [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline]
        }
        return [.systemSmall, .systemMedium]
    }
}

private struct ActiveBlockStatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OneSecWidgetEntry

    private let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)
    private let oneSecCyan = Color(red: 0.322, green: 0.839, blue: 0.922)

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    if let block = entry.activeBlock, let endsAt = block.endsAt {
                        Label(block.name, systemImage: block.isStrict ? "lock.fill" : "shield.fill")
                            .font(.caption2.bold())
                        Text(endsAt, style: .timer)
                            .font(.headline.monospacedDigit())
                        Text(block.isStrict ? "Strict Block" : "Flexible Block")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Label("Sakura Focus", systemImage: "shield.slash")
                            .font(.caption2.bold())
                        Text("No active block")
                            .font(.caption)
                    }
                }
            case .accessoryInline:
                if let block = entry.activeBlock {
                    Label("\(block.name) active", systemImage: "lock.shield.fill")
                } else {
                    Label("Sakura Focus ready", systemImage: "cat.fill")
                }
            default:
                homeScreenView
            }
        }
        .widgetURL(entry.activeBlock.flatMap { DeepLinkRoute.showBlockSession(id: $0.id).url() })
        .containerBackgroundIfAvailable(
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.10, blue: 0.19),
                    Color(red: 0.09, green: 0.14, blue: 0.21)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var homeScreenView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: entry.activeBlock != nil ? "lock.shield.fill" : "sparkles")
                    .foregroundStyle(entry.activeBlock != nil ? sakuraPink : oneSecCyan)
                Text(entry.activeBlock != nil ? "Block Active" : "Sakura Focus")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                if let block = entry.activeBlock, block.isStrict {
                    Text("STRICT")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(sakuraPink.opacity(0.25), in: Capsule())
                        .foregroundStyle(sakuraPink)
                }
            }

            Spacer()

            if let block = entry.activeBlock {
                Text(block.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if block.status == .paused {
                    Text("Paused")
                        .font(.subheadline.bold())
                        .foregroundStyle(sakuraPink)
                } else if let endsAt = block.endsAt {
                    Text(endsAt, style: .timer)
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(oneSecCyan)
                }
            } else if let morningUntil = entry.phoneFreeMorningUntil {
                Text("Phone-Free Morning")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(morningUntil, style: .timer)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(sakuraPink)
            } else {
                Text("All clear")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("\(entry.configuredAppCount) apps guarded by Mèo Sakura")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(14)
    }
}

// MARK: - 3. iOS 18 Control Center ControlWidget

#if compiler(>=6.0)
@available(iOS 18.0, *)
public struct ControlCenterToggleBlockIntent: SetValueIntent {
    public static var title: LocalizedStringResource = "Toggle Sakura Focus Block"

    @Parameter(title: "Block Active")
    public var value: Bool

    public init() {}

    public func perform() async throws -> some IntentResult {
        let repo = AppGroupRepository.shared
        if value {
            let existing = repo.activeBlockSessions()
            if existing.isEmpty {
                let quickSession = BlockSession(
                    name: "Control Center Focus",
                    kind: .manual,
                    scope: .blockSelected,
                    strictness: .soft,
                    status: .active,
                    durationSeconds: 30 * 60,
                    targetAppIds: repo.targetAppConfigs().filter(\.isEnabled).map(\.id)
                )
                repo.saveBlockSession(quickSession)
            }
        } else {
            for session in repo.activeBlockSessions() where !session.isStrict {
                repo.endBlockSession(id: session.id)
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

@available(iOS 18.0, *)
public struct ControlCenterBlockValueProvider: ControlValueProvider {
    public init() {}

    public var previewValue: Bool { false }

    public func currentValue() async throws -> Bool {
        !AppGroupRepository.shared.activeBlockSessions().isEmpty
    }
}

@available(iOS 18.0, *)
public struct ToggleBlockControlWidget: ControlWidget {
    public static let kind = "wtf.onesecsakura.control.toggleblock"

    public init() {}

    public var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: Self.kind,
            provider: ControlCenterBlockValueProvider()
        ) { isBlocking in
            ControlWidgetToggle(
                "Sakura Focus Block",
                isOn: isBlocking,
                action: ControlCenterToggleBlockIntent()
            ) { isOn in
                Label(
                    isOn ? "Blocking Active" : "Focus Block Off",
                    systemImage: isOn ? "lock.shield.fill" : "lock.open.fill"
                )
            }
        }
        .displayName("Sakura Focus Block")
        .description("Quickly toggle a 30-minute Sakura Focus Block from Control Center.")
    }
}
#endif

// MARK: - WidgetBundle Entry Point

@main
public struct OneSecWidgetBundle: WidgetBundle {
    public init() {}

    @WidgetBundleBuilder
    public var body: some Widget {
        PreventedOpensWidget()
        ActiveBlockStatusWidget()
        if #available(iOS 16.2, *) {
            OneSecLiveActivityWidget()
        }
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            ToggleBlockControlWidget()
        }
        #endif
    }
}

// MARK: - iOS 17+ Container Background Compatibility Helper

private extension View {
    @ViewBuilder
    func containerBackgroundIfAvailable<Background: ShapeStyle>(_ style: Background) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(style, for: .widget)
        } else {
            self.background(style)
        }
    }
}
