//
//  FavoriteSetupTests.swift
//  BusNapTests
//
//  B9: "Tus viajes de siempre", 1 de 3. B13: sugerencia según la hora.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct FavoriteSetupTests {

    private let walmart = Destination(name: "Walmart Paseo de Montejo", latitude: 20.985623, longitude: -89.616544)
    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)

    private func save(_ destination: Destination, icon: String, in viewModel: MapDashboardViewModel) {
        viewModel.updateDestination(destination)
        viewModel.saveFavorite(icon: icon)
        viewModel.clearDestination()
    }

    // MARK: - B9

    @Test("Con Casa guardada: Casa lista, faltan Trabajo y Escuela")
    func slotsAfterHome() {
        let viewModel = TestEnvironment().makeViewModel()
        save(casa, icon: "house.fill", in: viewModel)

        let slots = viewModel.favoriteSlots
        #expect(slots.map(\.label) == ["Casa", "Trabajo", "Escuela"])
        #expect(slots.map { $0.favorite != nil } == [true, false, false])
        #expect(viewModel.showsFavoriteSetup)
    }

    @Test("Cualquier favorito cuenta, aunque no sea de los sugeridos")
    func anyFavoriteCounts() {
        let viewModel = TestEnvironment().makeViewModel()
        save(Destination(name: "Gimnasio", latitude: 21.0, longitude: -89.6), icon: "dumbbell.fill", in: viewModel)

        #expect(viewModel.favoriteSlots.map(\.label) == ["Gimnasio", "Casa", "Trabajo"])
        #expect(viewModel.favoriteSlots.filter { $0.favorite != nil }.count == 1)
    }

    @Test("Tocar 'Trabajo' y elegir un lugar lo guarda como Trabajo")
    func preparedSlotSavesFavorite() {
        let viewModel = TestEnvironment().makeViewModel()
        save(casa, icon: "house.fill", in: viewModel)

        viewModel.prepareFavorite(viewModel.favoriteSlots[1])
        viewModel.updateDestination(walmart)

        let trabajo = viewModel.savedFavorites.first { $0.isSamePlace(as: walmart) }
        #expect(trabajo?.name == "Trabajo")
        #expect(trabajo?.icon == "briefcase.fill")
    }

    @Test("Elegir el lugar desde la búsqueda también lo guarda con la etiqueta")
    func preparedSlotFromSearch() async {
        let viewModel = TestEnvironment().makeViewModel()
        save(casa, icon: "house.fill", in: viewModel)
        viewModel.prepareFavorite(viewModel.favoriteSlots[1])
        viewModel.searchText = "Walmart"

        await viewModel.selectSuggestion(.point(walmart))

        #expect(viewModel.savedFavorites.first { $0.isSamePlace(as: walmart) }?.name == "Trabajo")
    }

    @Test("Al completar 3 se celebra una vez y la fila no vuelve")
    func completingCelebratesOnce() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        save(casa, icon: "house.fill", in: viewModel)
        save(walmart, icon: "briefcase.fill", in: viewModel)
        save(Destination(name: "Escuela", latitude: 21.0, longitude: -89.6), icon: "graduationcap.fill", in: viewModel)

        #expect(viewModel.favoriteSetupCompleted)
        viewModel.finishFavoriteSetup()
        viewModel.removeFavorite(casa)

        #expect(!viewModel.showsFavoriteSetup)
        #expect(env.settings.favoriteSetupDone)
    }

    @Test("Se puede ocultar con un toque")
    func hiding() {
        let viewModel = TestEnvironment().makeViewModel()
        save(casa, icon: "house.fill", in: viewModel)

        viewModel.finishFavoriteSetup()

        #expect(!viewModel.showsFavoriteSetup)
    }

    // MARK: - Máximo 5

    private func place(_ index: Int) -> Destination {
        Destination(name: "Lugar \(index)", latitude: 21.0 + Double(index) * 0.01, longitude: -89.6)
    }

    @Test("Se guardan como mucho 5 viajes")
    func atMostFiveFavorites() {
        let viewModel = TestEnvironment().makeViewModel()
        for index in 1...5 { save(place(index), icon: "star.fill", in: viewModel) }

        viewModel.updateDestination(place(6))
        #expect(!viewModel.canSaveFavorite)
        viewModel.saveFavorite(icon: "star.fill")

        #expect(viewModel.savedFavorites.count == 5)
        #expect(!viewModel.savedFavorites.contains { $0.isSamePlace(as: place(6)) })
    }

    @Test("Con 5, uno ya guardado se puede cambiar")
    func fullCanStillEdit() {
        let viewModel = TestEnvironment().makeViewModel()
        for index in 1...5 { save(place(index), icon: "star.fill", in: viewModel) }

        viewModel.updateDestination(place(2))
        #expect(viewModel.canSaveFavorite)
        viewModel.saveFavorite(icon: "house.fill")

        #expect(viewModel.savedFavorites.first { $0.isSamePlace(as: place(2)) }?.icon == "house.fill")
    }

    // MARK: - B13

    private func day(_ daysAgo: Int, at hour: Int, _ minute: Int, from now: Date) -> Date {
        let start = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: start)!
    }

    @Test("Tres viajes a la misma hora (±45 min) en 2 semanas: es la hora de siempre")
    func usualTime() {
        let now = Calendar.current.date(bySettingHour: 18, minute: 20, second: 0, of: .now)!
        let starts = [day(1, at: 18, 40, from: now), day(3, at: 18, 5, from: now), day(8, at: 18, 50, from: now)]

        #expect(HabitualTripPolicy.isUsualTime(starts, now: now))
        #expect(!HabitualTripPolicy.isUsualTime(starts, now: now.addingTimeInterval(2 * 3_600)))
        // Uno fuera de las 2 semanas no cuenta.
        let old = [day(1, at: 18, 40, from: now), day(3, at: 18, 5, from: now), day(20, at: 18, 30, from: now)]
        #expect(!HabitualTripPolicy.isUsualTime(old, now: now))
    }

    @Test("Medianoche no rompe la cuenta")
    func aroundMidnight() {
        let now = Calendar.current.date(bySettingHour: 23, minute: 50, second: 0, of: .now)!
        let starts = [day(1, at: 0, 10, from: now), day(2, at: 23, 30, from: now), day(4, at: 0, 20, from: now)]

        #expect(HabitualTripPolicy.isUsualTime(starts, now: now))
    }

    @Test("La sugerencia elige el favorito de esta hora")
    func timelySuggestion() {
        let env = TestEnvironment()
        let now = Date.now
        for days in [1, 2, 5] {
            env.tripHistory.recordStart(Calendar.current.date(byAdding: .day, value: -days, to: now)!, for: casa)
        }
        let viewModel = env.makeViewModel()
        save(casa, icon: "house.fill", in: viewModel)
        save(walmart, icon: "briefcase.fill", in: viewModel)

        #expect(viewModel.timelyFavorite(now: now)?.isSamePlace(as: casa) == true)
        #expect(viewModel.timelyFavorite(now: now.addingTimeInterval(3 * 3_600)) == nil)
    }
}
