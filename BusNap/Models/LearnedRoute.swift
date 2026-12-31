//
//  LearnedRoute.swift
//  BusNap
//
//  Una ruta que tú le enseñaste a BusNap viajando. Solo está en el teléfono.
//

import CoreLocation
import Foundation

/// Los colores del letrero. Todos aguantan el número en tinta oscura.
nonisolated enum LearnedColor: String, CaseIterable, Codable, Sendable, Identifiable {
    case verde, naranja, azul, rojo, gris

    var id: String { rawValue }
    var label: String {
        switch self {
        case .verde: String(localized: "Verde")
        case .naranja: String(localized: "Naranja")
        case .azul: String(localized: "Azul")
        case .rojo: String(localized: "Rojo")
        case .gris: String(localized: "Gris")
        }
    }
    var hex: String {
        switch self {
        case .verde: "8FCB74"
        case .naranja: "E9A23B"
        case .azul: "7DB7F0"
        case .rojo: "E98B93"
        case .gris: "D9D9DE"
        }
    }
    static let ink = "06191D"
}

nonisolated struct LearnedRoute: Codable, Equatable, Identifiable, Sendable {

    /// Un viaje en ese camión.
    struct Ride: Codable, Equatable, Sendable {
        let date: Date
        let meters: Double
        let seconds: TimeInterval
        /// Metros por minuto en lo último del viaje: ahí se cuenta el aviso.
        let endPace: Double
        /// Dónde se detuvo el camión.
        let halts: [RouteCoordinate]
        /// El hueco más grande sin GPS, en metros.
        let gap: Double
    }

    let id: UUID
    var name: String
    var color: LearnedColor
    var destination: Destination
    /// Por dónde va el camión, de donde te subiste a donde te bajas.
    var path: [RouteCoordinate]
    var rides: [Ride]
    /// Lo elegiste tú: "Usar paradas".
    var usesStops = false
    /// Ya se te preguntó por las paradas.
    var askedStops = false

    /// Mientras no le pones nombre.
    static var unnamed: String { String(localized: "Mi camión") }
    /// Viajes antes de contar paradas: un semáforo en rojo una vez parece parada.
    static let ridesToLearnStops = 4
    /// En cuántos de esos viajes se detuvo ahí.
    static let haltShare = 0.7

    /// Lo que falta por enseñarle.
    var isLearning: Bool { rides.count < Self.ridesToLearnStops }
    var length: Double { Geometry.alongs(path).last ?? 0 }

    /// Metros por minuto. Si lo último va más rápido, manda eso: el aviso puede
    /// adelantarse un poco, no atrasarse.
    var metersPerMinute: Double {
        guard !rides.isEmpty else { return RoutePlanner.busSpeed }
        return max(Self.median(rides.map { $0.meters / max($0.seconds / 60, 1) }), Self.median(rides.map(\.endPace)))
    }

    /// Lo que tarda el camión de punta a punta.
    var minutes: Int {
        let pace = Self.median(rides.map { $0.meters / max($0.seconds / 60, 1) })
        return pace > 0 ? max(1, Int((length / pace).rounded())) : 0
    }

    /// Dónde se detiene casi siempre, en metros desde el inicio. Vacío mientras aprende.
    var stopAlongs: [Double] {
        guard !isLearning else { return [] }
        let alongs = Geometry.alongs(path), length = alongs.last ?? 0
        var seen: [(ride: Int, along: Double)] = []
        for (index, ride) in rides.enumerated() {
            for halt in ride.halts {
                let hit = Geometry.nearest(to: halt.coordinate, on: path, alongs: alongs)
                // En las puntas es donde te subes y te bajas.
                guard hit.distance <= 60, hit.along > 150, hit.along < length - 150 else { continue }
                seen.append((index, hit.along))
            }
        }
        seen.sort { $0.along < $1.along }
        var groups: [[(ride: Int, along: Double)]] = []
        for halt in seen {
            if let first = groups.last?.first, halt.along - first.along <= 80 {
                groups[groups.count - 1].append(halt)
            } else {
                groups.append([halt])
            }
        }
        let needed = Int((Double(rides.count) * Self.haltShare).rounded(.up))
        return groups.filter { Set($0.map(\.ride)).count >= needed }.map { Self.median($0.map(\.along)) }
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted(), middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }
}

// MARK: - Como viaje

/// Lo que un tramo sabe cuando la ruta la enseñaste tú.
nonisolated struct LearnedRide: Codable, Equatable, Sendable {
    let route: UUID
    let metersPerMinute: Double
    let minutes: Int
    /// Sin paradas conocidas, el aviso va por minutos.
    let countsStops: Bool
}

extension LearnedRoute {

    /// El letrero del camión.
    nonisolated var sign: TransitNetwork.Route {
        .init(name: name, longName: "", color: color.hex, textColor: LearnedColor.ink)
    }

    /// El viaje en este camión, si te sirve desde donde estás: cerca de donde te
    /// subes, o ya sobre su camino. `nil` si no.
    nonisolated func journey(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) -> Journey? {
        let alongs = Geometry.alongs(path)
        guard let start = path.first, let end = path.last, let length = alongs.last,
              Geometry.distance(end.coordinate, destination) <= RoutePlanner.maxWalk else { return nil }

        var from = 0.0, board = start.coordinate, walk = Geometry.distance(origin, start.coordinate)
        let here = Geometry.nearest(to: origin, on: path, alongs: alongs)
        if walk > RoutePlanner.maxWalk {
            guard here.distance <= 100 else { return nil }
            (from, walk) = (here.along, here.distance)
            board = Geometry.point(at: from, on: path, alongs: alongs) ?? origin
        }
        // Menos que esto se camina.
        guard length - from >= 800 else { return nil }

        let ride = from > 0 ? Geometry.slice(path, alongs: alongs, from: from, to: length) : path
        let rideAlongs = Geometry.alongs(ride), rideLength = rideAlongs.last ?? 0
        let known = usesStops ? stopAlongs.map { $0 - from }.filter { $0 > 150 } : []
        func stop(_ number: Int, _ name: String, _ point: CLLocationCoordinate2D) -> BusStop {
            BusStop(id: "\(id)-\(number)", name: name, code: "", latitude: point.latitude, longitude: point.longitude,
                    routeNames: [self.name])
        }
        let between = known.enumerated().map { index, along in
            stop(index + 1, String(localized: "Parada \(index + 1)"), Geometry.point(at: along, on: ride, alongs: rideAlongs) ?? end.coordinate)
        }
        let alight = stop(known.count + 1, String(localized: "Donde te bajas"), end.coordinate)
        return Journey(legs: [
            RouteOption(id: "aprendida-\(id)", route: sign, headsign: "",
                        board: stop(0, from > 0 ? String(localized: "Donde estás") : String(localized: "Donde te subiste"), board), alight: alight,
                        walkToBoard: walk, walkFromAlight: Geometry.distance(end.coordinate, destination),
                        stopCount: known.count + 1, ridePath: ride, rideStops: between + [alight],
                        rideStopAlongs: known + [rideLength], rideAlongs: rideAlongs,
                        learned: LearnedRide(route: id, metersPerMinute: metersPerMinute, minutes: minutes,
                                             countsStops: !known.isEmpty)),
        ])
    }
}
