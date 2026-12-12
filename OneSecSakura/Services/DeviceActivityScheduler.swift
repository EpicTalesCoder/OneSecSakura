import Combine
import Foundation
import SharedKit

#if canImport(DeviceActivity)
import DeviceActivity
#endif
#if canImport(FamilyControls)
import FamilyControls
#endif

// MARK: - ScheduledActivityRecord

public struct ScheduledActivityRecord: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case delayedIntervention
        case alwaysAskAllowance
        case reIntervention
        case recurringBlock
        case phoneFreeMorning
        case interventionSchedule
    }

    public var id: String { activityName }
    public var activityName: String
    public var kind: Kind
    public var targetId: String
    public var startsAt: Date?
    public var endsAt: Date?
    public var thresholdMinutes: Int?
    public var repeats: Bool
    public var updatedAt: Date

    public init(
        activityName: String,
        kind: Kind,
        targetId: String,
        startsAt: Date? = nil,
        endsAt: Date? = nil,
        thresholdMinutes: Int? = nil,
        repeats: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.activityName = activityName
        self.kind = kind
        self.targetId = targetId
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.thresholdMinutes = thresholdMinutes
        self.repeats = repeats
        self.updatedAt = updatedAt
    }
}

// MARK: - DeviceActivityScheduler

@MainActor
public final class DeviceActivityScheduler: ObservableObject {
    @Published public private(set) var registeredSchedules: [ScheduledActivityRecord] = []
    @Published public private(set) var lastSchedulingError: String?

    private let repository: AppGroupRepository
    private let familyControls: FamilyControlsManager
    private let store: SharedStore

    #if canImport(DeviceActivity)
    private let center = DeviceActivityCenter()
    #endif

    private static let persistedRecordsKey = "deviceActivity.registeredRecords"

    public init(
        repository: AppGroupRepository = .shared,
        familyControls: FamilyControlsManager,
        store: SharedStore = .primary
    ) {
        self.repository = repository
        self.familyControls = familyControls
        self.store = store
        self.registeredSchedules = store.codable([ScheduledActivityRecord].self, forKey: Self.persistedRecordsKey) ?? []
    }

    // MARK: - Sync All Schedules

    public func syncAllSchedules() {
        for schedule in repository.recurringBlockSchedules {
            if schedule.isEnabled && !schedule.isNeverActiveGroupForShortcuts {
                scheduleRecurringBlock(schedule)
            } else {
                stopRecurringBlock(id: schedule.id)
            }
        }

        let morning = repository.phoneFreeMorningConfig
        if morning.isEnabled {
            schedulePhoneFreeMorning(morning)
        } else {
            stopSchedule(named: morningActivityName)
        }

        for interventionSchedule in repository.interventionSchedules {
            if interventionSchedule.isEnabled {
                scheduleInterventionWindow(interventionSchedule)
            } else {
                stopInterventionWindow(id: interventionSchedule.id)
            }
        }
    }

    // MARK: - 1. Delayed Intervention (Hourly Reset + Grace Threshold)

    public func scheduleDelayedIntervention(forAppId appId: String, graceMinutes: Int) {
        let clampedGrace = max(1, graceMinutes)
        let activityName = "onesec.delayed.\(appId)"
        let eventName = "onesec.delayed.threshold.\(appId)"

        // Delayed budget resets every full hour; monitor full day and trigger threshold after graceMinutes.
        let now = Date()
        let calendar = Calendar.current
        let startComponents = DateComponents(hour: 0, minute: 0)
        let endComponents = DateComponents(hour: 23, minute: 59)

        registerEventMonitor(
            activityName: activityName,
            eventName: eventName,
            selectionScope: .targetApp(appId: appId),
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: true,
            thresholdMinutes: clampedGrace,
            record: ScheduledActivityRecord(
                activityName: activityName,
                kind: .delayedIntervention,
                targetId: appId,
                startsAt: calendar.startOfDay(for: now),
                endsAt: nil,
                thresholdMinutes: clampedGrace,
                repeats: true
            )
        )
    }

    // MARK: - 2. Always Ask Allowance

    public func scheduleAlwaysAskAllowance(forAppId appId: String, allowanceMinutes: Int) {
        let clampedMinutes = max(1, allowanceMinutes)
        let activityName = "onesec.alwaysAsk.\(appId)"
        let eventName = "onesec.alwaysAsk.threshold.\(appId)"

        let now = Date()
        let calendar = Calendar.current
        let end = now.addingTimeInterval(TimeInterval(max(20, clampedMinutes + 5) * 60))
        let startComponents = calendar.dateComponents([.hour, .minute, .second], from: now)
        let endComponents = calendar.dateComponents([.hour, .minute, .second], from: end)

        repository.setReInterventionDeadline(now.addingTimeInterval(TimeInterval(clampedMinutes * 60)), forAppId: appId)

        registerEventMonitor(
            activityName: activityName,
            eventName: eventName,
            selectionScope: .targetApp(appId: appId),
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: false,
            thresholdMinutes: clampedMinutes,
            record: ScheduledActivityRecord(
                activityName: activityName,
                kind: .alwaysAskAllowance,
                targetId: appId,
                startsAt: now,
                endsAt: now.addingTimeInterval(TimeInterval(clampedMinutes * 60)),
                thresholdMinutes: clampedMinutes,
                repeats: false
            )
        )
    }

    // MARK: - 3. Re-Intervention

    public func scheduleReIntervention(forAppId appId: String, intervalMinutes: Int) {
        let clampedMinutes = max(1, intervalMinutes)
        let activityName = "onesec.reintervention.\(appId)"
        let eventName = "onesec.reintervention.threshold.\(appId)"

        let now = Date()
        let calendar = Calendar.current
        let windowEnd = now.addingTimeInterval(TimeInterval(max(20, clampedMinutes + 15) * 60))
        let startComponents = calendar.dateComponents([.hour, .minute, .second], from: now)
        let endComponents = calendar.dateComponents([.hour, .minute, .second], from: windowEnd)

        repository.setReInterventionDeadline(now.addingTimeInterval(TimeInterval(clampedMinutes * 60)), forAppId: appId)

        registerEventMonitor(
            activityName: activityName,
            eventName: eventName,
            selectionScope: .reIntervention(appId: appId),
            fallbackScope: .targetApp(appId: appId),
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: false,
            thresholdMinutes: clampedMinutes,
            record: ScheduledActivityRecord(
                activityName: activityName,
                kind: .reIntervention,
                targetId: appId,
                startsAt: now,
                endsAt: now.addingTimeInterval(TimeInterval(clampedMinutes * 60)),
                thresholdMinutes: clampedMinutes,
                repeats: false
            )
        )
    }

    // MARK: - 4. Recurring Block Schedule

    public func scheduleRecurringBlock(_ schedule: RecurringBlockSchedule) {
        guard schedule.isEnabled, !schedule.isNeverActiveGroupForShortcuts else {
            stopRecurringBlock(id: schedule.id)
            return
        }

        let activityName = recurringActivityName(for: schedule.id)
        let startComponents = DateComponents(
            hour: schedule.defaultWindow.startHour,
            minute: schedule.defaultWindow.startMinute
        )
        let endComponents = DateComponents(
            hour: schedule.defaultWindow.endHour,
            minute: schedule.defaultWindow.endMinute
        )

        registerIntervalMonitor(
            activityName: activityName,
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: true,
            record: ScheduledActivityRecord(
                activityName: activityName,
                kind: .recurringBlock,
                targetId: schedule.id.uuidString,
                startsAt: nil,
                endsAt: nil,
                thresholdMinutes: nil,
                repeats: true
            )
        )
    }

    public func stopRecurringBlock(id: UUID) {
        stopSchedule(named: recurringActivityName(for: id))
    }

    // MARK: - 5. Phone-Free Morning

    public func schedulePhoneFreeMorning(_ config: PhoneFreeMorningConfig) {
        guard config.isEnabled else {
            stopSchedule(named: morningActivityName)
            return
        }

        let startComponents = DateComponents(
            hour: config.fallbackWakeHour,
            minute: config.fallbackWakeMinute
        )
        let endTotalMinutes = (config.fallbackWakeHour * 60 + config.fallbackWakeMinute + max(15, config.blockDurationMinutes)) % (24 * 60)
        let endComponents = DateComponents(
            hour: endTotalMinutes / 60,
            minute: endTotalMinutes % 60
        )

        registerIntervalMonitor(
            activityName: morningActivityName,
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: true,
            record: ScheduledActivityRecord(
                activityName: morningActivityName,
                kind: .phoneFreeMorning,
                targetId: "phoneFreeMorning",
                startsAt: config.lastWakeDetectedAt,
                endsAt: config.activeUntil,
                thresholdMinutes: config.blockDurationMinutes,
                repeats: true
            )
        )
    }

    // MARK: - 6. Intervention Schedules

    public func scheduleInterventionWindow(_ schedule: InterventionSchedule) {
        guard schedule.isEnabled else {
            stopInterventionWindow(id: schedule.id)
            return
        }

        let activityName = interventionScheduleActivityName(for: schedule.id)
        let startComponents = DateComponents(
            hour: schedule.defaultWindow.startHour,
            minute: schedule.defaultWindow.startMinute
        )
        let endComponents = DateComponents(
            hour: schedule.defaultWindow.endHour,
            minute: schedule.defaultWindow.endMinute
        )

        registerIntervalMonitor(
            activityName: activityName,
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: true,
            record: ScheduledActivityRecord(
                activityName: activityName,
                kind: .interventionSchedule,
                targetId: schedule.id.uuidString,
                repeats: true
            )
        )
    }

    public func stopInterventionWindow(id: UUID) {
        stopSchedule(named: interventionScheduleActivityName(for: id))
    }

    // MARK: - Stop & Cleanup

    public func stopSchedule(named activityName: String) {
        #if canImport(DeviceActivity)
        if familyControls.hasSystemAuthorization {
            center.stopMonitoring([DeviceActivityName(activityName)])
        }
        #endif
        registeredSchedules.removeAll { $0.activityName == activityName }
        persistRecords()
    }

    public func stopAllSchedules() {
        #if canImport(DeviceActivity)
        if familyControls.hasSystemAuthorization {
            center.stopMonitoring()
        }
        #endif
        registeredSchedules.removeAll()
        persistRecords()
    }

    // MARK: - Private Registration Helpers

    private var morningActivityName: String { "onesec.phoneFreeMorning" }

    private func recurringActivityName(for id: UUID) -> String {
        "onesec.recurring.\(id.uuidString)"
    }

    private func interventionScheduleActivityName(for id: UUID) -> String {
        "onesec.interventionSchedule.\(id.uuidString)"
    }

    private func registerIntervalMonitor(
        activityName: String,
        intervalStart: DateComponents,
        intervalEnd: DateComponents,
        repeats: Bool,
        record: ScheduledActivityRecord
    ) {
        lastSchedulingError = nil
        #if canImport(DeviceActivity)
        if familyControls.hasSystemAuthorization {
            let name = DeviceActivityName(activityName)
            let schedule = DeviceActivitySchedule(
                intervalStart: intervalStart,
                intervalEnd: intervalEnd,
                repeats: repeats
            )
            do {
                center.stopMonitoring([name])
                try center.startMonitoring(name, during: schedule)
            } catch {
                lastSchedulingError = error.localizedDescription
            }
        }
        #endif
        upsertRecord(record)
    }

    private func registerEventMonitor(
        activityName: String,
        eventName: String,
        selectionScope: FamilySelectionScope,
        fallbackScope: FamilySelectionScope? = nil,
        intervalStart: DateComponents,
        intervalEnd: DateComponents,
        repeats: Bool,
        thresholdMinutes: Int,
        record: ScheduledActivityRecord
    ) {
        lastSchedulingError = nil
        #if canImport(DeviceActivity) && canImport(FamilyControls)
        if familyControls.hasSystemAuthorization {
            let name = DeviceActivityName(activityName)
            let schedule = DeviceActivitySchedule(
                intervalStart: intervalStart,
                intervalEnd: intervalEnd,
                repeats: repeats
            )
            var selection = familyControls.selection(for: selectionScope)
            if selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty,
               let fallbackScope {
                selection = familyControls.selection(for: fallbackScope)
            }

            let event = DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: DateComponents(minute: thresholdMinutes)
            )
            do {
                center.stopMonitoring([name])
                try center.startMonitoring(
                    name,
                    during: schedule,
                    events: [DeviceActivityEvent.Name(eventName): event]
                )
            } catch {
                lastSchedulingError = error.localizedDescription
            }
        }
        #else
        _ = eventName
        _ = selectionScope
        _ = fallbackScope
        _ = thresholdMinutes
        #endif
        upsertRecord(record)
    }

    private func upsertRecord(_ record: ScheduledActivityRecord) {
        if let idx = registeredSchedules.firstIndex(where: { $0.activityName == record.activityName }) {
            registeredSchedules[idx] = record
        } else {
            registeredSchedules.append(record)
        }
        persistRecords()
    }

    private func persistRecords() {
        store.setCodable(registeredSchedules, forKey: Self.persistedRecordsKey)
    }
}
