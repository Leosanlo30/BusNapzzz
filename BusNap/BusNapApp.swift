import SwiftUI
import AppIntents
import WidgetKit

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
        // B12: Siri y Atajos inician un viaje guardado.
        TripIntentRouter.shared.register { viewModel.startFavorite(id: $0) }
        TripIntentRouter.shared.registerEnd { viewModel.endTripWithUndo() }
        SharedTrips.save(viewModel.sharedFavorites)
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(ThemeManager.shared)
                .tint(.link)
                .task { ThemeManager.shared.activate() }
                .onChange(of: viewModel.savedFavorites) {
                    BusNapShortcuts.updateAppShortcutParameters()
                    SharedTrips.save(viewModel.sharedFavorites)
                    WidgetCenter.shared.reloadTimelines(ofKind: SharedTrips.widgetKind)
                }
                // B21: el widget dice a qué hora suena mientras hay viaje.
                .onChange(of: viewModel.sharedTrip, initial: true) { _, trip in
                    SharedTrips.save(trip: trip)
                    WidgetCenter.shared.reloadTimelines(ofKind: SharedTrips.widgetKind)
                }
                // B8: la Live Activity sigue al viaje.
                .onChange(of: viewModel.activityState, initial: true) { _, state in
                    TripActivityController.shared.sync(place: viewModel.activityPlaceName, alarmTitle: viewModel.wakeTitle, state: state)
                }
                .onChange(of: viewModel.isTripActive) { _, active in
                    if active { donateTrip() }
                }
                .onChange(of: scenePhase) { _, newPhase in
                    viewModel.handleScenePhase(newPhase)
                    if newPhase == .active { refreshWidgetPresence() }
                }
                .task { refreshWidgetPresence() }
        }
    }

    /// B21: si ya hay un widget puesto, no se explica cómo ponerlo.
    private func refreshWidgetPresence() {
        let viewModel = viewModel
        WidgetCenter.shared.getCurrentConfigurations { result in
            let installed = (try? result.get())?.contains { $0.kind == SharedTrips.widgetKind } ?? false
            Task { @MainActor in viewModel.hasTripsWidget = installed }
        }
    }

    /// B12: cada viaje a un lugar guardado le enseña a iOS cuándo sugerirlo.
    private func donateTrip() {
        guard let destination = viewModel.selectedDestination,
              let favorite = viewModel.savedFavorites.first(where: { $0.isSamePlace(as: destination) }) else { return }
        let intent = StartTripIntent(favorite: FavoriteEntity(favorite))
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if DemoLaunch.mode == "credits" {
            NavigationStack { CreditsView() }
        } else if DemoLaunch.mode == "widgets" {
            WidgetGallery()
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
