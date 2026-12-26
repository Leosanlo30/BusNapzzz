//
//  QuickStartTests.swift
//  BusNapTests
//
//  B5: iniciar a un toque desde "Mis viajes", viaje habitual y ruta primero.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct QuickStartTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)
    private let trabajo = Destination(name: "Trabajo", latitude: 20.985623, longitude: -89.616544)

    private func days(_ n: Double) -> Date { Date.now.addingTimeInterval(-n * 86_400) }

    /// Guarda `destinations` como favoritos y deja la app en el mapa.
    private func save(_ destinations: [Destination], in viewModel: MapDashboardViewModel) {
        for destination in destinations {
            viewModel.updateDestination(destination)
            viewModel.saveFavorite(icon: "house.fill")
        }
        viewModel.clearDestination()
    }

    // MARK: - Un toque

    @Test("'Iniciar' arranca el viaje al favorito con el aviso que recuerda")
    func quickStartUsesRememberedValues() {
        let env = TestEnvironment()
        env.arrivalFeedback.save(PlaceFeedback(trips: 3, leadTimeMinutes: 6), for: casa)
        let viewModel = env.makeViewModel()

        viewModel.quickStart(casa)

        #expect(viewModel.isTripActive)
        #expect(viewModel.selectedDestination == casa)
        #expect(viewModel.leadTime.minutes == 6)
    }

    @Test("Al iniciar así se ofrece deshacer, y deshacer vuelve al mapa")
    func quickStartCanBeUndone() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()

        viewModel.quickStart(casa)
        #expect(viewModel.quickStartNotice == "Casa")

        viewModel.undoQuickStart()
        #expect(!viewModel.isTripActive)
        #expect(viewModel.quickStartNotice == nil)
        #expect(viewModel.isPlanning)
    }

    @Test("Cada fila dice qué pasará al iniciar")
    func rowSummary() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        #expect(viewModel.planSummary(for: casa) == "Te aviso 5 min antes")

        env.arrivalFeedback.save(PlaceFeedback(trips: 3, leadTimeMinutes: 7), for: casa)
        env.settings.alarmMode = .silent
        #expect(viewModel.planSummary(for: casa) == "Te aviso 7 min antes, sin sonido")
    }

    // MARK: - Viaje habitual

    @Test("Iniciar un viaje lo anota en el historial")
    func startingRecordsHistory() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()

        viewModel.quickStart(casa)

        #expect(env.tripHistory.starts(for: casa).count == 1)
    }

    @Test("3 viajes en 2 semanas hacen habitual un favorito")
    func threeTripsInTwoWeeksIsHabitual() {
        let env = TestEnvironment()
        for day in [1.0, 4, 9] { env.tripHistory.recordStart(days(day), for: casa) }
        env.tripHistory.recordStart(days(2), for: trabajo)
        let viewModel = env.makeViewModel()
        save([trabajo, casa], in: viewModel)

        #expect(viewModel.habitualFavorite?.isSamePlace(as: casa) == true)
    }

    @Test("Con 2 viajes, o con uno de hace más de 2 semanas, no hay habitual")
    func notEnoughRecentTrips() {
        #expect(!HabitualTripPolicy.isHabitual([days(1), days(3)]))
        #expect(!HabitualTripPolicy.isHabitual([days(1), days(3), days(20)]))
        #expect(HabitualTripPolicy.isHabitual([days(1), days(3), days(13)]))
    }

    // MARK: - Búsqueda por número

    @Test("Al escribir un número, primero van las paradas de esa ruta")
    func routeNumberFirst() async {
        let r64 = await StopDirectory().stops(matching: "64", near: nil, nil, limit: 60)
        #expect(r64.count == 60)
        // La parada con el número 64 va antes, como cualquier número de parada exacto.
        #expect(r64.filter { $0.code != "64" }.allSatisfy { $0.routeNames.contains("R64") })
    }

    @Test("Un número de parada exacto sigue yendo primero")
    func exactStopCodeStillFirst() async {
        let stops = await StopDirectory().stops(matching: "2795", near: nil, nil, limit: 5)
        #expect(stops.first?.code == "2795")
    }
}
