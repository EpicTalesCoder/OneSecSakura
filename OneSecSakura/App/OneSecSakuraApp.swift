import BackgroundTasks
import SharedKit
import SwiftUI
import UIKit
import UserNotifications

// MARK: - AppDelegate (BGTaskScheduler + UNUserNotificationCenterDelegate)

public final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                AppServicesContainer.shared.bootstrap()
            }
        } else {
            DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    AppServicesContainer.shared.bootstrap()
                }
            }
        }
        return true
    }

    public func applicationDidBecomeActive(_ application: UIApplication) {
        Task { @MainActor in
            AppServicesContainer.shared.handleAppDidBecomeActive()
            AppStateViewModel.shared.reloadAllState()
        }
    }

    public func applicationDidEnterBackground(_ application: UIApplication) {
        Task { @MainActor in
            AppServicesContainer.shared.handleAppDidEnterBackground()
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await MainActor.run {
            if let route = AppServicesContainer.shared.notifications.route(for: response),
               let url = route.url() {
                AppStateViewModel.shared.handleDeepLink(url)
            }
        }
    }
}

// MARK: - Main App Entry

@main
public struct OneSecSakuraApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = AppStateViewModel.shared
    @StateObject private var storeKit = StoreKitManager.shared
    @Environment(\.scenePhase) private var scenePhase

    @State private var interventionStartedAt: Date = Date()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            rootContent
                .preferredColorScheme(
                    viewModel.useSystemAppearance
                        ? nil
                        : (viewModel.darkInterface ? .dark : .light)
                )
                .environment(\.openDyslexicFont, viewModel.openDyslexicFont)
                .environment(\.sufficientContrast, viewModel.sufficientContrast)
                .environment(\.sakuraReducedMotion, viewModel.reducedMotion)
                .environment(\.accessibilityFontScale, viewModel.accessibilityFontScale)
                .environment(\.managedObjectContext, PersistenceController.shared.viewContext)
                .tint(SakuraTheme.sakuraPink)
                .onOpenURL { url in
                    _ = AppServicesContainer.shared.deepLinkRouter.handle(url)
                    viewModel.handleDeepLink(url)
                }
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .active:
                        AppServicesContainer.shared.handleAppDidBecomeActive()
                        viewModel.reloadAllState()
                    case .background:
                        AppServicesContainer.shared.handleAppDidEnterBackground()
                    default:
                        break
                    }
                }
                .fullScreenCover(item: $viewModel.activeIntervention) { request in
                    InterventionCoordinatorView(
                        targetApp: request.targetApp,
                        mode: request.mode,
                        forcedExercise: request.forcedExercise
                    ) { outcome in
                        viewModel.handleInterventionCompletion(
                            outcome,
                            for: request.targetApp,
                            startedAt: interventionStartedAt
                        )
                    }
                    .onAppear {
                        interventionStartedAt = Date()
                    }
                }
                .sheet(isPresented: $viewModel.isPaywallPresented) {
                    PaywallView(viewModel: viewModel)
                }
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        if viewModel.isOnboardingCompleted {
            MainTabView(viewModel: viewModel)
        } else {
            OnboardingFlowView(viewModel: viewModel)
        }
    }
}
