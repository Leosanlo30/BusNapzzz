//
//  RoutePlanner.swift
//  BusNap
//
//  Qué ruta tomar para llegar a tu destino, sin transbordos y sin conexión.
//

import Foundation
import CoreLocation

/// Una forma de llegar: súbete en `board`, bájate en `alight`.
nonisolated struct RouteOption: Identifiable, Equatable, Sendable, Codable {
    let id: String
    let route: TransitNetwork.Route
    let headsign: String
    let board: BusStop
    let alight: BusStop
    /// Metros en línea recta de donde estás a la parada de subida.
    let walkToBoard: CLLocationDistance
    /// Metros en línea recta de la parada de bajada a tu destino.
    let walkFromAlight: CLLocationDistance
    /// Paradas que recorres, sin contar la de subida.
    let stopCount: Int
    /// El trazo del camión, de la parada de subida a la de bajada.
    let ridePath: [RouteCoordinate]
    /// Las paradas por las que pasas, sin la de subida y con la de bajada.
    let rideStops: [BusStop]
    /// Metros desde el inicio de `ridePath` hasta cada una de `rideStops`.
    let rideStopAlongs: [Double]
    let rideAlongs: [Double]

    /// Minutos a pie hasta la parada: las calles no van en línea recta.
    var walkMinutesToBoard: Int {
        max(1, Int((walkToBoard * RoutePlanner.streetFactor / RoutePlanner.walkingSpeed).rounded(.up)))
    }

    /// El mismo tramo, con otra caminata hasta la parada de subida.
    func walking(toBoard meters: CLLocationDistance) -> RouteOption {
        RouteOption(id: id, route: route, headsign: headsign, board: board, alight: alight,
                    walkToBoard: meters, walkFromAlight: walkFromAlight, stopCount: stopCount,
                    ridePath: ridePath, rideStops: rideStops, rideStopAlongs: rideStopAlongs, rideAlongs: rideAlongs)
    }

    /// Tus últimas posiciones van sobre este tramo, en su sentido: vas en este camión.
    func follows(_ track: [CLLocationCoordinate2D]) -> Bool {
        RoutePlanner.followedAlong(track, path: ridePath, alongs: rideAlongs) != nil
    }

    /// Estás junto al trazo de este camión.
    func isNear(_ coordinate: CLLocationCoordinate2D) -> Bool {
        Geometry.nearest(to: coordinate, on: ridePath, alongs: rideAlongs).distance <= RoutePlanner.offRoute
    }

    /// Paradas que faltan hasta la de bajada, contándola. `nil` si estás lejos del
    /// trazo o aún en la parada de subida: ahí todavía no vas en el camión.
    func stopsLeft(from coordinate: CLLocationCoordinate2D) -> Int? {
        let here = Geometry.nearest(to: coordinate, on: ridePath, alongs: rideAlongs)
        guard here.distance <= RoutePlanner.offRoute, here.along >= RoutePlanner.boardedDistance else { return nil }
        return rideStopAlongs.filter { $0 > here.along + RoutePlanner.passingStop }.count
    }

    /// Las paradas antes de bajar con que suena en este tramo: las que eligió el
    /// usuario, pero nunca todas. En un tramo de 2 paradas, "2 antes" sonaría al
    /// subir; suena al pasar la primera.
    func wakeStops(_ stopsBefore: Int) -> Int {
        max(1, min(stopsBefore, stopCount - 1))
    }

    /// Metros por la ruta desde donde suena el aviso hasta la parada de bajada:
    /// al pasar la parada anterior a las últimas `wakeStops`.
    func wakeDistance(stopsBefore: Int) -> CLLocationDistance {
        let length = rideAlongs.last ?? 0
        let index = rideStopAlongs.count - 1 - wakeStops(stopsBefore)
        return length - (rideStopAlongs.indices.contains(index) ? rideStopAlongs[index] : 0)
    }

    /// Radio de la geocerca de respaldo alrededor de la parada de bajada. En línea
    /// recta se llega antes que por la ruta: si falla, avisa de más, no de menos.
    /// Deja fuera la parada de subida (en línea recta, como mide iOS la geocerca)
    /// para no sonar mientras esperas el camión.
    func wakeRadius(stopsBefore: Int) -> CLLocationDistance {
        let length = rideAlongs.last ?? 0
        let boardToAlight = Geometry.distance(board.coordinate, alight.coordinate)
        return max(100, min(wakeDistance(stopsBefore: stopsBefore),
                             length - RoutePlanner.boardedDistance, boardToAlight - RoutePlanner.boardedDistance))
    }

    /// Posición (0…1) de cada parada que falta, en lo que queda del viaje.
    /// `nil` si estás lejos del trazo: ahí no se puede saber.
    func stopsAhead(from coordinate: CLLocationCoordinate2D) -> [Double]? {
        guard let length = rideAlongs.last else { return nil }
        let here = Geometry.nearest(to: coordinate, on: ridePath, alongs: rideAlongs)
        guard here.distance <= RoutePlanner.offRoute else { return nil }
        let remaining = length - here.along
        guard remaining > 0 else { return [] }
        return rideStopAlongs
            .filter { $0 > here.along + RoutePlanner.passingStop }
            .map { min(($0 - here.along) / remaining, 1) }
    }
}

/// Cómo llegar: una ruta, o dos con un transbordo.
nonisolated struct Journey: Identifiable, Equatable, Sendable, Codable {
    let legs: [RouteOption]

    var id: String { legs.map(\.id).joined(separator: "+") }
    var first: RouteOption { legs[0] }
    var last: RouteOption { legs[legs.count - 1] }
    var hasTransfer: Bool { legs.count > 1 }
    /// "R12 + R64"
    var routeNames: String { legs.map(\.route.name).joined(separator: " + ") }
}

/// Dónde bajarte de un camión para tomar el siguiente.
nonisolated struct Transfer: Equatable, Sendable {
    /// Cuántos cambios van antes de este.
    let index: Int
    /// El camión del que te bajas, en su parada de bajada.
    let from: RouteOption
    /// El que tomas después.
    let to: RouteOption

    /// "Ahí tomas la R907", o "Camina 4 min a TAME 68 y toma la R907".
    var instruction: String {
        guard to.walkToBoard >= 40 else { return "Ahí tomas la \(to.route.name)" }
        return "Camina \(to.walkMinutesToBoard) min a \(to.board.displayName) y toma la \(to.route.name)"
    }
}

nonisolated enum RoutePlanner {
    /// Lo más que se camina a una parada.
    static let maxWalk: CLLocationDistance = 500
    /// Más lejos que esto del trazo, ya no vas en ese camión.
    static let offRoute: CLLocationDistance = 150
    /// Una parada a menos de esto ya quedó atrás: el camión está en ella.
    static let passingStop: CLLocationDistance = 15
    /// Ya avanzaste esto desde la parada de subida: vas en el camión.
    static let boardedDistance: CLLocationDistance = 60
    /// "Despiértame 1 o 2 paradas antes de bajarme".
    static let stopsBeforeOptions = [1, 2]
    /// Metros por minuto.
    static let walkingSpeed = 75.0
    static let busSpeed = 300.0
    /// Caminar cansa más que ir sentado: cada minuto a pie cuenta doble.
    static let walkPenalty = 2.0
    static let streetFactor = 1.3

    /// Las mejores rutas directas, una por ruta, de la que menos cuesta a la que más.
    static func options(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                        in network: TransitNetwork, limit: Int = 3) -> [RouteOption] {
        let nearOrigin = walkable(network.stops, from: origin)
        let nearDestination = walkable(network.stops, from: destination)
        guard !nearOrigin.isEmpty, !nearDestination.isEmpty else { return [] }

        var best: [Int: (cost: Double, option: RouteOption)] = [:]
        for (patternIndex, pattern) in network.patterns.enumerated() {
            // La mejor subida vista hasta ahora; el costo del viaje se suma al bajar.
            var board: (position: Int, cost: Double)?
            for position in pattern.stops.indices {
                let stop = pattern.stops[position]
                let along = pattern.stopAlongs[position]
                if let current = board, let walk = nearDestination[stop], position > current.position {
                    let cost = current.cost + along / busSpeed + minutes(walking: walk)
                    if cost < best[pattern.route]?.cost ?? .infinity {
                        best[pattern.route] = (cost, option(network, patternIndex, from: current.position, to: position,
                                                            walkToBoard: nearOrigin[pattern.stops[current.position]] ?? 0,
                                                            walkFromAlight: walk))
                    }
                }
                if let walk = nearOrigin[stop] {
                    let cost = minutes(walking: walk) - along / busSpeed
                    if cost < board?.cost ?? .infinity { board = (position, cost) }
                }
            }
        }
        return best.values.sorted { $0.cost < $1.cost }.prefix(limit).map(\.option)
    }

    /// Lo más que se camina para cambiar de camión.
    static let transferWalk: CLLocationDistance = 250
    /// Esperar otro camión: cuenta como 8 minutos.
    static let transferPenalty = 8.0
    /// Con transbordo, cada camión recorre al menos esto: una sola parada se camina.
    static let minimumLegStops = 2

    /// Rutas directas; si no hay ninguna, las mejores con un transbordo.
    static func journeys(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                         in network: TransitNetwork, limit: Int = 3) -> [Journey] {
        let direct = options(from: origin, to: destination, in: network, limit: limit)
        if !direct.isEmpty { return direct.map { Journey(legs: [$0]) } }
        return transfers(from: origin, to: destination, in: network, limit: limit)
    }

    private struct Ride { let cost: Double; let pattern: Int; let board: Int; let alight: Int; let walk: Double }

    // MARK: En qué camión vas

    /// Más lejos que esto de una línea, tu recorrido no va sobre ella.
    static let onLine: CLLocationDistance = 50
    /// Lo que hay que avanzar sobre una línea para saber que vas en ella.
    static let rideEvidence: CLLocationDistance = 100

    /// El camión en el que vas, por tus últimas posiciones en orden, y dónde
    /// bajarte para llegar a pie a `target`. `nil` si ninguna ruta encaja.
    static func ride(along track: [CLLocationCoordinate2D], to target: CLLocationCoordinate2D,
                     within walkLimit: CLLocationDistance = maxWalk, in network: TransitNetwork) -> RouteOption? {
        var best: (cost: Double, option: RouteOption)?
        for (patternIndex, pattern) in network.patterns.enumerated() {
            guard let now = followedAlong(track, path: pattern.path, alongs: pattern.pathAlongs) else { continue }
            // La última parada que pasaste cuenta como la de subida.
            let board = pattern.stopAlongs.lastIndex { $0 <= now } ?? 0
            for position in pattern.stops.indices
            where position > board && pattern.stopAlongs[position] > now + passingStop {
                let walk = Geometry.distance(network.stops[pattern.stops[position]].coordinate, target)
                guard walk <= walkLimit else { continue }
                let cost = (pattern.stopAlongs[position] - now) / busSpeed + minutes(walking: walk)
                if cost < best?.cost ?? .infinity {
                    best = (cost, option(network, patternIndex, from: board, to: position,
                                         walkToBoard: 0, walkFromAlight: walk))
                }
            }
        }
        return best?.option
    }

    /// Metros recorridos sobre la línea en la última posición, si todas van sobre
    /// ella (a menos de `onLine`), en su sentido y avanzando al menos `rideEvidence`.
    static func followedAlong(_ track: [CLLocationCoordinate2D], path: [RouteCoordinate],
                              alongs pathAlongs: [Double]) -> Double? {
        guard track.count >= 2 else { return nil }
        var alongs: [Double] = []
        for point in track {
            let hit = Geometry.nearest(to: point, on: path, alongs: pathAlongs)
            guard hit.distance <= onLine else { return nil }
            alongs.append(hit.along)
        }
        guard let first = alongs.first, let now = alongs.last,
              zip(alongs, alongs.dropFirst()).allSatisfy({ $1 >= $0 - passingStop }),
              now - first >= rideEvidence else { return nil }
        return now
    }

    /// Vas en otro camión que el del plan: la ruta desde ahí y el tramo en que vas.
    /// Primero, si es el de otra opción sugerida, esa opción. Si no, directo a tu
    /// destino si ese camión llega, o hasta donde tomas alguno de los que faltan.
    /// `nil` si ese camión no te acerca: se queda el plan que tenías.
    static func replan(_ journey: Journey, after done: Int, alternatives: [Journey] = [],
                       track: [CLLocationCoordinate2D], destination: CLLocationCoordinate2D,
                       in network: TransitNetwork) -> (journey: Journey, leg: Int)? {
        // Varias rutas comparten calle: primero las que te dejan en la misma etapa
        // del viaje (si aún no cambias de camión, el primero de esa opción).
        let others = alternatives.filter { $0 != journey }
        for sameStage in [true, false] {
            for other in others {
                for leg in other.legs.indices where (leg == done) == sameStage && other.legs[leg].follows(track) {
                    return (other, leg)
                }
            }
        }
        if let direct = ride(along: track, to: destination, in: network) {
            return (Journey(legs: [direct]), 0)
        }
        for next in journey.legs.indices.dropFirst(done + 1) {
            let board = journey.legs[next].board.coordinate
            if let ride = ride(along: track, to: board, within: transferWalk, in: network) {
                let rest = journey.legs[next...]
                return (Journey(legs: [ride, rest.first!.walking(toBoard: ride.walkFromAlight)] + rest.dropFirst()), 0)
            }
        }
        return nil
    }

    private static func transfers(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                                  in network: TransitNetwork, limit: Int) -> [Journey] {
        let nearOrigin = walkable(network.stops, from: origin)
        let nearDestination = walkable(network.stops, from: destination)
        guard !nearOrigin.isEmpty, !nearDestination.isEmpty else { return [] }

        // 1. La forma más barata de llegar en un camión a cada parada.
        var firstRide: [Int: Ride] = [:]
        for (patternIndex, pattern) in network.patterns.enumerated() {
            var board: (position: Int, cost: Double, walk: Double)?
            for position in pattern.stops.indices {
                let stop = pattern.stops[position], along = pattern.stopAlongs[position]
                if let current = board, position - current.position >= minimumLegStops {
                    let cost = current.cost + along / busSpeed
                    if cost < firstRide[stop]?.cost ?? .infinity {
                        firstRide[stop] = Ride(cost: cost, pattern: patternIndex, board: current.position,
                                               alight: position, walk: current.walk)
                    }
                }
                if let walk = nearOrigin[stop] {
                    let cost = minutes(walking: walk) - along / busSpeed
                    if cost < board?.cost ?? .infinity { board = (position, cost, walk) }
                }
            }
        }

        // 2. Caminar un poco para cambiar de camión.
        let grid = StopGrid(network.stops)
        var transferAt: [Int: (cost: Double, from: Int, walk: Double)] = [:]
        for (stop, ride) in firstRide {
            for (other, walk) in grid.stops(near: network.stops[stop].coordinate, within: transferWalk) {
                let cost = ride.cost + minutes(walking: walk) + transferPenalty
                if cost < transferAt[other]?.cost ?? .infinity { transferAt[other] = (cost, stop, walk) }
            }
        }

        // 3. El segundo camión, de otra ruta, hasta cerca del destino.
        var best: [String: (cost: Double, journey: Journey)] = [:]
        for (patternIndex, pattern) in network.patterns.enumerated() {
            var board: (position: Int, cost: Double, stop: Int)?
            for position in pattern.stops.indices {
                let stop = pattern.stops[position], along = pattern.stopAlongs[position]
                if let current = board, position - current.position >= minimumLegStops, let walk = nearDestination[stop],
                   let transfer = transferAt[current.stop], let ride = firstRide[transfer.from],
                   network.patterns[ride.pattern].route != pattern.route {
                    let cost = current.cost + along / busSpeed + minutes(walking: walk)
                    let key = "\(network.patterns[ride.pattern].route)-\(pattern.route)"
                    if cost < best[key]?.cost ?? .infinity {
                        let first = option(network, ride.pattern, from: ride.board, to: ride.alight,
                                           walkToBoard: ride.walk, walkFromAlight: transfer.walk)
                        let second = option(network, patternIndex, from: current.position, to: position,
                                            walkToBoard: transfer.walk, walkFromAlight: walk)
                        best[key] = (cost, Journey(legs: [first, second]))
                    }
                }
                if let transfer = transferAt[stop], firstRide[transfer.from].map({ network.patterns[$0.pattern].route != pattern.route }) ?? false {
                    let cost = transfer.cost - along / busSpeed
                    if cost < board?.cost ?? .infinity { board = (position, cost, stop) }
                }
            }
        }
        return best.values.sorted { $0.cost < $1.cost }.prefix(limit).map(\.journey)
    }

    private static func minutes(walking meters: Double) -> Double {
        meters * streetFactor / walkingSpeed * walkPenalty
    }

    /// Índice de parada → metros, solo las que quedan a pie.
    private static func walkable(_ stops: [BusStop], from point: CLLocationCoordinate2D) -> [Int: Double] {
        // Un recuadro primero: descarta casi todo sin calcular distancias.
        let latitudeSpan = maxWalk / 111_320
        let longitudeSpan = maxWalk / (111_320 * cos(point.latitude * .pi / 180))
        var result: [Int: Double] = [:]
        for (index, stop) in stops.enumerated()
        where abs(stop.latitude - point.latitude) < latitudeSpan && abs(stop.longitude - point.longitude) < longitudeSpan {
            let meters = Geometry.distance(point, stop.coordinate)
            if meters <= maxWalk { result[index] = meters }
        }
        return result
    }

    private static func option(_ network: TransitNetwork, _ patternIndex: Int, from boardPosition: Int, to alightPosition: Int,
                               walkToBoard: Double, walkFromAlight: Double) -> RouteOption {
        let pattern = network.patterns[patternIndex]
        let start = pattern.stopAlongs[boardPosition]
        let path = Geometry.slice(pattern.path, alongs: pattern.pathAlongs, from: start, to: pattern.stopAlongs[alightPosition])
        let rideAlongs = Geometry.alongs(path)
        // Las distancias del paquete, llevadas a la escala del tramo recortado.
        let scale = (pattern.stopAlongs[alightPosition] - start) > 0
            ? (rideAlongs.last ?? 0) / (pattern.stopAlongs[alightPosition] - start) : 1
        let positions = (boardPosition + 1)...alightPosition
        return RouteOption(
            id: "\(patternIndex)-\(boardPosition)-\(alightPosition)",
            route: network.routes[pattern.route],
            headsign: pattern.headsign,
            board: network.stops[pattern.stops[boardPosition]],
            alight: network.stops[pattern.stops[alightPosition]],
            walkToBoard: walkToBoard,
            walkFromAlight: walkFromAlight,
            stopCount: positions.count,
            ridePath: path,
            rideStops: positions.map { network.stops[pattern.stops[$0]] },
            rideStopAlongs: positions.map { (pattern.stopAlongs[$0] - start) * scale },
            rideAlongs: rideAlongs)
    }
}

/// Paradas por cuadrícula de ~250 m, para encontrar las cercanas sin recorrerlas todas.
private nonisolated struct StopGrid {
    private static let cell = 0.0025
    private let stops: [BusStop]
    private var cells: [Int64: [Int]] = [:]

    init(_ stops: [BusStop]) {
        self.stops = stops
        for (index, stop) in stops.enumerated() {
            cells[Self.key(stop.latitude, stop.longitude), default: []].append(index)
        }
    }

    private static func key(_ latitude: Double, _ longitude: Double) -> Int64 {
        Int64((latitude / cell).rounded(.down)) * 1_000_000 + Int64((longitude / cell).rounded(.down))
    }

    func stops(near point: CLLocationCoordinate2D, within meters: Double) -> [(Int, Double)] {
        let row = Int64((point.latitude / Self.cell).rounded(.down))
        let column = Int64((point.longitude / Self.cell).rounded(.down))
        var result: [(Int, Double)] = []
        for dr in -1...1 {
            for dc in -1...1 {
                for index in cells[(row + Int64(dr)) * 1_000_000 + column + Int64(dc)] ?? [] {
                    let distance = Geometry.distance(point, stops[index].coordinate)
                    if distance <= meters { result.append((index, distance)) }
                }
            }
        }
        return result
    }
}

// MARK: - Directorio

/// Rutas sugeridas para un viaje.
protocol TransitPlanning: Sendable {
    func journeys(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) async -> [Journey]
    /// Vas en otro camión que el del plan: la ruta desde ahí y el tramo en que vas, o `nil`.
    func replan(_ journey: Journey, after done: Int, alternatives: [Journey], track: [CLLocationCoordinate2D],
                destination: CLLocationCoordinate2D) async -> (journey: Journey, leg: Int)?
}

/// Las rutas de Mérida incluidas en la app. El archivo se lee en la primera consulta.
actor TransitDirectory: TransitPlanning {
    private let url: URL?
    private var cached: TransitNetwork?

    init(url: URL? = Bundle.main.url(forResource: "rutas_merida", withExtension: "json")) {
        self.url = url
    }

    init(network: TransitNetwork) {
        url = nil
        cached = network
    }

    func journeys(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) -> [Journey] {
        guard let network = load() else { return [] }
        return RoutePlanner.journeys(from: origin, to: destination, in: network)
    }

    func replan(_ journey: Journey, after done: Int, alternatives: [Journey], track: [CLLocationCoordinate2D],
                destination: CLLocationCoordinate2D) -> (journey: Journey, leg: Int)? {
        guard let network = load() else { return nil }
        return RoutePlanner.replan(journey, after: done, alternatives: alternatives, track: track,
                                   destination: destination, in: network)
    }

    private func load() -> TransitNetwork? {
        if let cached { return cached }
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        cached = try? TransitNetwork(data: data)
        return cached
    }
}
