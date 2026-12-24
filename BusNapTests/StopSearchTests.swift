//
//  StopSearchTests.swift
//  BusNapTests
//

import Foundation
import CoreLocation
import Testing
@testable import BusNap

@MainActor
struct StopSearchTests {

    private let granPlaza = BusStop(id: "1", name: "Gran Plaza", code: "2795",
                                    latitude: 21.029836, longitude: -89.626308, routeNames: ["R903"])

    // MARK: - Directorio real incluido en la app

    @Test("Encuentra una parada por nombre, sin importar mayúsculas ni acentos")
    func testFindsByName() async {
        let stops = await StopDirectory().stops(matching: "ITZIMNA", near: nil, nil, limit: 5)
        #expect(stops.contains { $0.name == "Itzimná" })
    }

    @Test("Encuentra una parada por su número")
    func testFindsByCode() async {
        let stops = await StopDirectory().stops(matching: "2795", near: nil, nil, limit: 5)
        #expect(stops.first?.name == "Gran Plaza")
    }

    @Test("Combina ruta y nombre")
    func testCombinesRouteAndName() async {
        let stops = await StopDirectory().stops(matching: "r903 plaza", near: nil, nil, limit: 20)
        #expect(!stops.isEmpty)
        #expect(stops.allSatisfy { $0.routeNames.contains("R903") })
    }

    @Test("Solo incluye paradas de Mérida, Yucatán")
    func testOnlyYucatan() async {
        let stops = await StopDirectory().stops(matching: "pa", near: nil, nil, limit: 1_000)
        #expect(stops.count > 5)
        #expect(stops.allSatisfy { $0.longitude < -89 && $0.latitude < 22 })
    }

    @Test("La parada más cercana respeta el radio")
    func testNearestRespectsRadius() async {
        let directory = StopDirectory()
        let near = await directory.nearestStop(toLatitude: 21.0299, longitude: -89.6263, within: 35)
        let far = await directory.nearestStop(toLatitude: 20.0, longitude: -88.0, within: 35)
        #expect(near != nil)
        #expect(far == nil)
    }

    // MARK: - Coordenadas

    @Test("Reconoce coordenadas pegadas", arguments: ["21.0298, -89.6263", "21.0298,-89.6263", " 21.0298 -89.6263 "])
    func testParsesCoordinates(text: String) {
        #expect(CoordinateParser.parse(text)?.latitude == 21.0298)
        #expect(CoordinateParser.parse(text)?.longitude == -89.6263)
    }

    @Test("No confunde direcciones con coordenadas", arguments: ["Calle 60 x 47", "95.5, -89.6", "2795", ""])
    func testRejectsNonCoordinates(text: String) {
        #expect(CoordinateParser.parse(text) == nil)
    }

    // MARK: - ViewModel

    @Test("Elegir una parada la fija como destino")
    func testSelectingStopSetsDestination() async {
        let env = TestEnvironment()
        env.stops.results = [granPlaza]
        let viewModel = env.makeViewModel()

        viewModel.searchText = "gran"
        await waitUntil { !viewModel.stopMatches.isEmpty }
        await viewModel.selectSuggestion(.stop(granPlaza))

        #expect(viewModel.selectedDestination?.name == "Gran Plaza")
        #expect(viewModel.selectedDestination?.latitude == granPlaza.latitude)
        #expect(viewModel.searchText.isEmpty)
        #expect(viewModel.stopMatches.isEmpty)
    }

    @Test("Tocar junto a una parada se ajusta a su posición")
    func testTapSnapsToStop() async {
        let env = TestEnvironment()
        env.stops.nearest = granPlaza
        let viewModel = env.makeViewModel()

        viewModel.handleMapTap(at: .init(latitude: 21.0299, longitude: -89.6264))
        await waitUntil { viewModel.destinationName == "Gran Plaza" }

        #expect(viewModel.selectedDestination?.latitude == granPlaza.latitude)
    }

    @Test("Pegar coordenadas ofrece un solo punto exacto")
    func testCoordinateSuggestion() {
        let viewModel = TestEnvironment().makeViewModel()
        viewModel.searchText = "21.0298, -89.6263"

        guard case .point(let destination)? = viewModel.searchSuggestions.first else {
            Issue.record("Se esperaba un punto exacto")
            return
        }
        #expect(viewModel.searchSuggestions.count == 1)
        #expect(destination.longitude == -89.6263)
    }

    @Test("Buscar una ruta muestra paradas, no direcciones ajenas")
    func testRouteQueryHidesRemoteResults() async {
        let env = TestEnvironment()
        env.stops.results = [granPlaza]
        env.search.suggestions = [PlaceSuggestion(id: "x", title: "Naas, Kildare W91 R903", subtitle: "")]
        let viewModel = env.makeViewModel()

        viewModel.searchText = "r903 gran"
        await waitUntil { !viewModel.stopMatches.isEmpty }
        #expect(viewModel.searchSuggestions.map(\.id) == ["stop_1"])

        viewModel.searchText = "gran"
        await waitUntil { viewModel.searchSuggestions.count == 2 }
        #expect(viewModel.searchSuggestions.count == 2)
    }
}
