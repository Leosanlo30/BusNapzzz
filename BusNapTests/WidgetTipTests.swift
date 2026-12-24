//
//  WidgetTipTests.swift
//  BusNapTests
//
//  B21: después de 3 viajes a lugares guardados, una sola vez, cómo poner el
//  widget. No sale si ya está puesto ni junto a "Tus viajes de siempre".
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct WidgetTipTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)

    private func viewModel(trips: Int, env: TestEnvironment? = nil) -> MapDashboardViewModel {
        let env = env ?? TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.settings.favoriteSetupDone = true
        viewModel.updateDestination(casa)
        viewModel.saveFavorite(icon: "house.fill")
        viewModel.clearDestination()
        for day in 0..<trips {
            env.tripHistory.recordStart(.now.addingTimeInterval(-Double(day) * 86_400), for: casa)
        }
        return viewModel
    }

    @Test("Con 3 viajes a Casa aparece la guía del widget")
    func showsAfterThreeTrips() {
        #expect(viewModel(trips: 3).showsWidgetTip)
    }

    @Test("Con 2 viajes todavía no")
    func notBeforeThreeTrips() {
        #expect(viewModel(trips: 2).showsWidgetTip == false)
    }

    @Test("Si ya tiene el widget puesto, no sale")
    func hiddenWhenWidgetInstalled() {
        let viewModel = viewModel(trips: 3)
        viewModel.hasTripsWidget = true
        #expect(viewModel.showsWidgetTip == false)
    }

    @Test("'Entendido' la quita para siempre")
    func dismissIsPermanent() {
        let env = TestEnvironment()
        let viewModel = viewModel(trips: 3, env: env)

        viewModel.dismissWidgetTip()

        #expect(viewModel.showsWidgetTip == false)
        #expect(env.makeViewModel().showsWidgetTip == false)
    }

    @Test("No compite con 'Tus viajes de siempre'")
    func waitsForFavoriteSetup() {
        let viewModel = viewModel(trips: 3)
        viewModel.settings.favoriteSetupDone = false
        #expect(viewModel.showsFavoriteSetup)
        #expect(viewModel.showsWidgetTip == false)
    }
}
