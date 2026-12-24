//
//  DeleteFavoriteTests.swift
//  BusNapTests
//
//  Borrar un viaje guardado desde "Mis viajes", con unos segundos para deshacer.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct DeleteFavoriteTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)
    private let trabajo = Destination(name: "Trabajo", latitude: 20.985623, longitude: -89.616544)
    private let escuela = Destination(name: "Escuela", latitude: 21.01, longitude: -89.62)

    private func seeded(_ env: TestEnvironment? = nil) -> MapDashboardViewModel {
        let viewModel = (env ?? TestEnvironment()).makeViewModel()
        for (place, icon) in [(casa, "house.fill"), (trabajo, "briefcase.fill"), (escuela, "graduationcap.fill")] {
            viewModel.updateDestination(place)
            viewModel.saveFavorite(icon: icon)
            viewModel.clearDestination()
        }
        return viewModel
    }

    @Test("Borrar un viaje lo quita de la lista y avisa cuál fue")
    func deleteRemoves() {
        let viewModel = seeded()

        viewModel.deleteFavorite(viewModel.savedFavorites[1])

        #expect(viewModel.savedFavorites.map(\.name) == ["Casa", "Escuela"])
        #expect(viewModel.deletedFavoriteName == "Trabajo")
        #expect(viewModel.sharedFavorites.map(\.name) == ["Casa", "Escuela"])
    }

    @Test("Deshacer lo devuelve a su lugar, con su ícono y color")
    func undoRestoresInPlace() {
        let viewModel = seeded()
        viewModel.setColor(.ciruela, for: viewModel.savedFavorites[1])

        viewModel.deleteFavorite(viewModel.savedFavorites[1])
        viewModel.undoDeleteFavorite()

        #expect(viewModel.savedFavorites.map(\.name) == ["Casa", "Trabajo", "Escuela"])
        #expect(viewModel.savedFavorites[1].icon == "briefcase.fill")
        #expect(viewModel.savedFavorites[1].tripColor == .ciruela)
        #expect(viewModel.deletedFavoriteName == nil)
    }

    @Test("Borrar queda guardado al volver a abrir la app")
    func deletePersists() {
        let env = TestEnvironment()
        let viewModel = seeded(env)

        viewModel.deleteFavorite(viewModel.savedFavorites[0])

        let reopened = env.makeViewModel()
        reopened.loadFavorites()
        #expect(reopened.savedFavorites.map(\.name) == ["Trabajo", "Escuela"])
    }

    @Test("Deshacer después de cerrar el aviso no hace nada")
    func undoAfterDismissIsIgnored() {
        let viewModel = seeded()

        viewModel.deleteFavorite(viewModel.savedFavorites[0])
        viewModel.dismissDeletedFavorite()
        viewModel.undoDeleteFavorite()

        #expect(viewModel.savedFavorites.map(\.name) == ["Trabajo", "Escuela"])
    }

    @Test("Con 5 guardados, borrar uno deja guardar otro")
    func deleteFreesASlot() {
        let viewModel = seeded()
        for index in 0..<2 {
            viewModel.updateDestination(Destination(name: "Extra \(index)", latitude: 21.1 + Double(index) / 100, longitude: -89.7))
            viewModel.saveFavorite(icon: "star.fill")
            viewModel.clearDestination()
        }
        #expect(viewModel.canSaveFavorite == false)

        viewModel.deleteFavorite(viewModel.savedFavorites[0])

        #expect(viewModel.canSaveFavorite)
    }
}
