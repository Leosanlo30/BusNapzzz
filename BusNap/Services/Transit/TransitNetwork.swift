//
//  TransitNetwork.swift
//  BusNap
//
//  Las rutas de Mérida del GTFS de la Agencia de Transporte de Yucatán (ATY),
//  ya reducidas por `Data/build_gtfs.py` a `rutas_merida.json`.
//

import Foundation
import CoreLocation

/// Rutas, paradas y recorridos, sin conexión.
nonisolated struct TransitNetwork: Sendable {

    nonisolated struct Route: Equatable, Hashable, Sendable, Codable {
        /// "R50"
        let name: String
        /// "60 - Penal - Hospital O'Horán"
        let longName: String
        /// Hexadecimal sin "#", como lo publica la ATY.
        let color: String
        let textColor: String

        /// "la R50", "la Ruta 12"; un nombre que tú pusiste va solo: "Centro".
        var called: String {
            if name == LearnedRoute.unnamed { return String(localized: "tu camión") }
            return name.hasPrefix("R") ? String(localized: "la \(name)") : name
        }
    }

    /// Un sentido de una ruta: sus paradas en orden y su trazo.
    nonisolated struct Pattern: Sendable {
        let route: Int
        let headsign: String
        /// Índices en `stops`, en el orden en que pasa el camión.
        let stops: [Int]
        /// Metros desde el inicio del trazo hasta cada parada.
        let stopAlongs: [Double]
        let path: [RouteCoordinate]
        /// Metros desde el inicio del trazo hasta cada punto de `path`.
        let pathAlongs: [Double]
        /// Ritmos del día: segundos desde la salida hasta cada parada.
        var paces: [[TimeInterval]] = []
        var departures: [Departures] = []
    }

    /// Salidas de un recorrido en un servicio, al mismo ritmo.
    nonisolated struct Departures: Sendable {
        let service: Int
        let pace: Int
        /// Segundos desde la medianoche del día de servicio; pueden pasar de 24 h.
        let starts: [TimeInterval]
    }

    enum Failure: Error { case malformed }

    let publisher: String
    let feedVersion: String
    let routes: [Route]
    let stops: [BusStop]
    let patterns: [Pattern]
    let services: [TransitService]
    /// Salidas de cada servicio, para saber si un día viene completo.
    private let tripCounts: [Int]

    init(data: Data) throws {
        let pack = try JSONDecoder().decode(Pack.self, from: data)
        var served = Array(repeating: Set<Int>(), count: pack.stops.count)
        var patterns: [Pattern] = []
        let services = try (pack.services ?? []).map { try $0.service }
        var tripCounts = Array(repeating: 0, count: services.count)
        for raw in pack.patterns {
            guard pack.routes.indices.contains(raw.r), raw.s.count == raw.m.count, raw.s.count >= 2,
                  raw.s.allSatisfy(pack.stops.indices.contains), raw.p.count >= 4, raw.p.count.isMultiple(of: 2)
            else { throw Failure.malformed }
            raw.s.forEach { served[$0].insert(raw.r) }
            let path = Self.decodePath(raw.p)
            let paces = (raw.o ?? []).map { Self.accumulate($0).map { Double($0) * 10 } }
            let departures = (raw.t ?? []).map {
                Departures(service: $0.service, pace: $0.pace, starts: Self.accumulate($0.starts).map { Double($0) * 60 })
            }
            guard paces.allSatisfy({ $0.count == raw.s.count }),
                  departures.allSatisfy({ paces.indices.contains($0.pace) && services.indices.contains($0.service) })
            else { throw Failure.malformed }
            departures.forEach { tripCounts[$0.service] += $0.starts.count }
            patterns.append(Pattern(route: raw.r, headsign: raw.h, stops: raw.s, stopAlongs: raw.m,
                                    path: path, pathAlongs: Geometry.alongs(path), paces: paces, departures: departures))
        }
        let routes = pack.routes.map { Route(name: $0.n, longName: $0.l, color: $0.c, textColor: $0.t) }
        publisher = pack.feed.publisher
        feedVersion = pack.feed.version
        self.routes = routes
        self.patterns = patterns
        self.services = services
        self.tripCounts = tripCounts
        stops = pack.stops.enumerated().map { index, stop in
            BusStop(id: "aty/\(stop.id)", name: stop.n, code: stop.c, latitude: stop.a, longitude: stop.o,
                    routeNames: served[index].sorted().map { routes[$0].name })
        }
    }

    func services(on day: ServiceDay) -> Set<Int> {
        Set(services.indices.filter { services[$0].runs(on: day) })
    }

    /// El paquete trae el servicio de ese día. Cuando vence la temporada quedan
    /// unas cuantas salidas sueltas: con menos de un cuarto de lo normal, los
    /// horarios de ese día no se muestran.
    func hasTimetable(for day: ServiceDay) -> Bool {
        let trips = services(on: day).reduce(0) { $0 + tripCounts[$1] }
        return trips > 0 && trips * 4 >= tripCounts.max() ?? 0
    }

    private static func accumulate(_ values: [Int]) -> [Int] {
        var total = 0
        return values.map { total += $0; return total }
    }

    /// El primer par es absoluto; los demás, diferencias con el anterior (1e-5 grados).
    private static func decodePath(_ values: [Int]) -> [RouteCoordinate] {
        var latitude = 0, longitude = 0
        return stride(from: 0, to: values.count, by: 2).map { index in
            latitude += values[index]
            longitude += values[index + 1]
            return RouteCoordinate(latitude: Double(latitude) / 1e5, longitude: Double(longitude) / 1e5)
        }
    }

    private struct Pack: Decodable {
        struct Feed: Decodable { let publisher: String; let version: String }
        struct Route: Decodable { let n: String; let l: String; let c: String; let t: String }
        struct Stop: Decodable { let id: String; let n: String; let c: String; let a: Double; let o: Double }
        struct Pattern: Decodable {
            let r: Int; let h: String; let s: [Int]; let m: [Double]; let p: [Int]
            let o: [[Int]]?; let t: [Trips]?
        }
        /// [servicio, ritmo, [minutos del día, en diferencias]]
        struct Trips: Decodable {
            let service: Int, pace: Int, starts: [Int]
            init(from decoder: Decoder) throws {
                var values = try decoder.unkeyedContainer()
                service = try values.decode(Int.self)
                pace = try values.decode(Int.self)
                starts = try values.decode([Int].self)
            }
        }
        struct Service: Decodable {
            let d: String; let s: Int; let e: Int; let x: [[Int]]
            var service: TransitService {
                get throws {
                    guard d.count == 7, x.allSatisfy({ $0.count == 2 }) else { throw Failure.malformed }
                    return TransitService(weekdays: d.map { $0 == "1" }, start: s, end: e,
                                          added: Set(x.filter { $0[1] == 1 }.map { $0[0] }),
                                          removed: Set(x.filter { $0[1] == 2 }.map { $0[0] }))
                }
            }
        }
        let feed: Feed
        let routes: [Route]
        let stops: [Stop]
        let patterns: [Pattern]
        let services: [Service]?
    }
}

// MARK: - Geometría local

/// Metros en un plano local. Basta para distancias dentro de una ciudad.
nonisolated enum Geometry {
    struct Point { let x: Double; let y: Double }

    static func project(_ coordinate: CLLocationCoordinate2D, origin: CLLocationCoordinate2D) -> Point {
        Point(x: (coordinate.longitude - origin.longitude) * 111_320 * cos(origin.latitude * .pi / 180),
              y: (coordinate.latitude - origin.latitude) * 111_320)
    }

    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let p = project(b, origin: a)
        return hypot(p.x, p.y)
    }

    /// Metros acumulados hasta cada punto del trazo.
    static func alongs(_ path: [RouteCoordinate]) -> [Double] {
        var total = 0.0
        return path.indices.map { index in
            if index > 0 { total += distance(path[index - 1].coordinate, path[index].coordinate) }
            return total
        }
    }

    /// El punto del trazo a esos metros del inicio.
    static func point(at along: Double, on path: [RouteCoordinate], alongs: [Double]) -> CLLocationCoordinate2D? {
        guard let next = alongs.firstIndex(where: { $0 >= along }), next > 0 else {
            return (along <= 0 ? path.first : path.last)?.coordinate
        }
        let a = path[next - 1], b = path[next], length = alongs[next] - alongs[next - 1]
        let t = length > 0 ? (along - alongs[next - 1]) / length : 0
        return CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                      longitude: a.longitude + (b.longitude - a.longitude) * t)
    }

    /// El punto del trazo más cercano: metros a lo largo y distancia al trazo.
    static func nearest(to coordinate: CLLocationCoordinate2D, on path: [RouteCoordinate],
                        alongs: [Double]) -> (along: Double, distance: Double) {
        guard path.count >= 2 else { return (0, path.first.map { distance($0.coordinate, coordinate) } ?? .infinity) }
        let point = project(coordinate, origin: coordinate)
        var best = (along: 0.0, distance: Double.infinity)
        for index in 1..<path.count {
            let a = project(path[index - 1].coordinate, origin: coordinate)
            let b = project(path[index].coordinate, origin: coordinate)
            let dx = b.x - a.x, dy = b.y - a.y
            let length2 = dx * dx + dy * dy
            let t = length2 == 0 ? 0 : min(max(((point.x - a.x) * dx + (point.y - a.y) * dy) / length2, 0), 1)
            let gap = hypot(point.x - (a.x + t * dx), point.y - (a.y + t * dy))
            if gap < best.distance {
                best = (alongs[index - 1] + t * (alongs[index] - alongs[index - 1]), gap)
            }
        }
        return best
    }

    /// El tramo del trazo entre dos distancias, con los extremos interpolados.
    static func slice(_ path: [RouteCoordinate], alongs: [Double], from start: Double, to end: Double) -> [RouteCoordinate] {
        guard path.count >= 2, end > start else { return [] }
        func point(at along: Double) -> RouteCoordinate {
            let index = min(max(alongs.firstIndex { $0 >= along } ?? alongs.count - 1, 1), alongs.count - 1)
            let span = alongs[index] - alongs[index - 1]
            let t = span == 0 ? 0 : min(max((along - alongs[index - 1]) / span, 0), 1)
            let a = path[index - 1], b = path[index]
            return RouteCoordinate(latitude: a.latitude + t * (b.latitude - a.latitude),
                                   longitude: a.longitude + t * (b.longitude - a.longitude))
        }
        let inner = path.indices.filter { alongs[$0] > start && alongs[$0] < end }.map { path[$0] }
        return [point(at: start)] + inner + [point(at: end)]
    }
}
