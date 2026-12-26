//
//  HomeWeekTests.swift
//  BusNapTests
//
//  "Tu semana", "Vas seguido" y recientes que se reconocen.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct HomeWeekTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Merida")!
        return calendar
    }

    /// Diciembre de 2026: el lunes 21 empieza la semana y el domingo 27 la termina.
    private func day(_ day: Int, _ hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test("La semana va de lunes a domingo y cuenta los viajes de cada día")
    func countsPerDay() throws {
        let log = [FinishedTrip(date: day(20), minutes: 99), FinishedTrip(date: day(21), minutes: 27),
                   FinishedTrip(date: day(21, 18), minutes: 33), FinishedTrip(date: day(27, 23), minutes: 100)]
        let week = try #require(TripWeek(log, now: day(25), calendar: calendar))
        #expect(week.days.map(\.trips) == [2, 0, 0, 0, 0, 0, 1])
        #expect(week.title == "Tu semana")
        #expect(week.headline == "3 viajes tranquilos")
        #expect(week.detail == "2 h 40 min, sin pasarte de parada")
        #expect(week.spokenDays == "lunes, 2; domingo, 1")
    }

    @Test("Sin viajes esta semana queda la pasada; sin ninguno, nada")
    func fallsBackToLastWeek() throws {
        let last = try #require(TripWeek([FinishedTrip(date: day(16), minutes: 20)], now: day(21), calendar: calendar))
        #expect(last.title == "Tu semana pasada")
        #expect(last.headline == "1 viaje tranquilo")
        #expect(TripWeek([FinishedTrip(date: day(10), minutes: 20)], now: day(21), calendar: calendar) == nil)
        #expect(TripWeek([], now: day(21), calendar: calendar) == nil)
    }

    @Test("Si te pasaste de parada, la semana no presume")
    func missedIsNotCalm() throws {
        let log = [FinishedTrip(date: day(21), minutes: 30), FinishedTrip(date: day(22), minutes: 30, missed: true)]
        let week = try #require(TripWeek(log, now: day(25), calendar: calendar))
        #expect(week.headline == "2 viajes")
        #expect(week.detail == "1 h de camino")
    }

    @Test("Cada llegada entra una vez a la semana")
    func arrivalIsLogged() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278))
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)
        viewModel.completeArrival()
        viewModel.finishArrival()
        #expect(env.tripLog.trips.count == 1)
        #expect(viewModel.week?.trips == 1)
    }

    private let walmart = Destination(name: "Walmart", latitude: 20.985623, longitude: -89.616544)

    private func stop(_ name: String, _ latitude: Double, _ longitude: Double, _ routes: [String]) -> BusStop {
        BusStop(id: name, name: name, code: "", latitude: latitude, longitude: longitude, routeNames: routes)
    }

    @Test("Un reciente dice qué es: rutas de la parada, o qué parada queda cerca")
    func recentContext() {
        let here = RecentPlace(walmart, stop: stop("Walmart", 20.985623, -89.616544, ["R64", "R68", "R702"]), visits: 0)
        #expect(here.icon == "bus.fill")
        #expect(here.subtitle == "Pasan R64, R68 y R702")

        let postal = RecentPlace(Destination(name: "97302", latitude: 21.0, longitude: -89.6),
                                 stop: stop("Av. La Rejoyada", 21.009, -89.6, ["R808"]), visits: 0)
        #expect(postal.title == "Código postal 97302")
        #expect(postal.subtitle == "A 1 km de Av. La Rejoyada")

        #expect(RecentPlace.routesLine(["R78"]) == "Pasa la R78")
        #expect(RecentPlace.routesLine(["R78", "R82", "R10002"]) == "Pasan R78 y R82")
        #expect(RecentPlace.routesLine(["R1", "R2", "R3", "R4"]) == "Pasan R1, R2, R3 y más")
    }

    @Test("Dos paradas del mismo lugar salen una vez")
    func sameNameNearbyIsOne() {
        let env = TestEnvironment()
        let across = Destination(name: "Walmart", latitude: 20.985902, longitude: -89.616450)
        env.preferences.recentStorage = [walmart, across, Destination(name: "Centro", latitude: 20.9674, longitude: -89.6237)]
        #expect(env.makeViewModel().recentDestinations.map(\.name) == ["Walmart", "Centro"])
    }

    @Test("Borrar recientes deja los de Vas seguido y se puede deshacer")
    func clearRecentsAndUndo() {
        let env = TestEnvironment()
        let centro = Destination(name: "Centro", latitude: 20.9674, longitude: -89.6237)
        let crit = Destination(name: "CRIT", latitude: 21.03, longitude: -89.66)
        env.preferences.recentStorage = [walmart, centro, crit]
        let viewModel = env.makeViewModel()

        viewModel.clearRecents(keeping: [walmart])
        #expect(env.preferences.recentStorage == [walmart])
        viewModel.undoClearRecents()
        #expect(env.preferences.recentStorage == [walmart, centro, crit])

        viewModel.clearRecents()
        #expect(env.preferences.recentStorage.isEmpty)
        viewModel.dismissClearedRecents()
        viewModel.undoClearRecents()
        #expect(viewModel.recentDestinations.isEmpty)
    }

    @Test("Con tres viajes vas seguido, y la estrella lo guarda con deshacer")
    func starSavesFrequentPlace() {
        let env = TestEnvironment()
        env.preferences.recentStorage = [walmart]
        env.arrivalFeedback.save(PlaceFeedback(trips: 3), for: walmart)
        let viewModel = env.makeViewModel()
        #expect(viewModel.recentPlaces.first?.isFrequent == true)

        viewModel.starRecent(walmart)
        #expect(viewModel.savedFavorites.map(\.name) == ["Walmart"])
        #expect(viewModel.recentPlaces.isEmpty)

        viewModel.undoStarRecent()
        #expect(viewModel.savedFavorites.isEmpty)
        #expect(viewModel.recentPlaces.count == 1)
    }
}
