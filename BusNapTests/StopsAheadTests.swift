//
//  StopsAheadTests.swift
//  BusNapTests
//
//  B11: "≈ 6 paradas". Paradas a menos de 25 m de la ruta, por delante.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct StopsAheadTests {

    /// Ruta recta hacia el este, ~2 km, desde donde el mock pone al usuario (21.0, -89.6).
    private let path = stride(from: -89.6, through: -89.58, by: 0.002).map {
        RouteCoordinate(latitude: 21.0, longitude: $0)
    }
    private let start = CLLocationCoordinate2D(latitude: 21.0, longitude: -89.6)

    private func stop(_ id: String, _ longitude: Double, north meters: Double = 10) -> BusStop {
        BusStop(id: id, name: "Parada \(id)", code: id,
                latitude: 21.0 + meters / 110_540, longitude: longitude, routeNames: ["R64"])
    }

    private var threeStops: [BusStop] {
        [stop("1", -89.595), stop("2", -89.59), stop("3", -89.585)]
    }

    @Test("Cuenta las paradas junto a la ruta, por delante")
    func countsStopsAhead() {
        let ahead = StopCounter.stopsAhead(threeStops + [stop("lejos", -89.59, north: 100)],
                                           path: path, from: start)
        #expect(ahead.count == 3)
        #expect(ahead == ahead.sorted())
        #expect(ahead.allSatisfy { (0...1).contains($0) })
    }

    @Test("Las que ya pasaron no cuentan")
    func passedStopsDoNotCount() {
        let user = CLLocationCoordinate2D(latitude: 21.0, longitude: -89.592)
        #expect(StopCounter.stopsAhead(threeStops, path: path, from: user).count == 2)
    }

    @Test("Una parada a cada lado de la calle cuenta una vez")
    func oppositeSidesCountOnce() {
        let pair = [stop("a", -89.59, north: 10), stop("b", -89.5899, north: -15)]
        #expect(StopCounter.stopsAhead(pair, path: path, from: start).count == 1)
    }

    @Test("Sin ruta no hay cuenta")
    func noPath() {
        #expect(StopCounter.stopsAhead(threeStops, path: [], from: start).isEmpty)
    }

    @Test("El viaje en camión muestra '≈ 3 paradas'")
    func viewModelCountsDuringTrip() async {
        let env = TestEnvironment()
        env.stops.regionResults = threeStops
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(path: path))
        viewModel.updateDestination(Destination(name: "Centro", latitude: 21.0, longitude: -89.58))
        viewModel.activateTrip()
        // La ruta y sus paradas llegan en segundo plano: cada lectura vuelve a contar.
        await waitUntil {
            env.location.simulateLocation(distanceToDestination: 3_000)
            return viewModel.stopsAhead != nil
        }

        #expect(viewModel.stopsAhead?.count == 3)
        #expect(viewModel.stopsAheadLine == "≈ 3 paradas")
    }

    @Test("Caminando no se cuentan paradas")
    func hiddenWhenWalking() async {
        let env = TestEnvironment()
        env.settings.travelMode = .walking
        env.stops.regionResults = threeStops
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(path: path))
        viewModel.updateDestination(Destination(name: "Centro", latitude: 21.0, longitude: -89.58))
        viewModel.activateTrip()
        try? await Task.sleep(for: .milliseconds(300))

        env.location.simulateLocation(distanceToDestination: 3_000)

        #expect(viewModel.stopsAhead == nil)
    }
}
