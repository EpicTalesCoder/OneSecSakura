import SharedKit
import SwiftUI

public struct MainTabView: View {
    @ObservedObject var viewModel: AppStateViewModel

    public init(viewModel: AppStateViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $viewModel.selectedTab) {
                OverviewView(viewModel: viewModel)
                    .tabItem {
                        Label(MainTab.overview.title, systemImage: MainTab.overview.systemImage)
                    }
                    .tag(MainTab.overview)

                BlockTabView(viewModel: viewModel)
                    .tabItem {
                        Label(MainTab.block.title, systemImage: MainTab.block.systemImage)
                    }
                    .tag(MainTab.block)

                CustomizeAndAlternativesView(viewModel: viewModel)
                    .tabItem {
                        Label(MainTab.customize.title, systemImage: MainTab.customize.systemImage)
                    }
                    .tag(MainTab.customize)

                StatsView(viewModel: viewModel)
                    .tabItem {
                        Label(MainTab.stats.title, systemImage: MainTab.stats.systemImage)
                    }
                    .tag(MainTab.stats)

                SettingsView(viewModel: viewModel)
                    .tabItem {
                        Label(MainTab.settings.title, systemImage: MainTab.settings.systemImage)
                    }
                    .tag(MainTab.settings)
            }
            .tint(SakuraTheme.sakuraPink)

            // Floating Liquid Glass Active Block Banner pinned above Tab Bar
            ActiveBlockBannerView(viewModel: viewModel) { session in
                viewModel.selectedTab = .block
                if let session {
                    viewModel.selectedBlockSessionID = session.id
                }
            }
            .padding(.bottom, 56)
        }
        .id(viewModel.languageRefreshToken)
    }
}
