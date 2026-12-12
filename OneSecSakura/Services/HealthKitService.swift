import Combine
import Foundation
import SharedKit

#if canImport(HealthKit)
import HealthKit
#endif

// MARK: - SleepWakeSummary

public struct SleepWakeSummary: Codable, Equatable, Sendable {
    public var sleepStart: Date
    public var wakeDate: Date
    public var durationMinutes: Int
    public var isPowerNap: Bool

    public init(sleepStart: Date, wakeDate: Date, durationMinutes: Int, isPowerNap: Bool) {
        self.sleepStart = sleepStart
        self.wakeDate = wakeDate
        self.durationMinutes = max(0, durationMinutes)
        self.isPowerNap = isPowerNap
    }
}

// MARK: - HealthKitService

@MainActor
public final class HealthKitService: ObservableObject {
    @Published public private(set) var isHealthDataAvailable: Bool = false
    @Published public private(set) var isAuthorized: Bool = false
    @Published public private(set) var todayStepCount: Int = 0
    @Published public private(set) var todayMindfulMinutes: Double = 0
    @Published public private(set) var latestWakeSummary: SleepWakeSummary?
    @Published public private(set) var lastErrorMessage: String?

    private let repository: AppGroupRepository
    private let store: SharedStore

    #if canImport(HealthKit)
    private let healthStore: HKHealthStore?
    private var observerQueries: [HKObserverQuery] = []
    #endif

    public init(
        repository: AppGroupRepository = .shared,
        store: SharedStore = .primary
    ) {
        self.repository = repository
        self.store = store

        #if canImport(HealthKit)
        if HKHealthStore.isHealthDataAvailable() {
            self.healthStore = HKHealthStore()
            self.isHealthDataAvailable = true
        } else {
            self.healthStore = nil
            self.isHealthDataAvailable = false
        }
        #else
        self.isHealthDataAvailable = false
        #endif

        self.todayStepCount = repository.stepCountBlockConfig.currentStepsToday
        self.isAuthorized = store.bool(forKey: "healthkit.authorized", default: false)
    }

    // MARK: - Authorization

    @discardableResult
    public func requestAuthorization() async -> Bool {
        lastErrorMessage = nil
        #if canImport(HealthKit)
        guard let healthStore, isHealthDataAvailable else {
            lastErrorMessage = "Health data is unavailable on this device."
            return false
        }

        let sleepType = HKCategoryType(.sleepAnalysis)
        let stepType = HKQuantityType(.stepCount)
        let mindfulType = HKCategoryType(.mindfulSession)

        do {
            try await healthStore.requestAuthorization(
                toShare: [mindfulType],
                read: [sleepType, stepType, mindfulType]
            )
            isAuthorized = true
            store.set(true, forKey: "healthkit.authorized")
            enableBackgroundDeliveryIfAuthorized()
            return true
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
        #else
        return false
        #endif
    }

    // MARK: - Phone-Free Morning Sleep Wake-Up Detection

    @discardableResult
    public func detectLatestWakeUp(
        config: PhoneFreeMorningConfig? = nil,
        referenceDate: Date = Date()
    ) async -> SleepWakeSummary? {
        let activeConfig = config ?? repository.phoneFreeMorningConfig

        #if canImport(HealthKit)
        guard let healthStore, isHealthDataAvailable else { return nil }

        let sleepType = HKCategoryType(.sleepAnalysis)
        let lookbackStart = referenceDate.addingTimeInterval(-24 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: lookbackStart, end: referenceDate, options: .strictEndDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)

        let samples: [HKCategorySample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: 100,
                sortDescriptors: [sortDescriptor]
            ) { _, results, error in
                if let error {
                    Task { @MainActor [weak self] in
                        self?.lastErrorMessage = error.localizedDescription
                    }
                }
                let categorySamples = (results as? [HKCategorySample]) ?? []
                continuation.resume(returning: categorySamples)
            }
            healthStore.execute(query)
        }

        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let asleepSamples = samples
            .filter { asleepValues.contains($0.value) }
            .sorted { $0.startDate < $1.startDate }

        guard !asleepSamples.isEmpty else { return nil }

        // Merge contiguous or <30m interrupted sleep segments into sleep bouts
        var bouts: [(start: Date, end: Date)] = []
        let maxGapSeconds: TimeInterval = 30 * 60
        for sample in asleepSamples {
            if let last = bouts.last, sample.startDate.timeIntervalSince(last.end) <= maxGapSeconds {
                bouts[bouts.count - 1].end = max(last.end, sample.endDate)
            } else {
                bouts.append((start: sample.startDate, end: sample.endDate))
            }
        }

        let minMinutes = activeConfig.minimumSleepMinutesForWakeDetection
        let qualifyingBouts = bouts.compactMap { bout -> SleepWakeSummary? in
            let durationMinutes = Int(bout.end.timeIntervalSince(bout.start) / 60)
            let isPowerNap = durationMinutes < minMinutes
            if activeConfig.ignorePowerNaps && isPowerNap {
                return nil
            }
            return SleepWakeSummary(
                sleepStart: bout.start,
                wakeDate: bout.end,
                durationMinutes: durationMinutes,
                isPowerNap: isPowerNap
            )
        }

        guard let latest = qualifyingBouts.max(by: { $0.wakeDate < $1.wakeDate }) else {
            return nil
        }

        latestWakeSummary = latest
        applyDetectedWakeUpIfNeeded(latest)
        return latest
        #else
        _ = activeConfig
        return nil
        #endif
    }

    public func applyDetectedWakeUpIfNeeded(_ summary: SleepWakeSummary, at now: Date = Date()) {
        var config = repository.phoneFreeMorningConfig
        guard config.isEnabled else { return }

        // Only trigger a new Phone-Free Morning window if this wake-up hasn't already been processed
        if let lastWake = config.lastWakeDetectedAt, summary.wakeDate <= lastWake {
            return
        }

        let blockUntil = summary.wakeDate.addingTimeInterval(TimeInterval(config.blockDurationMinutes * 60))
        config.lastWakeDetectedAt = summary.wakeDate
        if blockUntil > now {
            config.activeUntil = blockUntil
        }
        repository.phoneFreeMorningConfig = config
    }

    // MARK: - Mindful Minutes Write on Completed Interventions

    @discardableResult
    public func recordMindfulSession(startDate: Date, endDate: Date) async -> Bool {
        let validEnd = endDate > startDate ? endDate : startDate.addingTimeInterval(1)
        let addedMinutes = validEnd.timeIntervalSince(startDate) / 60.0
        todayMindfulMinutes += addedMinutes

        #if canImport(HealthKit)
        guard let healthStore, isHealthDataAvailable else { return false }
        let mindfulType = HKCategoryType(.mindfulSession)
        let status = healthStore.authorizationStatus(for: mindfulType)
        guard status == .sharingAuthorized else { return false }

        let sample = HKCategorySample(
            type: mindfulType,
            value: HKCategoryValue.notApplicable.rawValue,
            start: startDate,
            end: validEnd,
            metadata: [
                HKMetadataKeyWasUserEntered: false,
                "App": "one sec x Bep Meo Sakura"
            ]
        )

        do {
            try await healthStore.save(sample)
            return true
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
        #else
        return false
        #endif
    }

    public func refreshTodayMindfulMinutes(referenceDate: Date = Date()) async -> Double {
        #if canImport(HealthKit)
        guard let healthStore, isHealthDataAvailable else { return todayMindfulMinutes }
        let mindfulType = HKCategoryType(.mindfulSession)
        let startOfDay = Calendar.current.startOfDay(for: referenceDate)
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: referenceDate, options: .strictStartDate)

        let totalMinutes: Double = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: mindfulType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, _ in
                let totalSeconds = (samples ?? []).reduce(0.0) { partial, sample in
                    partial + max(0, sample.endDate.timeIntervalSince(sample.startDate))
                }
                continuation.resume(returning: totalSeconds / 60.0)
            }
            healthStore.execute(query)
        }

        todayMindfulMinutes = totalMinutes
        return totalMinutes
        #else
        return todayMindfulMinutes
        #endif
    }

    // MARK: - Step Count Goal Blocking

    @discardableResult
    public func fetchTodayStepCount(referenceDate: Date = Date()) async -> Int {
        #if canImport(HealthKit)
        guard let healthStore, isHealthDataAvailable else {
            return todayStepCount
        }

        let stepType = HKQuantityType(.stepCount)
        let startOfDay = Calendar.current.startOfDay(for: referenceDate)
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: referenceDate, options: .strictStartDate)

        let steps: Int = await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    Task { @MainActor [weak self] in
                        self?.lastErrorMessage = error.localizedDescription
                    }
                }
                let value = statistics?.sumQuantity()?.doubleValue(for: .count()) ?? 0
                continuation.resume(returning: max(0, Int(value.rounded())))
            }
            healthStore.execute(query)
        }

        todayStepCount = steps
        return steps
        #else
        return todayStepCount
        #endif
    }

    @discardableResult
    public func syncStepCountGoalBlock(referenceDate: Date = Date()) async -> StepCountBlockConfig {
        let steps = await fetchTodayStepCount(referenceDate: referenceDate)
        var config = repository.stepCountBlockConfig
        config.currentStepsToday = steps
        config.lastSyncedAt = referenceDate
        repository.stepCountBlockConfig = config
        return config
    }

    /// Manual step override helper for Simulator previews and testing.
    public func setSimulatedStepCount(_ steps: Int) {
        let clamped = max(0, steps)
        todayStepCount = clamped
        var config = repository.stepCountBlockConfig
        config.currentStepsToday = clamped
        config.lastSyncedAt = Date()
        repository.stepCountBlockConfig = config
    }

    // MARK: - Background Delivery

    public func enableBackgroundDeliveryIfAuthorized() {
        #if canImport(HealthKit)
        guard let healthStore, isHealthDataAvailable, observerQueries.isEmpty else { return }

        let sleepType = HKCategoryType(.sleepAnalysis)
        let stepType = HKQuantityType(.stepCount)

        let sleepObserver = HKObserverQuery(sampleType: sleepType, predicate: nil) { [weak self] _, completion, error in
            Task { @MainActor in
                if error == nil {
                    _ = await self?.detectLatestWakeUp()
                }
                completion()
            }
        }

        let stepObserver = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, completion, error in
            Task { @MainActor in
                if error == nil {
                    _ = await self?.syncStepCountGoalBlock()
                }
                completion()
            }
        }

        healthStore.execute(sleepObserver)
        healthStore.execute(stepObserver)
        observerQueries = [sleepObserver, stepObserver]

        healthStore.enableBackgroundDelivery(for: sleepType, frequency: .immediate) { _, _ in }
        healthStore.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
        #endif
    }
}
