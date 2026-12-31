//
//  TripTicketTests.swift
//  BusNapTests
//
//  "Tu boleto": qué dice al llegar y qué se guarda.
//

import SwiftUI
import Testing
@testable import BusNap

@MainActor
struct TripTicketTests {
    private let r64 = RouteTag(name: "R64", color: "B45C18", textColor: "000000")
    private let date = Date(timeIntervalSince1970: 1_798_650_000)

    private func stop(_ name: String, _ latitude: Double) -> BusStop {
        BusStop(id: name, name: name, code: "", latitude: latitude, longitude: -89.62, routeNames: ["R64"])
    }

    private func journey(learned: LearnedRide? = nil) -> Journey {
        let route = TransitNetwork.Route(name: "R64", longName: "", color: "B45C18", textColor: "000000")
        var leg = RouteOption(id: "R64", route: route, headsign: "", board: stop("TAME 68", 20.96), alight: stop("Walmart", 20.98),
                              walkToBoard: 100, walkFromAlight: 0, stopCount: 6, ridePath: [], rideStops: [],
                              rideStopAlongs: [], rideAlongs: [])
        leg.learned = learned
        return Journey(legs: [leg])
    }

    @Test("Al llegar dice la ruta, dónde subiste, dónde bajaste y cuánto viajaste")
    func arrivalTicket() {
        let trip = FinishedTrip(date: date, minutes: 72, routes: [r64])
        let ticket = TripTicket(trip, journey: journey(), milestone: nil)
        #expect(ticket.board == "TAME 68")
        #expect(ticket.alight == "Walmart")
        #expect(ticket.duration == "1 h 12 min")
        #expect(ticket.caption == "de viaje tranquilo")
        #expect(ticket.spoken.contains("Subiste en TAME 68. Bajaste en Walmart. 1 h 12 min de viaje tranquilo"))
    }

    @Test("El boleto que se queda no dice dónde subes ni dónde bajas")
    func keptTicketHidesStops() {
        let trip = FinishedTrip(date: date, minutes: 27, routes: [r64])
        let kept = TripTicket(trip: trip)
        #expect(kept.board == nil && kept.alight == nil)
        #expect(!kept.spoken.contains("Subiste") && !kept.spoken.contains("Bajaste"))
        #expect(TripTicket(trip, journey: journey(), milestone: 300).spoken.hasSuffix("5 horas de viaje tranquilo."))
    }

    @Test("Lo guardado lleva la ruta y nunca las paradas")
    func storedTripHasNoPlace() throws {
        let data = try JSONEncoder().encode(FinishedTrip(date: date, minutes: 27, routes: [r64]))
        let keys = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys
        #expect(Set(keys) == ["date", "minutes", "missed", "routes"])
    }

    @Test("Los viajes guardados antes de los boletos se siguen leyendo")
    func oldLogStillLoads() throws {
        let old = Data(#"[{"date":788918400,"minutes":27,"missed":false}]"#.utf8)
        let trip = try #require(JSONDecoder().decode([FinishedTrip].self, from: old).first)
        #expect(trip.minutes == 27)
        #expect(trip.routes == nil)
        #expect(TripTicket(trip: trip).fallbackTitle == "Viaje")
    }

    @Test("Si te pasaste, a pie o sin ruta, el boleto no presume ni inventa")
    func honestTicket() {
        #expect(TripTicket(trip: FinishedTrip(date: date, minutes: 30, missed: true)).caption == "de viaje")
        #expect(TripTicket(trip: FinishedTrip(date: date, minutes: 12, onFoot: true)).fallbackTitle == "A pie")
        #expect(TripTicket(trip: FinishedTrip(date: date, minutes: 0)).duration == "< 1 min")
    }

    @Test("En la ventana el número manda y la unidad lo acompaña", arguments: [("27 min", 4), ("1 h 12 min", 8), ("< 1 min", 6)])
    func figureText(duration: String, runs: Int) {
        let text = TripTicketView.figureText(duration)
        #expect(String(text.characters) == duration)
        #expect(text.runs.count <= runs)
        #expect(text.runs.allSatisfy { $0.font != nil })
    }

    @Test("Por la ventana se ve el cielo de la hora en que llegaste", arguments: [
        (4, TicketSky.night), (5, .dawn), (7, .dawn), (8, .day), (16, .day), (17, .dusk), (18, .dusk), (19, .night), (23, .night)
    ])
    func skyByHour(hour: Int, sky: TicketSky) throws {
        let arrival = try #require(Calendar.current.date(bySettingHour: hour, minute: 30, second: 0, of: date))
        #expect(TripTicket(trip: FinishedTrip(date: arrival, minutes: 20)).sky == sky)
    }

    @Test("El boleto nunca empuja \"Listo\" fuera de la pantalla")
    func ticketFitsArrival() {
        #expect(WakeHero.fitsTicket(height: 814, typeSize: .xxxLarge, hasMilestone: true), "iPhone 11")
        #expect(WakeHero.fitsTicket(height: 728, typeSize: .large, hasMilestone: false), "iPhone mini")
        #expect(!WakeHero.fitsTicket(height: 728, typeSize: .xxxLarge, hasMilestone: false))
        #expect(!WakeHero.fitsTicket(height: 728, typeSize: .large, hasMilestone: true))
        #expect(!WakeHero.fitsTicket(height: 647, typeSize: .large, hasMilestone: false), "iPhone SE")
    }

    @Test("Tus boletos salen del más nuevo al más viejo")
    func newestFirst() throws {
        let trips = [FinishedTrip(date: date, minutes: 20), FinishedTrip(date: date.addingTimeInterval(3_600), minutes: 30)]
        let week = try #require(TripWeek(trips, now: date.addingTimeInterval(7_200)))
        #expect(week.log.map(\.minutes) == [30, 20])
    }

    @Test("Cada llegada trae su boleto")
    func arrivalPrintsTicket() throws {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278))
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)
        viewModel.completeArrival()
        let ticket = try #require(viewModel.arrival?.ticket)
        #expect(ticket.trip == env.tripLog.trips.last)
        #expect(ticket.board == nil, "Sin ruta conocida no se inventa una parada")
    }

    @Test("La hora va sin a.m. ni p.m., como la escribe cada región")
    func clockTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let five = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 17, minute: 5)))
        #expect(five.clockTime(locale: Locale(identifier: "en_US")) == "5:05")
        #expect(five.clockTime(locale: Locale(identifier: "es_MX")) == "5:05")
        #expect(five.clockTime(locale: Locale(identifier: "es_ES")) == "17:05")
    }
}
