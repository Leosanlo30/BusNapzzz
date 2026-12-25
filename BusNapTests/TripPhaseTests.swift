//
//  TripPhaseTests.swift
//  BusNapTests
//
//  La app no dice "ya puedes dormir" mientras caminas o esperas el camión.
//

import CoreLocation
import Testing
@testable import BusNap

struct TripPhaseTests {
    /// Una ruta de 3 km hacia el norte, con parada cada 500 m.
    private static let leg: RouteOption = {
        let points = (0...6).map { RouteCoordinate(latitude: 20.95 + Double($0) * 0.0045, longitude: -89.62) }
        let stops = points.enumerated().map { index, point in
            BusStop(id: "\(index)", name: "Parada \(index)", code: "", latitude: point.latitude,
                    longitude: point.longitude, routeNames: [])
        }
        let alongs = (0...6).map { Double($0) * 500 }
        return RouteOption(id: "R1", route: .init(name: "R1", longName: "", color: "AA0000", textColor: "FFFFFF"), headsign: "Norte",
                           board: stops[0], alight: stops[6], walkToBoard: 200, walkFromAlight: 0, stopCount: 6,
                           ridePath: points, rideStops: Array(stops.dropFirst()),
                           rideStopAlongs: Array(alongs.dropFirst()), rideAlongs: alongs)
    }()

    private func phase(_ latitude: Double, _ longitude: Double = -89.62, boarded: Bool = false,
                       near: Bool = false, lost: Bool = false) -> TripPhase {
        .now(at: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), leg: Self.leg,
             hasBoarded: boarded, isNear: near, isGPSLost: lost)
    }

    @Test("A 400 m de la parada, caminas")
    func walking() {
        #expect(phase(20.9464) == .walk(stop: Self.leg.board.displayName, route: "R1"))
    }

    @Test("En la parada, esperas tu ruta")
    func waiting() {
        #expect(phase(20.95) == .wait(route: "R1"))
    }

    @Test("Ya avanzando sobre la ruta, puedes dormir")
    func riding() {
        #expect(phase(20.96) == .ride)
    }

    @Test("Una vez arriba, un desvío no te manda a caminar")
    func detourKeepsRiding() {
        #expect(phase(20.952, -89.625, boarded: true) == .ride)
    }

    @Test("Muy lejos de la parada no se inventa que caminas")
    func farAway() {
        #expect(phase(20.90) == .ride)
    }

    @Test("Sin ruta del camión no hay nada que esperar")
    func withoutRoute() {
        #expect(TripPhase.now(at: nil, leg: nil, hasBoarded: false, isNear: false, isGPSLost: false) == .ride)
    }

    @Test("Cerca de bajar se avisa, y el GPS perdido manda sobre todo")
    func priorities() {
        #expect(phase(20.975, near: true) == .near)
        #expect(phase(20.975, near: true, lost: true) == .gpsLost)
    }
}
