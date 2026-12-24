//
//  RideDetectionTests.swift
//  BusNapTests
//
//  Si te subes a otro camión que también llega, BusNap lo nota por tus
//  últimas posiciones y el aviso por paradas sigue a ese camión.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct RideDetectionTests {

    private let origin = TransitFixture.coordinate(0, north: -30)
    /// 40 m al sur de la parada E. R1 llega; R3 (220 m al norte) también.
    private let nearE = TransitFixture.coordinate(4, north: -40)
    private let far = Destination(name: "Subida 2", latitude: 21.012, longitude: TransitFixture.lon(5))
    private let network = TransitFixture.network

    /// Sobre la R3, a `meters` de "Norte 0".
    private func onR3(_ meters: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 21.0 + 220 / 110_540,
                               longitude: TransitFixture.lonA + meters / (111_320 * cos(21.0 * .pi / 180)))
    }

    private func onR1(_ meters: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lonA + meters / (111_320 * cos(21.0 * .pi / 180)))
    }

    // MARK: Planificador

    @Test("Por tus últimas posiciones sabe en qué camión vas y dónde bajarte")
    func detectsRide() throws {
        let ride = try #require(RoutePlanner.ride(along: [onR3(100), onR3(200), onR3(300)], to: nearE, in: network))
        #expect(ride.route.name == "R3")
        #expect(ride.alight.name == "Norte 4")
    }

    @Test("En sentido contrario a la ruta no cuenta")
    func wrongDirection() {
        #expect(RoutePlanner.ride(along: [onR3(300), onR3(200), onR3(100)], to: nearE, in: network) == nil)
    }

    @Test("Sin avanzar sobre la línea no se sabe en qué camión vas")
    func notEnoughEvidence() {
        #expect(RoutePlanner.ride(along: [onR3(100), onR3(120), onR3(140)], to: nearE, in: network) == nil)
    }

    @Test("Si ese camión deja donde tomas el siguiente, el resto del viaje se conserva")
    func replansUntilNextBus() throws {
        let r3 = RoutePlanner.options(from: origin, to: nearE, in: network)[1]
        let r2 = RoutePlanner.journeys(from: origin, to: far.coordinate, in: network)[0].legs[1]
        let plan = Journey(legs: [r3, r2])

        let replanned = try #require(RoutePlanner.replan(plan, after: 0, track: [onR1(300), onR1(500), onR1(700)],
                                                         destination: far.coordinate, in: network)).journey

        #expect(replanned.legs.map(\.route.name) == ["R1", "R2"])
        #expect(replanned.legs[0].alight.name == "Parada F")
        #expect(replanned.legs[1].walkToBoard < 40)
    }

    @Test("Si vas en el camión de otra opción sugerida, se cambia a esa opción completa")
    func switchesToAlternative() throws {
        let options = RoutePlanner.journeys(from: origin, to: nearE, in: network)
        #expect(options.map(\.first.route.name) == ["R1", "R3"])

        let replanned = try #require(RoutePlanner.replan(options[0], after: 0, alternatives: options,
                                                         track: [onR3(100), onR3(200), onR3(300)],
                                                         destination: nearE, in: network))

        #expect(replanned.journey == options[1])
        #expect(replanned.leg == 0)
    }

    @Test("Si ese camión no te acerca, se queda la ruta que tenías")
    func keepsPlanWhenRideDoesNotHelp() {
        let plan = RoutePlanner.journeys(from: origin, to: far.coordinate, in: network)[0]
        #expect(RoutePlanner.replan(plan, after: 0, track: [onR3(100), onR3(200), onR3(300)],
                                    destination: far.coordinate, in: network) == nil)
    }

    // MARK: Tramos cortos

    @Test("En un tramo de 2 paradas, \"2 paradas antes\" no suena al subir: suena al pasar la primera")
    func shortLegWakesAfterFirstStop() throws {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        let r3 = RoutePlanner.options(from: origin, to: nearE, in: network)[1]
        #expect(r3.route.name == "R3" && r3.stopCount == 2)
        #expect(r3.wakeStops(2) == 1)
        #expect(r3.wakeStops(1) == 1)

        engine.startTrip(to: Destination(name: "E", latitude: nearE.latitude, longitude: nearE.longitude),
                         leadTime: .fiveMinutes, journey: Journey(legs: [r3]), stopsBefore: 2)

        #expect(env.geofence.monitoredRadius == r3.wakeRadius(stopsBefore: 1))
        #expect(engine.activeTrip?.stopsPhrase("Norte 4") == "Bajas en la siguiente: Norte 4.")
    }

    @Test("En la R3 con 2 paradas antes: subiendo no suena; pasando Norte 2, sí")
    func shortLegOnBoard() async {
        let env = TestEnvironment()
        env.settings.stopsBefore = 2
        let viewModel = await activeViewModel(env)
        for meters in [100.0, 200, 300] {
            env.location.simulateLocation(at: onR3(meters), distanceToDestination: 1_500 - meters, speed: 8)
        }
        await waitUntil { viewModel.selectedJourney?.first.route.name == "R3" }
        env.location.simulateLocation(at: onR3(450), distanceToDestination: 1_050, speed: 8)
        #expect(!viewModel.showsWakeScreen, "Acabas de subir: todavía no")

        env.location.simulateLocation(at: onR3(900), distanceToDestination: 800, speed: 8)
        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.wakeTitle == "Bájate en la siguiente")
    }

    // MARK: Motor

    @Test("Con la ruta nueva, la geocerca pasa a su parada de bajada")
    func engineReplacesJourney() throws {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        let plan = RoutePlanner.journeys(from: origin, to: nearE, in: network)[0]
        engine.startTrip(to: Destination(name: "E", latitude: nearE.latitude, longitude: nearE.longitude),
                         leadTime: .fiveMinutes, journey: plan, stopsBefore: 1)
        let ride = try #require(RoutePlanner.ride(along: [onR3(100), onR3(200), onR3(300)], to: nearE, in: network))

        engine.replaceJourney(Journey(legs: [ride]))

        #expect(engine.activeTrip?.journey?.first.route.name == "R3")
        #expect(env.tripStore.trip?.journey?.first.route.name == "R3")
        #expect(env.geofence.monitoredIdentifier == engine.activeTrip?.regionIdentifier)
        #expect(env.geofence.monitoredRadius == ride.wakeRadius(stopsBefore: 1))
    }

    // MARK: Pantalla del viaje

    private func activeViewModel(_ env: TestEnvironment) async -> MapDashboardViewModel {
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(transitPlanner: TransitDirectory(network: network))
        viewModel.updateDestination(Destination(name: "E", latitude: nearE.latitude, longitude: nearE.longitude))
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()
        return viewModel
    }

    @Test("Si tomas otro camión que también llega, el aviso sigue a ese")
    func followsOtherBus() async {
        let env = TestEnvironment()
        env.settings.stopsBefore = 1
        let viewModel = await activeViewModel(env)
        #expect(viewModel.selectedJourney?.first.route.name == "R1")

        for meters in [100.0, 200, 300] {
            env.location.simulateLocation(at: onR3(meters), distanceToDestination: 1_500 - meters, speed: 8)
        }
        await waitUntil { viewModel.selectedJourney?.first.route.name == "R3" }
        #expect(viewModel.selectedJourney?.first.route.name == "R3")
        #expect(!viewModel.showsWakeScreen)

        // Pasando "Norte 2": la siguiente es la tuya.
        env.location.simulateLocation(at: onR3(900), distanceToDestination: 800, speed: 8)
        #expect(viewModel.showsWakeScreen)
    }

    @Test("Caminando junto a otra ruta no cambia el plan")
    func walkingKeepsPlan() async {
        let env = TestEnvironment()
        let viewModel = await activeViewModel(env)

        for meters in [100.0, 200, 300] {
            env.location.simulateLocation(at: onR3(meters), distanceToDestination: 1_500 - meters, speed: 1.3)
        }
        try? await Task.sleep(for: .milliseconds(150))

        #expect(viewModel.selectedJourney?.first.route.name == "R1")
    }
}
