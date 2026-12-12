import SharedKit
import SwiftUI
import UniformTypeIdentifiers

public struct SettingsView: View {
    @ObservedObject var viewModel: AppStateViewModel
    @ObservedObject private var storeKit = StoreKitManager.shared

    @State private var iconSwitchMessage: String?
    @State private var exportedBackupDocument: JSONBackupDocument?
    @State private var isExportingBackup: Bool = false
    @State private var isImportingBackup: Bool = false
    @State private var backupStatusMessage: String?
    @State private var emergencyBypassMessage: String?
    @State private var parentalPINInput: String = ""

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            Form {
                accountProSection
                appIconPickerSection
                cheatLockSection
                dontGetLostNotificationsSection
                accessibilitySection
                languageSection
                syncAndBackupSection
                aboutSection
            }
            .navigationTitle(L10n.Tabs.settings)
            .fileExporter(
                isPresented: $isExportingBackup,
                document: exportedBackupDocument,
                contentType: .json,
                defaultFilename: "OneSecSakura-Backup.json"
            ) { result in
                switch result {
                case .success:
                    backupStatusMessage = L10n.tr("settings.backup_exported", defaultValue: "Backup exported successfully.")
                case .failure(let err):
                    backupStatusMessage = err.localizedDescription
                }
            }
            .fileImporter(
                isPresented: $isImportingBackup,
                allowedContentTypes: [.json]
            ) { result in
                Task { await handleImportResult(result) }
            }
            .sheet(isPresented: $viewModel.isGAADHighlightSheetPresented) {
                gaadAccessibilitySheet
            }
        }
    }

    // MARK: - 1. Account & Pro Tier

    private var accountProSection: some View {
        Section {
            HStack(spacing: 14) {
                AppIconArtworkView(option: viewModel.selectedAppIcon, size: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(storeKit.hasProAccess ? L10n.Paywall.proTierName : L10n.Paywall.freeTierName)
                        .sakuraAccessibleFont(size: 17, weight: .bold)
                        .foregroundStyle(storeKit.hasProAccess ? SakuraTheme.sakuraPink : .primary)
                    Text(storeKit.hasProAccess
                         ? "Source: \(storeKit.proAccessSource.rawValue)"
                         : L10n.tr("paywall.free_limit_note", defaultValue: "1 target app • Upgrade for unlimited apps & Pro tools"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !storeKit.hasProAccess {
                    Button(L10n.tr("common.upgrade", defaultValue: "Upgrade")) {
                        viewModel.presentPaywall(for: nil)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(SakuraTheme.sakuraPink)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - 2. App Icon Picker (Sakura Cat Focus x OneSec)

    private var appIconPickerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.tr("brand.sakura_kitchen_note", defaultValue: "Default icon: Bếp Mèo Sakura Focus × one sec"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(AppIconOption.allCases) { option in
                    let isSelected = viewModel.selectedAppIcon == option
                    let unlocked = storeKit.isAppIconUnlocked(option)

                    Button {
                        viewModel.selectAppIcon(option) { err in
                            iconSwitchMessage = err
                        }
                    } label: {
                        HStack(spacing: 12) {
                            AppIconArtworkView(option: option, size: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(L10n.tr(option.titleKey, defaultValue: option.rawValue))
                                        .sakuraAccessibleFont(size: 15, weight: .bold)
                                        .foregroundStyle(.primary)
                                    if option == .sakuraCatFocus {
                                        Text("DEFAULT")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(SakuraTheme.sakuraPink.opacity(0.18), in: Capsule())
                                            .foregroundStyle(SakuraTheme.sakuraPink)
                                    } else if !unlocked {
                                        Text("PRO")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(SakuraTheme.oneSecCyan.opacity(0.18), in: Capsule())
                                            .foregroundStyle(SakuraTheme.oneSecCyan)
                                    }
                                }
                                Text(L10n.tr(option.subtitleKey, defaultValue: ""))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? SakuraTheme.sakuraPink : .secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }

                if let iconSwitchMessage {
                    Text(iconSwitchMessage)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Label(L10n.tr("settings.app_icon", defaultValue: "App Icon Picker"), systemImage: "app.gift.fill")
        }
    }

    // MARK: - 3. Cheat Lock (5 Anti-Cheat Layers)

    private var cheatLockSection: some View {
        Section {
            NavigationLink {
                cheatLockDetailView
            } label: {
                HStack {
                    Label(L10n.tr("cheatlock.title", defaultValue: "Cheat Lock (Anti-Cheat)"), systemImage: "lock.shield.fill")
                        .foregroundStyle(SakuraTheme.strictCrimson)
                    Spacer()
                    Text("\(viewModel.cheatLock.enabledLayerCount)/5 active")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var cheatLockDetailView: some View {
        Form {
            Section(L10n.tr("cheatlock.layers_header", defaultValue: "5 Anti-Cheat Layers")) {
                Toggle(L10n.tr("cheatlock.layer1.shortcuts", defaultValue: "1. Shortcuts App Lock"), isOn: Binding(
                    get: { viewModel.cheatLock.shortcutsAppLockEnabled },
                    set: { var c = viewModel.cheatLock; c.shortcutsAppLockEnabled = $0; viewModel.saveCheatLock(c) }
                ))

                Toggle(L10n.tr("cheatlock.layer2.customization", defaultValue: "2. Customization Lock"), isOn: Binding(
                    get: { viewModel.cheatLock.customizationLockEnabled },
                    set: { var c = viewModel.cheatLock; c.customizationLockEnabled = $0; viewModel.saveCheatLock(c) }
                ))

                if viewModel.cheatLock.customizationLockEnabled {
                    Stepper("Unlock Exercise: \(viewModel.cheatLock.customizationLockExerciseSeconds)s", value: Binding(
                        get: { viewModel.cheatLock.customizationLockExerciseSeconds },
                        set: { var c = viewModel.cheatLock; c.customizationLockExerciseSeconds = $0; viewModel.saveCheatLock(c) }
                    ), in: 10...120, step: 10)
                }

                Toggle(L10n.tr("cheatlock.layer3.target_app", defaultValue: "3. Lock Target App During Intervention"), isOn: Binding(
                    get: { viewModel.cheatLock.lockTargetAppDuringIntervention },
                    set: { var c = viewModel.cheatLock; c.lockTargetAppDuringIntervention = $0; viewModel.saveCheatLock(c) }
                ))

                Toggle(L10n.tr("cheatlock.layer4.uninstall", defaultValue: "4. one sec Uninstall Lock"), isOn: Binding(
                    get: { viewModel.cheatLock.uninstallLockEnabled },
                    set: { var c = viewModel.cheatLock; c.uninstallLockEnabled = $0; viewModel.saveCheatLock(c) }
                ))

                Toggle(L10n.tr("cheatlock.layer5.screentime", defaultValue: "5. Screen Time / Settings Passcode Lock"), isOn: Binding(
                    get: { viewModel.cheatLock.screenTimeSettingsLockEnabled },
                    set: { var c = viewModel.cheatLock; c.screenTimeSettingsLockEnabled = $0; viewModel.saveCheatLock(c) }
                ))

                if viewModel.cheatLock.screenTimeSettingsLockEnabled {
                    Toggle("Use Native iOS 26.4+ Passcode Lock", isOn: Binding(
                        get: { viewModel.cheatLock.usesNativeIOS26PasscodeLock },
                        set: { var c = viewModel.cheatLock; c.usesNativeIOS26PasscodeLock = $0; viewModel.saveCheatLock(c) }
                    ))
                    if !viewModel.cheatLock.usesNativeIOS26PasscodeLock {
                        Button("Install iOS ≤26.3 Screen Time Lock Shortcut") {
                            AppServicesContainer.shared.shortcutsSetup.openScreenTimeLockShortcutSetup()
                        }
                    }
                }
            }

            Section(L10n.tr("settings.parental_lock", defaultValue: "Parental PIN & Accountability Buddy")) {
                Toggle("Parental PIN Lock", isOn: Binding(
                    get: { viewModel.cheatLock.parentalCodeEnabled },
                    set: { var c = viewModel.cheatLock; c.parentalCodeEnabled = $0; viewModel.saveCheatLock(c) }
                ))
                if viewModel.cheatLock.parentalCodeEnabled {
                    SecureField("Set 4-digit PIN", text: $parentalPINInput)
                        .keyboardType(.numberPad)
                    Button("Save PIN") {
                        var c = viewModel.cheatLock
                        c.parentalCodeHash = String(parentalPINInput.hashValue)
                        viewModel.saveCheatLock(c)
                        parentalPINInput = ""
                    }
                    .disabled(parentalPINInput.count < 4)
                }

                TextField(L10n.tr("settings.buddy_name", defaultValue: "Accountability Buddy Name"), text: Binding(
                    get: { viewModel.cheatLock.accountabilityBuddyName ?? "" },
                    set: { var c = viewModel.cheatLock; c.accountabilityBuddyName = $0; viewModel.saveCheatLock(c) }
                ))
                TextField(L10n.tr("settings.buddy_contact", defaultValue: "Buddy Email / Phone"), text: Binding(
                    get: { viewModel.cheatLock.accountabilityBuddyContact ?? "" },
                    set: { var c = viewModel.cheatLock; c.accountabilityBuddyContact = $0; viewModel.saveCheatLock(c) }
                ))
                Toggle("Notify Buddy on Disable", isOn: Binding(
                    get: { viewModel.cheatLock.accountabilityAutoNotifyOnDisable },
                    set: { var c = viewModel.cheatLock; c.accountabilityAutoNotifyOnDisable = $0; viewModel.saveCheatLock(c) }
                ))
            }

            Section(L10n.tr("settings.emergency_bypass", defaultValue: "Emergency Bypass")) {
                Button("Trigger Emergency Bypass") {
                    let result = AppServicesContainer.shared.accountability.requestEmergencyBypass()
                    switch result {
                    case .granted(let cooldownMinutes):
                        let nextAt = Date().addingTimeInterval(TimeInterval(cooldownMinutes * 60))
                        emergencyBypassMessage = "Emergency bypass granted. Next available at \(nextAt.formatted(date: .omitted, time: .shortened))."
                        viewModel.reloadAllState()
                    case .cooldownActive(let remainingMinutes):
                        emergencyBypassMessage = "Cooldown active: \(SakuraTheme.formatDuration(TimeInterval(remainingMinutes * 60))) remaining."
                    case .disabled:
                        emergencyBypassMessage = "Emergency bypass is disabled."
                    }
                }
                if let emergencyBypassMessage {
                    Text(emergencyBypassMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(L10n.tr("cheatlock.title", defaultValue: "Cheat Lock"))
    }

    // MARK: - 4. "Don't Get Lost!" Notifications & Dynamic Island

    private var dontGetLostNotificationsSection: some View {
        Section {
            NavigationLink {
                dontGetLostDetailView
            } label: {
                HStack {
                    Label(L10n.Notifications.dontGetLostTitle, systemImage: "bell.badge.fill")
                        .foregroundStyle(SakuraTheme.sakuraPink)
                    Spacer()
                    Text(viewModel.notificationConfig.dontGetLostEnabled ? "\(viewModel.notificationConfig.dontGetLostDelayMinutes)m" : "Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var dontGetLostDetailView: some View {
        Form {
            Section {
                Toggle(L10n.Notifications.dontGetLostTitle, isOn: Binding(
                    get: { viewModel.notificationConfig.dontGetLostEnabled },
                    set: { var c = viewModel.notificationConfig; c.dontGetLostEnabled = $0; viewModel.saveNotificationConfig(c) }
                ))
                .tint(SakuraTheme.sakuraPink)

                Stepper("Delay: \(viewModel.notificationConfig.dontGetLostDelayMinutes) min", value: Binding(
                    get: { viewModel.notificationConfig.dontGetLostDelayMinutes },
                    set: { var c = viewModel.notificationConfig; c.dontGetLostDelayMinutes = $0; viewModel.saveNotificationConfig(c) }
                ), in: 1...60)

                Toggle(L10n.tr("notifications.fifty_percent_toggle", defaultValue: "50% Time-Left Warning"), isOn: Binding(
                    get: { viewModel.notificationConfig.fiftyPercentTimeLeftWarningEnabled },
                    set: { var c = viewModel.notificationConfig; c.fiftyPercentTimeLeftWarningEnabled = $0; viewModel.saveNotificationConfig(c) }
                ))

                Toggle("Dynamic Island Live Activity Timer", isOn: Binding(
                    get: { viewModel.notificationConfig.dynamicIslandTimerEnabled },
                    set: { var c = viewModel.notificationConfig; c.dynamicIslandTimerEnabled = $0; viewModel.saveNotificationConfig(c) }
                ))
            }

            Section("Custom Template (${appname}, ${duration})") {
                TextField("Template", text: Binding(
                    get: { viewModel.notificationConfig.dontGetLostTemplate },
                    set: { var c = viewModel.notificationConfig; c.dontGetLostTemplate = $0; viewModel.saveNotificationConfig(c) }
                ), axis: .vertical)

                HStack {
                    Button("+ ${appname}") {
                        var c = viewModel.notificationConfig
                        c.dontGetLostTemplate += " ${appname}"
                        viewModel.saveNotificationConfig(c)
                    }
                    .font(.caption.weight(.bold))
                    Button("+ ${duration}") {
                        var c = viewModel.notificationConfig
                        c.dontGetLostTemplate += " ${duration}"
                        viewModel.saveNotificationConfig(c)
                    }
                    .font(.caption.weight(.bold))
                }

                Text("Preview: " + viewModel.notificationConfig.renderDontGetLostMessage(appName: "Instagram", durationFormatted: "5 min"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Delivery Behavior") {
                Toggle("Persistent Banner Mode", isOn: Binding(
                    get: { viewModel.notificationConfig.persistentBannerMode },
                    set: { var c = viewModel.notificationConfig; c.persistentBannerMode = $0; viewModel.saveNotificationConfig(c) }
                ))
                Toggle("Bypass Focus Mode", isOn: Binding(
                    get: { viewModel.notificationConfig.bypassFocusMode },
                    set: { var c = viewModel.notificationConfig; c.bypassFocusMode = $0; viewModel.saveNotificationConfig(c) }
                ))
                Toggle("Disable Apple Watch Mirroring", isOn: Binding(
                    get: { viewModel.notificationConfig.disableAppleWatchMirroring },
                    set: { var c = viewModel.notificationConfig; c.disableAppleWatchMirroring = $0; viewModel.saveNotificationConfig(c) }
                ))
                Toggle("Auto-Dismiss on App Close (🅱️)", isOn: Binding(
                    get: { viewModel.notificationConfig.autoDismissOnAppClose },
                    set: { var c = viewModel.notificationConfig; c.autoDismissOnAppClose = $0; viewModel.saveNotificationConfig(c) }
                ))
            }
        }
        .navigationTitle(L10n.Notifications.dontGetLostTitle)
    }

    // MARK: - 5. Accessibility & Theme

    private var accessibilitySection: some View {
        Section(L10n.tr("settings.accessibility_theme", defaultValue: "Theme & Accessibility")) {
            Toggle(L10n.tr("settings.use_system_appearance", defaultValue: "Match System Dark/Light Mode"), isOn: $viewModel.useSystemAppearance)
                .tint(SakuraTheme.sakuraPink)

            if !viewModel.useSystemAppearance {
                Toggle(L10n.tr("settings.dark_interface", defaultValue: "Dark Interface"), isOn: $viewModel.darkInterface)
                    .tint(SakuraTheme.sakuraPink)
            }

            Toggle(L10n.tr("settings.opendyslexic", defaultValue: "OpenDyslexic Accessible Font"), isOn: $viewModel.openDyslexicFont)
                .tint(SakuraTheme.oneSecCyan)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L10n.tr("settings.font_scale", defaultValue: "Font Scaling (up to 220%)"))
                    Spacer()
                    Text("\(Int(viewModel.accessibilityFontScale * 100))%")
                        .foregroundStyle(.secondary)
                }
                Slider(value: $viewModel.accessibilityFontScale, in: 0.9...2.2, step: 0.1)
                    .tint(SakuraTheme.oneSecCyan)
            }

            Toggle(L10n.tr("settings.sufficient_contrast", defaultValue: "Sufficient Contrast Borders"), isOn: $viewModel.sufficientContrast)
                .tint(SakuraTheme.oneSecCyan)

            Toggle(L10n.tr("settings.reduced_motion", defaultValue: "Reduced Motion"), isOn: $viewModel.reducedMotion)
                .tint(SakuraTheme.oneSecCyan)
        }
    }

    // MARK: - 6. Language Switcher

    private var languageSection: some View {
        Section(L10n.tr("settings.language.title", defaultValue: "Language")) {
            Picker(L10n.tr("settings.language.title", defaultValue: "App Language"), selection: Binding(
                get: { viewModel.selectedLanguage },
                set: { viewModel.setLanguage($0) }
            )) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
        }
    }

    // MARK: - 7. iCloud Sync, Backup & Debug

    private var syncAndBackupSection: some View {
        Section(L10n.tr("settings.icloud_backup", defaultValue: "iCloud Sync & JSON Backup")) {
            HStack {
                Label("iCloud CloudKit Sync", systemImage: "icloud.fill")
                    .foregroundStyle(SakuraTheme.oneSecCyan)
                Spacer()
                Text("Active")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SakuraTheme.matchaMint)
            }

            Button {
                Task { await prepareExportBackup() }
            } label: {
                Label(L10n.tr("settings.export_data", defaultValue: "Export Backup JSON"), systemImage: "square.and.arrow.up")
            }

            Button {
                isImportingBackup = true
            } label: {
                Label(L10n.tr("settings.import_data", defaultValue: "Import Backup JSON"), systemImage: "square.and.arrow.down")
            }

            if let backupStatusMessage {
                Text(backupStatusMessage)
                    .font(.caption)
                    .foregroundStyle(SakuraTheme.matchaMint)
            }

            Toggle(L10n.tr("settings.show_diagnostics", defaultValue: "Show Automation Diagnostics in Overview"), isOn: Binding(
                get: { viewModel.isShowAutomationDiagnosticsInOverview },
                set: { viewModel.setShowDiagnosticsInOverview($0) }
            ))

            Button("Re-open Onboarding Wizard") {
                viewModel.resetOnboarding()
            }

            Toggle("Developer Pro Override (Testing)", isOn: Binding(
                get: { storeKit.debugProOverride ?? false },
                set: { storeKit.setDebugProOverride($0) }
            ))
        }
    }

    private var aboutSection: some View {
        Section(L10n.tr("settings.about", defaultValue: "About")) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.Branding.appTitle)
                    .font(.subheadline.weight(.bold))
                Text(L10n.Branding.madeWithLove)
                    .font(.caption)
                    .foregroundStyle(SakuraTheme.sakuraPink)
                Text("Version 6.1.6 • Built for iOS 16 – iOS 27 Liquid Glass")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var gaadAccessibilitySheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "accessibility")
                        .font(.system(size: 52))
                        .foregroundStyle(SakuraTheme.oneSecCyan)
                    Text("Global Accessibility Awareness")
                        .sakuraAccessibleFont(size: 22, weight: .bold)
                    Text("one sec × Bếp Mèo Sakura supports OpenDyslexic typography, 220% font scaling, Sufficient Contrast glass borders, Reduced Motion, and VoiceOver labels.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) {
                        viewModel.isGAADHighlightSheetPresented = false
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func prepareExportBackup() async {
        do {
            let data = try await AppServicesContainer.shared.backup.exportBackupData(compressed: false)
            exportedBackupDocument = JSONBackupDocument(data: data)
            isExportingBackup = true
        } catch {
            backupStatusMessage = error.localizedDescription
        }
    }

    private func handleImportResult(_ result: Result<URL, Error>) async {
        switch result {
        case .success(let url):
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                _ = try await AppServicesContainer.shared.backup.importBackupData(data)
                viewModel.reloadAllState()
                backupStatusMessage = L10n.tr("settings.backup_imported", defaultValue: "Backup restored successfully.")
            } catch {
                backupStatusMessage = error.localizedDescription
            }
        case .failure(let err):
            backupStatusMessage = err.localizedDescription
        }
    }
}

public struct JSONBackupDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }
    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
