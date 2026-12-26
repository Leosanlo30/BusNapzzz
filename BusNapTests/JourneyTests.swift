//
//  JourneyTests.swift
//  BusNapTests
//
//  Al elegir destino en camión: qué ruta tomar, su trazo en el mapa y el
//  conteo exacto de paradas durante el viaje.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct JourneyTests {

    private let nearA = TransitFixture.coordinate(0, north: -30)
    private let nearE = TransitFixture.coordinate(4, north: -40)
    private var destinationE: Destination {
        Destination(name: "Parada E", latitude: nearE.latitude, longitude: nearE.longitude)
    }

    private func makeViewModel(_ env: TestEnvironment, carPath: [RouteCoordinate] = []) -> MapDashboardViewModel {
        env.location.lastKnownCoordinate = nearA
        return env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5), path: carPath),
                                 transitPlanner: TransitDirectory(network: TransitFixture.network))
    }

    @Test("En camión, al elegir destino sugiere la ruta y dibuja su trazo")
    func suggestsRoute() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)

        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil }

        #expect(viewModel.journeys.map(\.first.route.name) == ["R1", "R3"])
        #expect(viewModel.selectedJourney == viewModel.journeys.first)
        #expect(viewModel.routePath == viewModel.journeys.first?.first.ridePath)
    }

    @Test("La ruta de coche de MapKit no reemplaza el trazo del camión")
    func carRouteDoesNotReplaceJourney() async {
        let env = TestEnvironment()
        let carPath = [RouteCoordinate(latitude: 20.9, longitude: -89.7), RouteCoordinate(latitude: 20.91, longitude: -89.71)]
        let viewModel = makeViewModel(env, carPath: carPath)

        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil && viewModel.simulatedETA != nil }
        try? await Task.sleep(for: .milliseconds(50))

        #expect(viewModel.routePath == viewModel.selectedJourney?.first.ridePath)
    }

    @Test("Mientras busca dice qué hace: primero dónde estás, luego tu camión")
    func searchStatus() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        env.location.lastKnownCoordinate = nil
        viewModel.updateDestination(destinationE)
        #expect(viewModel.searchStatus == "Buscando tu ubicación…")

        env.location.lastKnownCoordinate = nearA
        await waitUntil { viewModel.selectedJourney != nil }
        #expect(viewModel.searchStatus == nil, "Con camión no se espera el cálculo en coche")

        viewModel.updateDestination(destinationE)
        #expect(viewModel.searchStatus == "Buscando tu camión…")
    }

    @Test("La caminata se dibuja; si te vas por otra calle, sale desde donde estás")
    func walkFollowsYou() async throws {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        let home = TransitFixture.coordinate(0, north: -300), other = TransitFixture.coordinate(1, north: -300)
        env.location.lastKnownCoordinate = home
        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil }
        let board = try #require(viewModel.selectedJourney).first.board.coordinate
        func starts(at point: CLLocationCoordinate2D) -> Bool {
            viewModel.walkPaths.first?.first.map { Geometry.distance($0.coordinate, point) < 2 } ?? false
        }
        #expect(starts(at: home))
        let planned0 = try #require(viewModel.walkPaths.first)
        #expect(viewModel.selectedJourney?.first.streetsToBoard == WalkRouter.length(planned0))
        let last = try #require(viewModel.walkPaths.first?.last)
        #expect(Geometry.distance(last.coordinate, board) < 2)

        viewModel.activateTrip()
        env.location.simulateLocation(at: home, distanceToDestination: 2_000)
        await waitUntil { starts(at: home) }
        #expect(viewModel.tripStage?.kind == .walk)
        let planned = viewModel.walkPaths

        env.location.simulateLocation(at: other, distanceToDestination: 1_800)
        await waitUntil { starts(at: other) }
        #expect(starts(at: other))
        #expect(viewModel.walkPaths != planned)

        // En coche no hay caminata que dibujar.
        viewModel.cancelTrip()
        viewModel.updateTravelMode(.automobile)
        #expect(viewModel.walkPaths.isEmpty)
    }

    @Test("Tocar otra ruta la elige y cambia el trazo")
    func choosesAnother() async throws {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.journeys.count == 2 }

        let other = try #require(viewModel.journeys.last)
        viewModel.chooseJourney(other)

        #expect(viewModel.selectedJourney == other)
        #expect(viewModel.routePath == other.first.ridePath)
    }

    @Test("Destino elegido antes de la primera ubicación: la ruta llega en cuanto se sabe dónde estás")
    func lateLocation() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        let here = env.location.lastKnownCoordinate
        env.location.lastKnownCoordinate = nil
        viewModel.updateDestination(destinationE)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(viewModel.isSearchingJourneys)
        #expect(viewModel.selectedJourney == nil)

        env.location.lastKnownCoordinate = here
        await waitUntil { viewModel.selectedJourney != nil }
        #expect(viewModel.selectedJourney != nil)
        #expect(!viewModel.isSearchingJourneys)
    }

    @Test("En coche no sugiere rutas de camión")
    func carModeHasNoJourneys() async {
        let env = TestEnvironment()
        env.settings.travelMode = .automobile
        let viewModel = makeViewModel(env)

        viewModel.updateDestination(destinationE)
        try? await Task.sleep(for: .milliseconds(150))

        #expect(viewModel.journeys.isEmpty)
        #expect(viewModel.selectedJourney == nil)
    }

    @Test("Cambiar a coche quita la ruta; volver a camión la sugiere otra vez")
    func switchingModes() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil }

        viewModel.updateTravelMode(.automobile)
        #expect(viewModel.selectedJourney == nil)

        viewModel.updateTravelMode(.transit)
        await waitUntil { viewModel.selectedJourney != nil }
        #expect(viewModel.selectedJourney?.first.route.name == "R1")
    }

    @Test("Con la ruta elegida, el viaje cuenta las paradas exactas, sin ≈")
    func exactStopCount() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()

        // Entre C y D: faltan D y E.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lon(2) + 0.001),
                                      distanceToDestination: 900)

        #expect(viewModel.stopsAhead?.count == 2)
        #expect(viewModel.isStopCountExact)
        #expect(viewModel.stopsAheadLine == nil)
    }

    @Test("El viaje va por tramos: la cifra, la barra y el mapa siguen lo que haces")
    func followsStages() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        let start = TransitFixture.coordinate(0, north: -300)
        env.location.lastKnownCoordinate = start
        viewModel.settings.stopsBefore = 1
        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()

        #expect(viewModel.tripStage?.kind == .walk)
        #expect(viewModel.tripFigure(at: .now)?.unit == "min a pie")
        #expect(viewModel.tripFocus.target != nil, "El mapa se acerca a tu parada")
        let focus = viewModel.tripFocus
        env.location.simulateLocation(at: TransitFixture.coordinate(0, north: -200), distanceToDestination: 1_700)
        #expect(viewModel.tripFocus == focus, "Caminar no cambia el encuadre")

        env.location.simulateLocation(at: TransitFixture.coordinate(0), distanceToDestination: 1_660)
        #expect(viewModel.tripStage?.kind == .wait)
        #expect(viewModel.tripFocus == .route)
        #expect(viewModel.tripFigure(at: .now) == nil, "Sin horario no se inventan minutos")

        // Recién subiste: se cuenta en paradas. Cerca de que suene, en metros.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lon(0) + 0.0015),
                                      distanceToDestination: 1_500)
        #expect(viewModel.tripStage?.kind == .ride)
        #expect(viewModel.metersToWake == nil)
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lon(2)),
                                      distanceToDestination: 830)
        #expect(viewModel.metersToWake != nil)
        #expect(viewModel.tripFigure(at: .now)?.unit.hasSuffix("para despertarte") == true)

        viewModel.cancelTrip()
        #expect(viewModel.tripStage == nil && viewModel.metersToWake == nil && viewModel.tripFocus == .route)
    }

    @Test("Con transbordo, el conteo dice cuántas paradas faltan para cambiar de camión")
    func transferCount() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        let far = Destination(name: "Subida 2", latitude: 21.012, longitude: TransitFixture.lon(5))
        viewModel.updateDestination(far)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()

        // En la R1 entre C y D: faltan D, E y F, donde se cambia a la R2.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lon(2) + 0.001),
                                      distanceToDestination: 2_000)
        #expect(viewModel.stopsAhead?.count == 3)
        #expect(viewModel.tripInstruction(at: .now)?.detail == "Bajas en Subida 2")

        // Ya en la R2: el conteo es hasta tu parada.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.003, longitude: TransitFixture.lon(5)),
                                      distanceToDestination: 1_000)
        #expect(viewModel.stopsAhead?.count == 2)
    }

    @Test("Quitar el destino borra las rutas sugeridas")
    func clearing() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        viewModel.updateDestination(destinationE)
        await waitUntil { viewModel.selectedJourney != nil }

        viewModel.clearDestination()

        #expect(viewModel.journeys.isEmpty)
        #expect(viewModel.selectedJourney == nil)
    }

    @Test("Sin saber dónde estás, no sugiere nada")
    func unknownLocation() async {
        let env = TestEnvironment()
        let viewModel = makeViewModel(env)
        env.location.lastKnownCoordinate = nil

        viewModel.updateDestination(destinationE)
        try? await Task.sleep(for: .milliseconds(150))

        #expect(viewModel.journeys.isEmpty)
    }
}
