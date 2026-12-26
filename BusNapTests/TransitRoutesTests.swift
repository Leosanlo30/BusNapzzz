//
//  TransitRoutesTests.swift
//  BusNapTests
//
//  Rutas del GTFS de la ATY: leer el paquete, qué ruta tomar y cuántas
//  paradas faltan de verdad.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

/// Una red de juguete sobre la latitud 21.0 (1° de longitud ≈ 103.9 km).
///
/// - R1 va al este por la latitud 21.0, con paradas A…F cada ~415 m, y vuelve al oeste.
/// - R3 va paralela a R1, 220 m al norte, con menos paradas.
/// - R2 sube al norte desde F.
nonisolated enum TransitFixture {
    static let lat = 21.0
    static let lonA = -89.62
    static func lon(_ index: Int) -> Double { lonA + Double(index) * 0.004 }

    static func coordinate(_ index: Int, north meters: Double = 10) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat + meters / 110_540, longitude: lon(index))
    }

    static func encode(_ points: [(Double, Double)]) -> [Int] {
        var previous = (0, 0), out: [Int] = []
        for (lat, lon) in points {
            let current = (Int((lat * 1e5).rounded()), Int((lon * 1e5).rounded()))
            out += [current.0 - previous.0, current.1 - previous.1]
            previous = current
        }
        return out
    }

    static var json: Data { json(schedules: [:], services: []) }

    /// Con horarios: recorrido → [[servicio, ritmo, [minutos del día]]]. Entre dos
    /// paradas de todos los recorridos hay 2 minutos.
    static func json(schedules: [Int: [(service: Int, starts: [Int])]], services: [[String: Any]]) -> Data {
        let metersPerLon = 111_320 * cos(lat * .pi / 180)
        var stops: [[String: Any]] = (0..<6).map { i in
            let c = coordinate(i)
            return ["id": "\(i)", "n": "Parada \("ABCDEF".map(String.init)[i])", "c": "\(100 + i)", "a": c.latitude, "o": c.longitude]
        }
        // Paradas de R3 (índices 6…8) y de R2 (9…10).
        let north = 220.0 / 110_540
        stops += [0, 2, 4].map { i in ["id": "r3-\(i)", "n": "Norte \(i)", "c": "", "a": lat + north, "o": lon(i)] }
        stops += [1, 2].map { k in ["id": "r2-\(k)", "n": "Subida \(k)", "c": "", "a": lat + Double(k) * 0.006, "o": lon(5)] }

        let east = stride(from: 0, through: 10, by: 1).map { (lat, lonA + Double($0) * 0.002) }
        let alongs = (0..<6).map { Double($0) * 0.004 * metersPerLon }
        let total = 0.02 * metersPerLon
        let r3 = stride(from: 0, through: 8, by: 1).map { (lat + north, lonA + Double($0) * 0.002) }
        let r2 = (0...2).map { (lat + Double($0) * 0.006, lon(5)) }

        let object: [String: Any] = [
            "feed": ["publisher": "Agencia de Transporte de Yucatán (ATY)", "version": "0.1", "start": "20260101", "end": "20271231"],
            "routes": [["n": "R1", "l": "Centro - Oriente", "c": "A41000", "t": "FFFFFF"],
                       ["n": "R3", "l": "Norte", "c": "1E5AA8", "t": "FFFFFF"],
                       ["n": "R2", "l": "Subida", "c": "2E7D32", "t": "FFFFFF"]],
            "stops": stops,
            "patterns": [
                ["r": 0, "h": "Oriente", "s": [0, 1, 2, 3, 4, 5], "m": alongs.map { Int($0.rounded()) }, "p": encode(east)],
                ["r": 0, "h": "Centro", "s": [5, 4, 3, 2, 1, 0], "m": alongs.reversed().map { Int((total - $0).rounded()) }, "p": encode(east.reversed())],
                ["r": 1, "h": "Norte", "s": [6, 7, 8], "m": [0, 0.008, 0.016].map { Int(($0 * metersPerLon).rounded()) }, "p": encode(r3)],
                ["r": 2, "h": "Subida", "s": [5, 9, 10], "m": [0, 663, 1327], "p": encode(r2)],
            ],
        ]
        guard !services.isEmpty else { return try! JSONSerialization.data(withJSONObject: object) }
        var scheduled = object
        scheduled["services"] = services
        scheduled["patterns"] = (object["patterns"] as! [[String: Any]]).enumerated().map { index, pattern in
            var pattern = pattern
            pattern["o"] = [(pattern["s"] as! [Int]).indices.map { $0 == 0 ? 0 : 12 }]
            pattern["t"] = (schedules[index] ?? []).map { group in
                [group.service, 0, zip([0] + group.starts, group.starts).map { $1 - $0 }] as [Any]
            }
            return pattern
        }
        return try! JSONSerialization.data(withJSONObject: scheduled)
    }

    static var network: TransitNetwork { try! TransitNetwork(data: json) }

    /// Sin rutas: para las pruebas que no tratan de ellas.
    static var empty: TransitNetwork {
        try! TransitNetwork(data: Data(#"{"feed":{"publisher":"","version":""},"routes":[],"stops":[],"patterns":[]}"#.utf8))
    }
}

struct TransitNetworkTests {

    @Test("Lee rutas, paradas y recorridos del paquete")
    func decodes() throws {
        let network = try TransitNetwork(data: TransitFixture.json)

        #expect(network.feedVersion == "0.1")
        #expect(network.routes.map(\.name) == ["R1", "R3", "R2"])
        #expect(network.routes[0].color == "A41000")
        #expect(network.stops.count == 11)
        #expect(network.stops[0].name == "Parada A")
        #expect(network.stops[0].routeNames == ["R1"])
        #expect(network.stops[5].routeNames == ["R1", "R2"])
        #expect(network.patterns.count == 4)
    }

    @Test("El trazo se reconstruye desde diferencias de 1e-5 grados")
    func decodesPath() throws {
        let pattern = try TransitNetwork(data: TransitFixture.json).patterns[0]

        #expect(pattern.path.count == 11)
        #expect(abs(pattern.path[0].latitude - 21.0) < 1e-9)
        #expect(abs(pattern.path[10].longitude - -89.60) < 1e-9)
        #expect(pattern.stopAlongs.count == pattern.stops.count)
    }

    @Test("El paquete de la app trae las rutas de Mérida")
    func bundledPack() throws {
        let url = try #require(Bundle.main.url(forResource: "rutas_merida", withExtension: "json"))
        let network = try TransitNetwork(data: Data(contentsOf: url))

        #expect(network.routes.count > 100)
        #expect(network.patterns.allSatisfy { $0.stops.count == $0.stopAlongs.count })
        #expect(network.publisher.contains("ATY"))
    }
}

struct RoutePlannerTests {

    private let network = TransitFixture.network
    /// 30 m al sur de la parada A.
    private let nearA = TransitFixture.coordinate(0, north: -30)

    @Test("Sugiere la ruta directa: súbete en A y bájate en E, 4 paradas")
    func directRoute() throws {
        let options = RoutePlanner.options(from: nearA, to: TransitFixture.coordinate(4, north: -40), in: network)

        let best = try #require(options.first)
        #expect(best.route.name == "R1")
        #expect(best.headsign == "Oriente")
        #expect(best.board.name == "Parada A")
        #expect(best.alight.name == "Parada E")
        #expect(best.stopCount == 4)
        #expect(best.walkToBoard < 60)
    }

    @Test("Respeta el sentido: de E hacia A toma la vuelta")
    func direction() throws {
        let options = RoutePlanner.options(from: TransitFixture.coordinate(4, north: -30),
                                           to: TransitFixture.coordinate(0, north: -30), in: network)

        let best = try #require(options.first)
        #expect(best.headsign == "Centro")
        #expect(best.board.name == "Parada E")
        #expect(best.alight.name == "Parada A")
    }

    @Test("Varias rutas: primero la que menos te hace caminar, una opción por ruta")
    func ranking() {
        let options = RoutePlanner.options(from: nearA, to: TransitFixture.coordinate(4, north: -30), in: network)

        #expect(options.map(\.route.name) == ["R1", "R3"])
    }

    @Test("Sin ruta directa no inventa nada")
    func noDirectRoute() {
        // El final de R2, al norte: desde A hay que transbordar en F.
        let far = CLLocationCoordinate2D(latitude: 21.012, longitude: TransitFixture.lon(5))
        #expect(RoutePlanner.options(from: nearA, to: far, in: network).isEmpty)
    }

    @Test("Si caminas más de 500 m a la parada, no la cuenta")
    func walkLimit() {
        let away = CLLocationCoordinate2D(latitude: 21.0 - 700 / 110_540, longitude: TransitFixture.lonA)
        #expect(RoutePlanner.options(from: away, to: TransitFixture.coordinate(4), in: network).isEmpty)
    }

    @Test("El trazo del viaje va de la parada de subida a la de bajada")
    func ridePath() throws {
        let best = try #require(RoutePlanner.options(from: nearA, to: TransitFixture.coordinate(4, north: -40), in: network).first)
        let first = try #require(best.ridePath.first), last = try #require(best.ridePath.last)

        #expect(abs(first.longitude - TransitFixture.lon(0)) < 0.0002)
        #expect(abs(last.longitude - TransitFixture.lon(4)) < 0.0002)
        #expect(best.rideStops.map(\.name) == ["Parada B", "Parada C", "Parada D", "Parada E"])
    }
}

struct TransferTests {

    private let network = TransitFixture.network
    private let nearA = TransitFixture.coordinate(0, north: -30)

    @Test("Sin ruta directa: R1 hasta F y ahí la R2")
    func oneTransfer() throws {
        let far = CLLocationCoordinate2D(latitude: 21.012, longitude: TransitFixture.lon(5))
        let journey = try #require(RoutePlanner.journeys(from: nearA, to: far, in: network).first)

        #expect(journey.legs.map(\.route.name) == ["R1", "R2"])
        #expect(journey.legs[0].alight.name == "Parada F")
        #expect(journey.legs[1].board.name == "Parada F")
        #expect(journey.legs[1].alight.name == "Subida 2")
    }

    @Test("Si hay ruta directa, no propone transbordos")
    func directFirst() throws {
        let journeys = RoutePlanner.journeys(from: nearA, to: TransitFixture.coordinate(4, north: -40), in: network)

        #expect(journeys.allSatisfy { $0.legs.count == 1 })
        #expect(journeys.first?.legs.first?.route.name == "R1")
    }
}

@MainActor
struct BundledRoutesTests {

    /// Las rutas de la app sin horarios (una fecha que el paquete no trae): estas
    /// pruebas son del recorrido, y con horarios lo sugerido cambia con la hora.
    private let directory = TransitDirectory(clock: { .distantFuture })

    @Test("Con los datos reales: de San Juan a Paseo de Montejo, con un transbordo")
    func sanJuanToMontejo() async throws {
        let journeys = await directory.journeys(
            from: CLLocationCoordinate2D(latitude: 20.962, longitude: -89.624),
            to: CLLocationCoordinate2D(latitude: 20.985623, longitude: -89.616544))

        let best = try #require(journeys.first)
        #expect(best.legs.count == 2)
        #expect(best.legs.allSatisfy { $0.stopCount >= RoutePlanner.minimumLegStops })
        print("Sugeridas: \(journeys.map { $0.legs.map { "\($0.route.name) \($0.board.name) → \($0.alight.name) (\($0.stopCount))" }.joined(separator: " + ") })")
    }

    /// Puntos sobre el tramo a esos metros de la subida (los trazos tienen pocos vértices en calles rectas).
    private static func track(on leg: RouteOption, at alongs: [Double]) -> [CLLocationCoordinate2D] {
        alongs.compactMap { Geometry.slice(leg.ridePath, alongs: leg.rideAlongs, from: $0, to: $0 + 1).first?.coordinate }
    }

    @Test("Con los datos reales: si tomas el camión de otra opción, el aviso sigue a esa opción")
    func followsAnotherRealOption() async throws {
        let origin = CLLocationCoordinate2D(latitude: 20.962, longitude: -89.624)
        let destination = CLLocationCoordinate2D(latitude: 20.985623, longitude: -89.616544)
        let journeys = await directory.journeys(from: origin, to: destination)
        let plan = try #require(journeys.first)
        let other = try #require(journeys.first { $0.first.route != plan.first.route })
        let track = Self.track(on: other.first, at: [800, 1_000, 1_200])
        #expect(!track.allSatisfy(plan.first.isNear), "Ese tramo no va por la calle del plan")

        let replanned = try #require(await directory.replan(plan, after: 0, alternatives: journeys,
                                                            track: track, destination: destination))

        #expect(replanned.journey == other)
        #expect(replanned.leg == 0)
        print("Plan \(plan.routeNames); vas en la \(other.first.route.name): ahora \(replanned.journey.routeNames)")
    }

    @Test("Con los datos reales: la zona de aviso nunca alcanza la parada donde subes")
    func wakeZoneLeavesBoardingOut() async throws {
        let journeys = await directory
            .journeys(from: CLLocationCoordinate2D(latitude: 20.962, longitude: -89.624),
                      to: CLLocationCoordinate2D(latitude: 20.985623, longitude: -89.616544))
        let legs = journeys.flatMap(\.legs)
        #expect(!legs.isEmpty)
        for leg in legs {
            let boardToAlight = Geometry.distance(leg.board.coordinate, leg.alight.coordinate)
            for stops in [1, 2] {
                #expect(leg.wakeRadius(stopsBefore: stops) < boardToAlight - 50,
                        "\(leg.route.name) \(leg.board.name) → \(leg.alight.name), \(stops) antes")
            }
            for minutes in [1, 5, 19] {
                #expect(leg.wakeRadius(minutesBefore: minutes) < boardToAlight - 50,
                        "\(leg.route.name) \(leg.board.name) → \(leg.alight.name), \(minutes) min antes")
            }
        }
    }

    @Test("Con los datos reales: la R908 va por la misma calle que la R907 y baja en la misma parada")
    func sharedCorridorKeepsPlan() async throws {
        let origin = CLLocationCoordinate2D(latitude: 20.962, longitude: -89.624)
        let destination = CLLocationCoordinate2D(latitude: 20.985623, longitude: -89.616544)
        let journeys = await directory
            .journeys(from: origin, to: destination)
        let plan = try #require(journeys.first)
        let sibling = try #require(journeys.first { $0.first.route == plan.first.route && $0.last.route != plan.last.route })

        let track = Self.track(on: sibling.last, at: [200, 400, 600])

        #expect(track.allSatisfy(plan.last.isNear), "Va junto al camión del plan: no hace falta cambiar nada")
        #expect(sibling.last.alight == plan.last.alight)
    }
}

struct RideProgressTests {

    private let option = RoutePlanner.options(from: TransitFixture.coordinate(0, north: -30),
                                              to: TransitFixture.coordinate(4, north: -40),
                                              in: TransitFixture.network).first!

    @Test("Entre C y D faltan exactamente D y E")
    func exactStopsAhead() throws {
        let here = CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lon(2) + 0.001)
        let ahead = try #require(option.stopsAhead(from: here))

        #expect(ahead.count == 2)
        #expect(ahead.last == 1)
    }

    @Test("Antes de subir cuenta todas las paradas del viaje")
    func beforeBoarding() throws {
        let ahead = try #require(option.stopsAhead(from: TransitFixture.coordinate(0, north: -30)))
        #expect(ahead.count == 4)
    }

    @Test("Lejos del trazo no adivina: sin conteo")
    func offRoute() {
        let away = CLLocationCoordinate2D(latitude: 21.0 + 400 / 110_540, longitude: TransitFixture.lon(2))
        #expect(option.stopsAhead(from: away) == nil)
    }
}
