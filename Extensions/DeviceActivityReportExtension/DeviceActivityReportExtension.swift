import DeviceActivity
import Foundation
import SharedKit
import SwiftUI

// MARK: - DeviceActivityReport Contexts & Models

@available(iOS 16.0, *)
public extension DeviceActivityReport.Context {
    static let totalActivity = Self("Total Activity")
    static let categoryBreakdown = Self("Category Breakdown")
}

public struct AppActivityUsageItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let categoryName: String
    public let durationSeconds: TimeInterval
    public let pickups: Int
    public let notifications: Int
}

public struct ActivityReportSnapshot: Sendable {
    public let totalDurationSeconds: TimeInterval
    public let topApps: [AppActivityUsageItem]
    public let categoryTotals: [(category: String, durationSeconds: TimeInterval)]
    public let preventedOpenAttempts: Int
    public let estimatedSavedSeconds: TimeInterval
}

// MARK: - Extension Entry Point

@available(iOS 16.0, *)
@main
public struct OneSecDeviceActivityReportExtension: DeviceActivityReportExtension {
    public init() {}

    public var body: some DeviceActivityReportScene {
        TotalActivityReport { snapshot in
            TotalActivityReportView(snapshot: snapshot)
        }
    }
}

// MARK: - Report Scene

@available(iOS 16.0, *)
public struct TotalActivityReport: DeviceActivityReportScene {
    public let context: DeviceActivityReport.Context = .totalActivity
    public let content: (ActivityReportSnapshot) -> TotalActivityReportView

    public init(content: @escaping (ActivityReportSnapshot) -> TotalActivityReportView) {
        self.content = content
    }

    public func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> ActivityReportSnapshot {
        var totalDuration: TimeInterval = 0
        var appMap: [String: AppActivityUsageItem] = [:]
        var categoryMap: [String: TimeInterval] = [:]

        for await activityData in data {
            for await segment in activityData.activitySegments {
                totalDuration += segment.totalActivityDuration
                for await categoryActivity in segment.categories {
                    let catName = categoryActivity.category.localizedDisplayName ?? "Other"
                    categoryMap[catName, default: 0] += categoryActivity.totalActivityDuration

                    for await appActivity in categoryActivity.applications {
                        let name = appActivity.application.localizedDisplayName ?? "App"
                        let key = appActivity.application.bundleIdentifier ?? name
                        let existing = appMap[key]
                        appMap[key] = AppActivityUsageItem(
                            id: key,
                            displayName: name,
                            categoryName: catName,
                            durationSeconds: (existing?.durationSeconds ?? 0) + appActivity.totalActivityDuration,
                            pickups: (existing?.pickups ?? 0) + appActivity.numberOfPickups,
                            notifications: (existing?.notifications ?? 0) + appActivity.numberOfNotifications
                        )
                    }
                }
            }
        }

        let sortedApps = appMap.values.sorted { $0.durationSeconds > $1.durationSeconds }
        let sortedCategories = categoryMap
            .map { (category: $0.key, durationSeconds: $0.value) }
            .sorted { $0.durationSeconds > $1.durationSeconds }
        let stats = AppGroupRepository.shared.statsSummary()

        return ActivityReportSnapshot(
            totalDurationSeconds: totalDuration,
            topApps: Array(sortedApps.prefix(15)),
            categoryTotals: sortedCategories,
            preventedOpenAttempts: stats.totalPrevented,
            estimatedSavedSeconds: stats.estimatedTimeSavedSeconds
        )
    }
}

// MARK: - SwiftUI Report View

@available(iOS 16.0, *)
public struct TotalActivityReportView: View {
    public let snapshot: ActivityReportSnapshot

    private let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)
    private let oneSecCyan = Color(red: 0.322, green: 0.839, blue: 0.922)

    public init(snapshot: ActivityReportSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerSummaryCard
                categoryBreakdownSection
                appBreakdownSection
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
    }

    private var headerSummaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Screen Time × one sec", systemImage: "hourglass.circle.fill")
                    .font(.headline)
                    .foregroundStyle(sakuraPink)
                Spacer()
                Text(formatDuration(snapshot.totalDurationSeconds))
                    .font(.title3.bold())
                    .monospacedDigit()
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(snapshot.preventedOpenAttempts)")
                        .font(.title2.bold())
                        .foregroundStyle(oneSecCyan)
                    Text(L10n.tr("stats.prevented_attempts", defaultValue: "Prevented opens"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(formatDuration(snapshot.estimatedSavedSeconds))
                        .font(.title2.bold())
                        .foregroundStyle(sakuraPink)
                    Text(L10n.tr("stats.time_saved", defaultValue: "Estimated time saved"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var categoryBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Categories")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            ForEach(snapshot.categoryTotals.prefix(6), id: \.category) { entry in
                HStack {
                    Text(entry.category)
                        .font(.subheadline)
                    Spacer()
                    Text(formatDuration(entry.durationSeconds))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(
                    value: snapshot.totalDurationSeconds > 0
                        ? min(1, entry.durationSeconds / snapshot.totalDurationSeconds)
                        : 0
                )
                .tint(sakuraPink)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var appBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Apps")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            if snapshot.topApps.isEmpty {
                Text("No Screen Time activity recorded yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(snapshot.topApps) { app in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.displayName)
                                .font(.subheadline.weight(.medium))
                            Text("\(app.categoryName) • \(app.pickups) pickups")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(formatDuration(app.durationSeconds))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(oneSecCyan)
                    }
                    Divider()
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int(seconds) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}
