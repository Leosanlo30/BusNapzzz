//
//  WalkRouterTests.swift
//  BusNapTests
//

import CoreLocation
import MapKit
import Testing
@testable import BusNap

@Suite("Camino a pie")
@MainActor
struct WalkRouterTests {

    private let centro = CLLocationCoordinate2D(latitude: 20.9674, longitude: -89.6237)

    private func length(_ path: [RouteCoordinate]) -> Double {
        zip(path, path.dropFirst()).reduce(0) { $0 + Geometry.distance($1.0.coordinate, $1.1.coordinate) }
    }

    /// Metros del punto a la calle más cercana del mapa incluido.
    private func toStreet(_ coordinate: CLLocationCoordinate2D, _ map: OfflineMap) -> Double {
        let p = MKMapPoint(coordinate), scale = MKMapPointsPerMeterAtLatitude(coordinate.latitude)
        let near = CGRect(x: p.x, y: p.y, width: 1, height: 1).insetBy(dx: -100 * scale, dy: -100 * scale)
        var best = Double.infinity
        for line in map.lines(in: near) {
            for (a, b) in zip(line.points, line.points.dropFirst()) {
                let dx = b.x - a.x, dy = b.y - a.y, square = dx * dx + dy * dy
                let t = square == 0 ? 0 : min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / square, 0), 1)
                best = min(best, hypot(a.x + dx * t - p.x, a.y + dy * t - p.y))
            }
        }
        return best / scale
    }

    @Test("En el Centro dobla en las esquinas y no atraviesa manzanas")
    func followsStreets() throws {
        let map = try #require(OfflineMap.merida)
        let stop = CLLocationCoordinate2D(latitude: 20.9700, longitude: -89.6205)
        let path = WalkRouter.path(from: centro, to: stop, on: map)

        #expect(path.count > 2, "No es la línea recta")
        #expect(Geometry.distance(path[0].coordinate, centro) < 2)
        #expect(Geometry.distance(path[path.count - 1].coordinate, stop) < 2)
        // Sin el primer y el último tramo, que salen de tu puerta, todo va sobre calles.
        for (a, b) in zip(path.dropFirst(), path.dropFirst(2).dropLast()) {
            let middle = CLLocationCoordinate2D(latitude: (a.latitude + b.latitude) / 2, longitude: (a.longitude + b.longitude) / 2)
            #expect(toStreet(middle, map) < 4)
        }
        let straight = Geometry.distance(centro, stop)
        #expect(length(path) >= straight && length(path) < straight * 1.6)
    }

    @Test("Muy cerca no hay caminata; sin calles, la línea recta")
    func edges() {
        let near = CLLocationCoordinate2D(latitude: centro.latitude + 0.0001, longitude: centro.longitude)
        #expect(WalkRouter.path(from: centro, to: near, on: .merida).isEmpty)
        let sea = CLLocationCoordinate2D(latitude: 21.5, longitude: -89.6)
        let farther = CLLocationCoordinate2D(latitude: 21.503, longitude: -89.6)
        #expect(WalkRouter.path(from: sea, to: farther, on: .merida).count == 2)
        #expect(WalkRouter.path(from: centro, to: CLLocationCoordinate2D(latitude: 20.97, longitude: -89.62), on: nil).count == 2)
    }

    @Test("Por toda Mérida encuentra camino, rápido y sin rodeos absurdos")
    func acrossTheCity() async throws {
        let map = try #require(OfflineMap.merida)
        let stops = await StopDirectory().stops(inLatitudes: OfflineMap.latitudes, longitudes: OfflineMap.longitudes)
            .sorted { ($0.latitude, $0.longitude) < ($1.latitude, $1.longitude) }
        var ratios: [Double] = [], straight = 0, slowest = Duration.zero
        // Caminatas de 280 a 500 m alrededor de paradas de toda la ciudad.
        for (index, stop) in stops.enumerated() where index % 25 == 0 {
            let angle = Double(index), meters = 280 + Double(index % 221)
            let home = CLLocationCoordinate2D(latitude: stop.latitude + sin(angle) * meters / 111_000,
                                              longitude: stop.longitude + cos(angle) * meters / 103_700)
            // Donde no hay calles no hay camino que encontrar.
            guard toStreet(home, map) < 60 else { continue }
            var path: [RouteCoordinate] = []
            slowest = max(slowest, ContinuousClock().measure { path = WalkRouter.path(from: home, to: stop.coordinate, on: map) })
            if path.count <= 2 { straight += 1 } else { ratios.append(length(path) / Geometry.distance(home, stop.coordinate)) }
        }
        ratios.sort()
        let average = ratios.reduce(0, +) / Double(ratios.count)
        print("CAMINATAS n=\(ratios.count + straight) rectas=\(straight) promedio=\(average) mediana=\(ratios[ratios.count / 2]) p90=\(ratios[ratios.count * 9 / 10]) max=\(ratios.last ?? 0) lenta=\(slowest)")
        #expect(ratios.count > 80)
        #expect(straight <= 1, "Una recta solo si vives sobre la misma calle")
        #expect(ratios[ratios.count / 2] < 1.6)
        #expect(slowest < .seconds(1))
    }
}
