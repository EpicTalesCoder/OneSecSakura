import SharedKit
import SwiftUI

public struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: AppStateViewModel

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                AppIconArtworkView(option: viewModel.selectedAppIcon, size: 72)

                Text(L10n.tr("settings.open_access.title", defaultValue: "Full Access Unlocked"))
                    .sakuraAccessibleFont(size: 20, weight: .bold)
                    .multilineTextAlignment(.center)

                Text(L10n.tr("settings.open_access.subtitle", defaultValue: "All features, unlimited apps, and icons are available with no ads."))
                    .sakuraAccessibleFont(size: 14)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding()
            .navigationTitle(L10n.Branding.appTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", defaultValue: "Done")) {
                        dismiss()
                    }
                }
            }
        }
    }
}
