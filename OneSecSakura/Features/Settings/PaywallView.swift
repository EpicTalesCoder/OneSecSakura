import SharedKit
import StoreKit
import SwiftUI

public struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var storeKit = StoreKitManager.shared
    @ObservedObject var viewModel: AppStateViewModel

    @State private var isFamilySelected: Bool = false
    @State private var selectedProductID: OneSecProductID = .annualIndividual
    @State private var isStudentSheetPresented: Bool = false
    @State private var studentEmailInput: String = ""
    @State private var purchaseFeedback: String?

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    private var displayedPlans: [OneSecProductID] {
        if isFamilySelected {
            return [.annualFamily, .monthlyFamily, .lifetimeFamily]
        } else {
            return [.annualIndividual, .monthlyIndividual, .lifetimeIndividual]
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    headerHero

                    if let feature = viewModel.paywallHighlightFeature {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(SakuraTheme.sakuraPink)
                            Text(L10n.tr("paywall.unlock_feature_hint", defaultValue: "Upgrade to unlock %@ and unlimited apps.", feature.rawValue))
                                .sakuraAccessibleFont(size: 13, weight: .medium)
                            Spacer()
                        }
                        .padding(12)
                        .sakuraGlassCard(cornerRadius: 14, tint: SakuraTheme.sakuraPink)
                    }

                    freeVsProComparison

                    Picker("", selection: $isFamilySelected) {
                        Text(L10n.tr("paywall.plan.individual", defaultValue: "Individual")).tag(false)
                        Text(L10n.tr("paywall.plan.family", defaultValue: "Family (up to 6)")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: isFamilySelected) { newValue in
                        selectedProductID = newValue ? .annualFamily : .annualIndividual
                    }

                    VStack(spacing: 12) {
                        ForEach(displayedPlans) { plan in
                            planRow(plan)
                        }
                    }

                    if let purchaseFeedback {
                        Text(purchaseFeedback)
                            .sakuraAccessibleFont(size: 13, weight: .medium)
                            .foregroundStyle(SakuraTheme.sakuraPink)
                            .multilineTextAlignment(.center)
                    }

                    Button {
                        Task { await triggerPurchase() }
                    } label: {
                        HStack {
                            if storeKit.isLoading {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(storeKit.hasProAccess
                                 ? L10n.tr("paywall.pro_active", defaultValue: "one sec pro Active")
                                 : L10n.Paywall.upgradeCTA)
                                .sakuraAccessibleFont(size: 17, weight: .bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(SakuraTheme.brandGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .foregroundStyle(.white)
                    }
                    .disabled(storeKit.isLoading)

                    VStack(spacing: 10) {
                        Button {
                            isStudentSheetPresented = true
                        } label: {
                            Label(L10n.Paywall.studentDiscount, systemImage: "graduationcap.fill")
                                .sakuraAccessibleFont(size: 14, weight: .semibold)
                                .foregroundStyle(SakuraTheme.sakuraPink)
                        }

                        Button {
                            Task {
                                await storeKit.restorePurchases()
                                purchaseFeedback = storeKit.hasProAccess
                                    ? L10n.tr("paywall.restored_ok", defaultValue: "Purchases restored! Welcome to one sec pro.")
                                    : (storeKit.lastErrorMessage ?? L10n.tr("paywall.nothing_to_restore", defaultValue: "No previous Pro purchases found."))
                            }
                        } label: {
                            Text(L10n.Paywall.restorePurchases)
                                .sakuraAccessibleFont(size: 14, weight: .medium)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(L10n.tr("paywall.free_limit_note", defaultValue: "Free tier includes 1 target app, Breathing Exercise, Re-Intervention, Soft Manual Block, and Soft Adult Detox."))
                        .sakuraAccessibleFont(size: 12)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .padding()
            }
            .navigationTitle(L10n.Paywall.proTierName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) {
                        dismiss()
                    }
                }
            }
            .task {
                await storeKit.loadProducts()
            }
            .sheet(isPresented: $isStudentSheetPresented) {
                studentAndScholarshipSheet
            }
        }
    }

    private var headerHero: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                AppIconArtworkView(option: .sakuraCatFocus, size: 64)
                Image(systemName: "plus")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.secondary)
                AppIconArtworkView(option: .oneSecClassic, size: 64)
            }
            Text(L10n.Branding.appTitle)
                .sakuraAccessibleFont(size: 22, weight: .bold)
            Text(L10n.tr("paywall.hero_subtitle", defaultValue: "Scientifically proven 57% screen time reduction — unlock every mindful exercise, strict block, and anti-cheat layer."))
                .sakuraAccessibleFont(size: 14)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .sakuraGlassCard(cornerRadius: 24, tint: SakuraTheme.sakuraPink)
    }

    private var freeVsProComparison: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("paywall.whats_included", defaultValue: "What's Included in Pro"))
                .sakuraAccessibleFont(size: 16, weight: .bold)

            let rows: [(String, String)] = [
                ("infinity", L10n.tr("paywall.feat.unlimited", defaultValue: "Unlimited apps & websites (Free: 1 app)")),
                ("wind", L10n.tr("paywall.feat.exercises", defaultValue: "All 27 intervention exercises + 9 guided breathwork audios")),
                ("lock.shield.fill", L10n.tr("paywall.feat.strict", defaultValue: "Strict Blocks, Recurring Schedules & 5-Layer Cheat Lock")),
                ("location.fill", L10n.tr("paywall.feat.smart", defaultValue: "Phone-Free Morning, Step Count, Location & NFC Blocks")),
                ("safari.fill", L10n.tr("paywall.feat.safari", defaultValue: "Safari Web Extension, Journaling & Healthy Alternatives")),
                ("bell.badge.fill", L10n.tr("paywall.feat.notifications", defaultValue: "“Don’t Get Lost” Reminders, Dynamic Island & Alternate Icons"))
            ]

            ForEach(rows, id: \.1) { icon, text in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon)
                        .foregroundStyle(SakuraTheme.sakuraPink)
                        .frame(width: 22)
                    Text(text)
                        .sakuraAccessibleFont(size: 14)
                    Spacer()
                }
            }
        }
        .padding(16)
        .sakuraGlassCard(cornerRadius: 20)
    }

    private func planRow(_ plan: OneSecProductID) -> some View {
        let isSelected = selectedProductID == plan
        let liveProduct = storeKit.product(for: plan)
        let priceText = liveProduct?.displayPrice ?? plan.fallbackPriceString
        let badgeText: String? = {
            if plan == .annualIndividual || plan == .annualFamily {
                return L10n.tr("paywall.trial_badge", defaultValue: "1-Week Free Trial")
            }
            if plan.isLifetime {
                return L10n.tr("paywall.lifetime_badge", defaultValue: "One-Time")
            }
            return nil
        }()

        return Button {
            selectedProductID = plan
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(liveProduct?.displayName ?? plan.fallbackDisplayName)
                            .sakuraAccessibleFont(size: 15, weight: .semibold)
                            .foregroundStyle(.primary)
                        if let badgeText {
                            Text(badgeText)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                                .foregroundStyle(SakuraTheme.sakuraPink)
                        }
                    }
                    if storeKit.isStudentDiscountVerified && (plan == .annualIndividual || plan == .monthlyIndividual) {
                        Text(L10n.tr("paywall.student_applied", defaultValue: "50% Student Discount Eligible"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SakuraTheme.matchaMint)
                    }
                }
                Spacer()
                Text(priceText)
                    .sakuraAccessibleFont(size: 17, weight: .bold)
                    .foregroundStyle(isSelected ? SakuraTheme.sakuraPink : .primary)
            }
            .padding(14)
            .sakuraGlassCard(cornerRadius: 16, tint: isSelected ? SakuraTheme.sakuraPink : nil)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(SakuraTheme.sakuraPink, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func triggerPurchase() async {
        if let product = storeKit.product(for: selectedProductID) {
            let outcome = await storeKit.purchase(product)
            switch outcome {
            case .success:
                purchaseFeedback = L10n.tr("paywall.purchase_success", defaultValue: "Thank you! one sec pro is now unlocked.")
                dismiss()
            case .pending:
                purchaseFeedback = L10n.tr("paywall.purchase_pending", defaultValue: "Purchase pending approval.")
            case .cancelled:
                purchaseFeedback = nil
            case .failed(let message):
                purchaseFeedback = message
            }
        } else {
            // Sandbox / offline preview fallback message
            purchaseFeedback = L10n.tr("paywall.storekit_unavailable", defaultValue: "App Store products are loaded when signed into StoreKit / TestFlight. You can also toggle Debug Pro in Settings.")
        }
    }

    private var studentAndScholarshipSheet: some View {
        NavigationStack {
            Form {
                Section(L10n.tr("paywall.student_section", defaultValue: "50% Student Discount")) {
                    Text(L10n.tr("paywall.student_desc", defaultValue: "Verify your university email (.edu / .ac / .edu.vn) to unlock 50% off Individual Monthly or Annual plans."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    TextField("name@university.edu", text: $studentEmailInput)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    Button(L10n.tr("paywall.verify_student", defaultValue: "Verify Academic Email")) {
                        let valid = studentEmailInput.contains("@") && (studentEmailInput.contains(".edu") || studentEmailInput.contains(".ac."))
                        storeKit.applyStudentDiscount(verified: valid)
                        isStudentSheetPresented = false
                    }
                    .disabled(!studentEmailInput.contains("@"))
                }

                Section(L10n.tr("paywall.scholarship_section", defaultValue: "one sec Scholarship")) {
                    Text(L10n.tr("paywall.scholarship_desc", defaultValue: "Need one sec pro but can't afford a subscription right now? Request a community-sponsored scholarship."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Toggle(L10n.tr("paywall.scholarship_activate", defaultValue: "Activate Scholarship Access"), isOn: Binding(
                        get: { storeKit.isScholarshipUnlocked },
                        set: { storeKit.grantScholarship(active: $0) }
                    ))
                }
            }
            .navigationTitle(L10n.Paywall.studentDiscount)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) {
                        isStudentSheetPresented = false
                    }
                }
            }
        }
    }
}
