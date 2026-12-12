import Combine
import Foundation
import StoreKit

// MARK: - StoreKit Product Identifiers (Matching coredata_and_models.md)

public enum OneSecProductID: String, CaseIterable, Identifiable, Codable, Sendable {
    case lifetimeIndividual = "wtf.riedel.onesec.lifetime.individual"
    case lifetimeFamily = "wtf.riedel.onesec.lifetime"
    case monthlyIndividual = "wtf.riedel.onesec.monthly"
    case annualIndividual = "wtf.riedel.one_sec.pro.annual.individual"
    case monthlyFamily = "wtf.riedel.onesec.annual"
    case annualFamily = "wtf.riedel.one_sec.pro.annual"
    case testProduct = "wtf.riedel.onesec.test"

    public var id: String { rawValue }

    public static let allIdentifiers: [String] = allCases.map(\.rawValue)

    public var isFamilyPlan: Bool {
        switch self {
        case .lifetimeFamily, .monthlyFamily, .annualFamily:
            return true
        case .lifetimeIndividual, .monthlyIndividual, .annualIndividual, .testProduct:
            return false
        }
    }

    public var isLifetime: Bool {
        self == .lifetimeIndividual || self == .lifetimeFamily
    }

    public var fallbackDisplayName: String {
        switch self {
        case .lifetimeIndividual: return "one sec pro – individual lifetime unlock"
        case .lifetimeFamily: return "one sec pro – lifetime unlock family"
        case .monthlyIndividual: return "one sec pro (Monthly)"
        case .annualIndividual: return "one sec Pro Individual Plan (Annual)"
        case .monthlyFamily: return "one sec pro Family Plan (Monthly)"
        case .annualFamily: return "one sec Pro Annual Family Plan"
        case .testProduct: return "test product"
        }
    }

    public var fallbackPriceString: String {
        switch self {
        case .lifetimeIndividual: return "$99.99"
        case .lifetimeFamily: return "$149.00"
        case .monthlyIndividual: return "$2.99"
        case .annualIndividual: return "$14.99"
        case .monthlyFamily: return "$1.99"
        case .annualFamily: return "$12.99"
        case .testProduct: return "$19.99"
        }
    }
}

// MARK: - Pro Access Source & Feature Gating

public enum ProAccessSource: String, Codable, Sendable {
    case none
    case purchased
    case familyShared
    case studentDiscount
    case scholarship
    case debugOverride
}

public enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    case unlimitedApps
    case advancedExercises
    case interventionCustomization
    case strictBlocking
    case recurringSchedules
    case focusFilters
    case phoneFreeMorning
    case stepCountBlocking
    case locationBlocking
    case nfcBlocking
    case strictAdultDetox
    case safariWebsites
    case healthyAlternatives
    case journaling
    case intentionTracking
    case emotionTracking
    case dontGetLostNotifications
    case dynamicIslandTimer
    case intentionalAppSwitching
    case cheatLock
    case alternateAppIcons

    public var id: String { rawValue }

    public var isFreeForSingleApp: Bool {
        switch self {
        case .unlimitedApps:
            return false
        default:
            return false
        }
    }
}

public enum StoreKitPurchaseOutcome: Sendable, Equatable {
    case success(productID: String)
    case pending
    case cancelled
    case failed(String)
}

// MARK: - StoreKitManager

@MainActor
public final class StoreKitManager: ObservableObject {
    public static let shared = StoreKitManager()

    public static let freeAppLimit = 1

    public static let previewFree: StoreKitManager = {
        let manager = StoreKitManager(store: SharedStore(suite: .primary, customDefaults: UserDefaults(suiteName: "preview.free")), startObserving: false)
        manager.setDebugProOverride(false)
        return manager
    }()

    public static let previewPro: StoreKitManager = {
        let manager = StoreKitManager(store: SharedStore(suite: .primary, customDefaults: UserDefaults(suiteName: "preview.pro")), startObserving: false)
        manager.setDebugProOverride(true)
        return manager
    }()

    @Published public private(set) var products: [Product] = []
    @Published public private(set) var purchasedProductIDs: Set<String> = []
    @Published public private(set) var hasProAccess: Bool = true
    @Published public private(set) var proAccessSource: ProAccessSource = .purchased
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var lastErrorMessage: String?

    @Published public private(set) var debugProOverride: Bool?
    @Published public private(set) var isStudentDiscountVerified: Bool = false
    @Published public private(set) var isScholarshipUnlocked: Bool = false

    private let store: SharedStore
    private var updatesTask: Task<Void, Never>?

    public init(store: SharedStore = .primary, startObserving: Bool = true) {
        self.store = store
        self.isStudentDiscountVerified = store.bool(forKey: SharedDefaultsKey.studentDiscountVerified, default: false)
        self.isScholarshipUnlocked = store.bool(forKey: SharedDefaultsKey.scholarshipUnlocked, default: false)

        if store.contains(key: SharedDefaultsKey.debugProOverride) {
            self.debugProOverride = store.bool(forKey: SharedDefaultsKey.debugProOverride, default: false)
        } else {
            self.debugProOverride = nil
        }

        recomputeEffectiveEntitlement(fromStoreKitHasPro: true)

        if startObserving {
            startObservingTransactions()
        }
    }

    public func startObservingTransactions() {
        // Safe no-op: open-access mode requires no StoreKit transaction listener or Apple ID prompts.
    }

    public func stopObservingTransactions() {
        updatesTask?.cancel()
        updatesTask = nil
    }

    // MARK: - Product Loading & Purchasing

    public func loadProducts() async {
        // Safe no-op: open-access mode has no IAP paywall or StoreKit product fetches.
        isLoading = false
        lastErrorMessage = nil
    }

    public func product(for identifier: OneSecProductID) -> Product? {
        products.first { $0.id == identifier.rawValue }
    }

    public func purchase(_ product: Product) async -> StoreKitPurchaseOutcome {
        isLoading = false
        lastErrorMessage = nil
        recomputeEffectiveEntitlement(fromStoreKitHasPro: true)
        return .success(productID: product.id)
    }

    public func restorePurchases() async {
        isLoading = false
        lastErrorMessage = nil
        await refreshEntitlements()
    }

    public func refreshEntitlements() async {
        store.set(true, forKey: SharedDefaultsKey.hasActiveProEntitlement)
        recomputeEffectiveEntitlement(fromStoreKitHasPro: true)
    }

    // MARK: - Student Discount, Scholarship & Debug Overrides

    public func applyStudentDiscount(verified: Bool) {
        isStudentDiscountVerified = verified
        store.set(verified, forKey: SharedDefaultsKey.studentDiscountVerified)
        recomputeEffectiveEntitlement(fromStoreKitHasPro: true)
    }

    public func grantScholarship(active: Bool) {
        isScholarshipUnlocked = active
        store.set(active, forKey: SharedDefaultsKey.scholarshipUnlocked)
        recomputeEffectiveEntitlement(fromStoreKitHasPro: true)
    }

    public func setDebugProOverride(_ enabled: Bool?) {
        debugProOverride = enabled
        if let enabled {
            store.set(enabled, forKey: SharedDefaultsKey.debugProOverride)
        } else {
            store.removeObject(forKey: SharedDefaultsKey.debugProOverride)
        }
        recomputeEffectiveEntitlement(fromStoreKitHasPro: true)
    }

    public func eligibleStudentProducts() -> [Product] {
        products.filter { product in
            product.id == OneSecProductID.annualIndividual.rawValue
                || product.id == OneSecProductID.monthlyIndividual.rawValue
        }
    }

    // MARK: - Open Access (All Features Unlocked)

    public func canAddTargetApp(currentCount: Int) -> Bool {
        true
    }

    public func isUnlocked(_ feature: ProFeature, currentAppCount: Int = 0) -> Bool {
        true
    }

    public func isExerciseUnlocked(_ exercise: InterventionExerciseType) -> Bool {
        true
    }

    public func isModeUnlocked(_ mode: InterventionMode, currentAppCount: Int = 1) -> Bool {
        true
    }

    public func isAppIconUnlocked(_ option: AppIconOption) -> Bool {
        true
    }

    // MARK: - Private

    private func recomputeEffectiveEntitlement(fromStoreKitHasPro storeKitPro: Bool, isFamilyShared: Bool = false) {
        if let override = debugProOverride {
            self.hasProAccess = override
            self.proAccessSource = override ? .debugOverride : .none
        } else if isFamilyShared {
            self.hasProAccess = true
            self.proAccessSource = .familyShared
        } else if isScholarshipUnlocked {
            self.hasProAccess = true
            self.proAccessSource = .scholarship
        } else {
            self.hasProAccess = true
            self.proAccessSource = .purchased
        }

        store.set(self.hasProAccess, forKey: SharedDefaultsKey.hasActiveProEntitlement)
        store.set(self.proAccessSource.rawValue, forKey: SharedDefaultsKey.proAccessSource)
        NotificationCenter.default.post(name: CrossProcessNotification.proEntitlementDidChange, object: self.hasProAccess)
    }
}
