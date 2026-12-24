import SwiftUI

@main
struct BusNapApp: App {

    @State private var viewModel: MapDashboardViewModel
    @Environment(\.scenePhase) var scenePhase

    init() {
        let viewModel = MapDashboardViewModel()
        _viewModel = State(initialValue: viewModel)
        // Antes de terminar de arrancar: iOS puede despertar la app solo para
        // entregar la respuesta "Ya la pedí".
        NotificationResponder.shared.activate()
        NotificationResponder.shared.onStopRequested = { viewModel.confirmStopRequested() }
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(ThemeManager.shared)
                .task { ThemeManager.shared.activate() }
                .onChange(of: scenePhase) { _, newPhase in
                    viewModel.handleScenePhase(newPhase)
                }
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if DemoLaunch.mode == "credits" {
            NavigationStack { CreditsView() }
        } else if DemoLaunch.mode == "settings" {
            SettingsView(viewModel: viewModel)
                .onAppear { viewModel.settings.calmMinutes = 312 }
        } else {
            MapDashboardView(viewModel: viewModel)
                .task { await DemoLaunch.apply(to: viewModel) }
        }
        #else
        MapDashboardView(viewModel: viewModel)
        #endif
    }
}
