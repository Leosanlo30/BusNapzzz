//
//  ShortcutTests.swift
//  BusNapTests
//
//  B12: "Despiértame en Casa con BusNap". Siri, Atajos y Spotlight inician
//  un viaje guardado igual que el botón "Iniciar".
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct ShortcutTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278, icon: "house.fill")

    private func saved(_ env: TestEnvironment) -> MapDashboardViewModel {
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(casa)
        viewModel.saveFavorite(icon: "house.fill")
        viewModel.clearDestination()
        return viewModel
    }

    @Test("Un viaje guardado se vuelve una opción del atajo")
    func entityFromFavorite() {
        let entity = FavoriteEntity(casa)
        #expect(entity.id == PlaceFeedback.key(for: casa))
        #expect(entity.name == "Casa")
        #expect(entity.icon == "house.fill")
    }

    @Test("El atajo inicia el viaje como 'Iniciar'")
    func shortcutStartsTrip() {
        let env = TestEnvironment()
        let viewModel = saved(env)

        viewModel.startFavorite(id: PlaceFeedback.key(for: casa))

        #expect(viewModel.isTripActive)
        #expect(viewModel.selectedDestination?.isSamePlace(as: casa) == true)
    }

    @Test("Un viaje que ya no existe no inicia nada")
    func unknownFavorite() {
        let viewModel = saved(TestEnvironment())

        viewModel.startFavorite(id: "0.0000,0.0000")

        #expect(!viewModel.isTripActive)
    }

    @Test("Si la app aún no está lista, el atajo espera y después inicia")
    func routerKeepsPendingStart() {
        let router = TripIntentRouter()
        var started: [String] = []

        router.start(favoriteID: "casa")
        router.register { started.append($0) }
        router.start(favoriteID: "trabajo")

        #expect(started == ["casa", "trabajo"])
    }
}
