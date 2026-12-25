//
//  LiveActivityTests.swift
//  BusNapTests
//
//  B8: lo que muestra la Live Activity en cada momento del viaje.
//  B21: lo que la app comparte con el widget.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct LiveActivityTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278, icon: "house.fill")

    private func riding(_ env: TestEnvironment) -> MapDashboardViewModel {
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(casa)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 2_200)
        return viewModel
    }

    @Test("Sin viaje no hay actividad")
    func noTripNoActivity() {
        #expect(TestEnvironment().makeViewModel().activityState == nil)
    }

    @Test("En camino: la distancia y la fase de descanso")
    func ridingState() {
        let env = TestEnvironment()
        let state = riding(env).activityState

        #expect(state?.phase == .riding)
        #expect(state?.distanceText == env.settings.formattedDistance(2_200))
    }

    @Test("Al sonar, la actividad pasa a 'Bájate en la siguiente'")
    func alarmState() {
        let env = TestEnvironment()
        let viewModel = riding(env)

        env.location.simulateLocation(distanceToDestination: 50)

        #expect(viewModel.activityState?.phase == .alarm)
    }

    @Test("Al deslizar, 'Llegaste'")
    func arrivedState() {
        let env = TestEnvironment()
        let viewModel = riding(env)
        env.location.simulateLocation(distanceToDestination: 50)

        viewModel.completeArrival()

        #expect(viewModel.activityState?.phase == .arrived)
    }

    @Test("El widget recibe los viajes guardados con la misma clave que Siri")
    func sharedFavorites() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(casa)
        viewModel.saveFavorite(icon: "house.fill")

        let shared = viewModel.sharedFavorites
        #expect(shared.map(\.id) == [PlaceFeedback.key(for: casa)])
        #expect(shared.first?.name == "Casa")
        #expect(shared.first?.id == FavoriteEntity(casa).id)
        // Como en "Mis viajes": su color y lo que la app recuerda.
        #expect(shared.first?.color == TripColor.coral.rawValue)
        #expect(shared.first?.summary == "Te aviso 5 min antes")
    }

    @Test("Si se pierde el GPS, la actividad lo dice")
    func gpsLostState() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(50))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()

        await waitUntil { viewModel.activityState?.isGPSLost == true }

        #expect(viewModel.activityState?.isGPSLost == true)
    }

    @Test("'Terminar viaje' desde la isla llega a la app")
    func routerEndsTrip() {
        let router = TripIntentRouter()
        var ended = 0
        router.end()
        router.registerEnd { ended += 1 }
        router.end()
        #expect(ended == 2)
    }
}
