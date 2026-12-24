//
//  RouteActivityTests.swift
//  BusNapTests
//
//  Con ruta del Va y Ven, la Live Activity y el widget dicen en qué camión
//  vas y cuántas paradas faltan para que suene, en vez de una hora.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct RouteActivityTests {

    private let origin = TransitFixture.coordinate(0, north: -30)
    /// R1 de A a F, luego R2 de F a "Subida 2".
    private let far = Destination(name: "Subida 2", latitude: 21.012, longitude: TransitFixture.lon(5))
    /// 40 m al sur de E: directo en la R1.
    private let nearE = Destination(name: "E", latitude: 21.0 - 40 / 110_540, longitude: TransitFixture.lon(4))

    private func onR1(_ meters: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lonA + meters / (111_320 * cos(21.0 * .pi / 180)))
    }

    private func riding(_ env: TestEnvironment, to destination: Destination, at meters: Double) async -> MapDashboardViewModel {
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5)),
                                          transitPlanner: TransitDirectory(network: TransitFixture.network))
        viewModel.updateDestination(destination)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()
        env.location.simulateLocation(at: onR1(meters), distanceToDestination: 2_000 - meters)
        return viewModel
    }

    @Test("Directo: el número de ruta, cuántas paradas para bajarte y para que suene")
    func directRide() async throws {
        let env = TestEnvironment()
        let state = try #require(await riding(env, to: nearE, at: 300).activityState)

        #expect(state.route?.name == "R1")
        #expect(state.route?.color == TransitFixture.network.routes[0].color)
        #expect(state.stopsText == "Bajas en 4 paradas")
        #expect(state.alarmStops == 2)
    }

    @Test("Con transbordo: dónde cambias y cuántas paradas para el aviso del cambio")
    func rideWithTransfer() async throws {
        let env = TestEnvironment()
        env.settings.stopsBefore = 1
        let state = try #require(await riding(env, to: far, at: 300).activityState)

        #expect(state.route?.name == "R1")
        #expect(state.stopsText == "Cambias a la R2 en 5 paradas")
        #expect(state.alarmStops == 4)
    }

    @Test("Al sonar en el cambio: cuántas paradas faltan y qué camión tomas")
    func transferAlarm() async throws {
        let env = TestEnvironment()
        let viewModel = await riding(env, to: far, at: 300)

        env.location.simulateLocation(at: onR1(1_300), distanceToDestination: 700)

        let state = try #require(viewModel.activityState)
        let transfer = try #require(viewModel.ringingTransfer)
        #expect(state.phase == .alarm)
        #expect(state.wakeTitle == "Te bajas en 2 paradas")
        #expect(state.stopsText == transfer.instruction)
    }

    @Test("Sin ruta del Va y Ven no hay número de ruta y el aviso sigue en hora")
    func withoutRoute() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278))
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 2_200)

        let state = viewModel.activityState
        #expect(state?.route == nil)
        #expect(state?.stopsText == nil)
        #expect(state?.alarmStops == nil)
    }

    @Test("El widget también recibe la ruta y las paradas para que suene")
    func widgetGetsRoute() async {
        let env = TestEnvironment()
        let trip = await riding(env, to: nearE, at: 300).sharedTrip

        #expect(trip?.route?.name == "R1")
        #expect(trip?.alarmStops == 2)
    }

    @Test("Cómo se lee el aviso por paradas")
    func alarmStopsText() {
        #expect(TripActivityAttributes.ContentState.alarmStopsText(1) == "1 parada")
        #expect(TripActivityAttributes.ContentState.alarmStopsText(3) == "3 paradas")
    }
}
