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
    /// Horarios programados en la parada de subida; `nil` si no hay para ese día.
    var times: StopTimes?
    /// Metros por las calles hasta la parada de subida y desde la de bajada; `nil` si
    /// no se encontró el camino: entonces se calculan con la línea recta.
    var streetsToBoard: CLLocationDistance?
    var streetsFromAlight: CLLocationDistance?
    /// La ruta la enseñaste tú; `nil` si es del Va y Ven.
    var learned: LearnedRide?

    /// Minutos a pie hasta la parada, por el camino que se dibuja.
    var walkMinutesToBoard: Int {
        max(1, Int((walkedToBoard / RoutePlanner.walkingSpeed).rounded(.up)))
    }

    /// Lo que de verdad se camina: las calles no van en línea recta.
    var walkedToBoard: CLLocationDistance { streetsToBoard ?? walkToBoard * RoutePlanner.streetFactor }
    var walkedFromAlight: CLLocationDistance { streetsFromAlight ?? walkFromAlight * RoutePlanner.streetFactor }

    /// El mismo tramo, con otra caminata hasta la parada de subida.
    func walking(toBoard meters: CLLocationDistance, streets: CLLocationDistance? = nil) -> RouteOption {
        RouteOption(id: id, route: route, headsign: headsign, board: board, alight: alight,
                    walkToBoard: meters, walkFromAlight: walkFromAlight, stopCount: stopCount,
                    ridePath: ridePath, rideStops: rideStops, rideStopAlongs: rideStopAlongs, rideAlongs: rideAlongs,
                    times: times, streetsToBoard: streets, streetsFromAlight: streetsFromAlight, learned: learned)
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

    /// Lo mismo, con el aviso en minutos: lo que avanza el camión en ese tiempo a su
    /// ritmo programado. En un tramo corto suena al pasar la primera parada, no al subir.
    func wakeDistance(minutesBefore minutes: Int) -> CLLocationDistance {
        min(Double(minutes) * metersPerMinute, wakeDistance(stopsBefore: stopCount))
    }

    /// Los minutos que de verdad quedan al sonar: menos que los pedidos en un tramo corto.
    func wakeMinutes(_ minutes: Int) -> Int {
        max(1, Int((wakeDistance(minutesBefore: minutes) / metersPerMinute).rounded()))
    }

    var metersPerMinute: Double {
        if let learned { return learned.metersPerMinute }
        guard let pass = times?.passes.first, let length = rideAlongs.last, length > 0,
              pass.alight > pass.board else { return RoutePlanner.busSpeed }
        return length / (pass.alight.timeIntervalSince(pass.board) / 60)
    }

    /// Cuántas de las últimas paradas caben en esos metros, con la de bajada.
    func stopsWithin(_ meters: CLLocationDistance) -> Int {
        let start = (rideAlongs.last ?? 0) - meters
        return max(1, rideStopAlongs.filter { $0 > start + RoutePlanner.passingStop }.count)
    }

    /// Dónde va el camión cuando faltan esos metros para bajarte.
    func coordinate(metersLeft: CLLocationDistance) -> CLLocationCoordinate2D {
        Geometry.point(at: (rideAlongs.last ?? 0) - metersLeft, on: ridePath, alongs: rideAlongs) ?? alight.coordinate
    }

    /// Metros por la ruta que faltan hasta la parada de bajada.
    func distanceLeft(from coordinate: CLLocationCoordinate2D) -> CLLocationDistance {
        (rideAlongs.last ?? 0) - Geometry.nearest(to: coordinate, on: ridePath, alongs: rideAlongs).along
    }

    /// Radio de la geocerca de respaldo alrededor de la parada de bajada. En línea
    /// recta se llega antes que por la ruta: si falla, avisa de más, no de menos.
    /// Deja fuera la parada de subida (en línea recta, como mide iOS la geocerca)
    /// para no sonar mientras esperas el camión.
    func wakeRadius(stopsBefore: Int) -> CLLocationDistance {
        wakeRadius(wakeDistance(stopsBefore: stopsBefore))
    }

    func wakeRadius(minutesBefore minutes: Int) -> CLLocationDistance {
        wakeRadius(wakeDistance(minutesBefore: minutes))
    }

    private func wakeRadius(_ distance: CLLocationDistance) -> CLLocationDistance {
        let length = rideAlongs.last ?? 0
        let boardToAlight = Geometry.distance(board.coordinate, alight.coordinate)
        return max(100, min(distance,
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
    var learned: LearnedRide? { first.learned }
    /// Se sabe dónde para el camión: el aviso puede ir por paradas.
    var countsStops: Bool { learned?.countsStops ?? true }
    /// "R12 + R64"
    var routeNames: String { legs.map(\.route.name).joined(separator: " + ") }
    /// Minutos a pie en total, contando la llegada a tu destino.
    var walkMinutes: Int {
        let meters = legs.reduce(last.walkedFromAlight) { $0 + $1.walkedToBoard }
        return Int((meters / RoutePlanner.walkingSpeed).rounded())
    }

    /// El mismo viaje, con lo que miden sus caminatas (`WalkRouter.walks`).
    func measured(with walks: [[RouteCoordinate]]) -> Journey {
        guard walks.count == legs.count + 1 else { return self }
        let meters = walks.map(WalkRouter.length)
        return Journey(legs: legs.enumerated().map { index, leg in
            var leg = leg
            leg.streetsToBoard = meters[index]
            leg.streetsFromAlight = meters[index + 1]
            return leg
        })
    }

    /// A qué hora llegas a cada parada de subida y en cuál camión te toca, según
    /// lo programado. Sin horarios en un tramo, los que siguen quedan sin hora.
    func plan(leavingAt date: Date) -> [(reach: Date, pass: StopTimes.Pass?)] {
        var from: Date? = date
        return legs.map { leg in
            guard let start = from else { return (date, nil) }
            let reach = start.addingTimeInterval(leg.walkedToBoard / RoutePlanner.walkingSpeed * 60)
            let pass = leg.times?.next(after: reach)
            from = pass?.alight
            return (reach, pass)
        }
    }

    /// Un renglón por camión: cada cuánto pasa y el que alcanzas. Del segundo, solo
    /// la frecuencia: su hora depende de a cuál te subiste primero.
    func notes(leavingAt date: Date) -> [String?] {
        let plan = plan(leavingAt: date)
        return legs.indices.map { index in
            guard let times = legs[index].times else { return nil }
            if index == 0 { return times.line(arriving: plan[index].reach) }
            guard plan[index - 1].pass != nil else { return nil }
            guard plan[index].pass != nil else { return StopTimes.overByThen }
            return times.headway(at: plan[index].reach).map { String(localized: "Cada \($0) min") } ?? times.line(arriving: plan[index].reach)
        }
    }

    /// A qué hora está programado que te bajes en tu parada.
    func arrival(leavingAt date: Date) -> Date? {
        plan(leavingAt: date).last?.pass?.alight
    }

    /// Hay horario, pero a esa hora algún camión ya no pasa: no se llega hoy por aquí.
    func isOver(leavingAt date: Date) -> Bool {
        let plan = plan(leavingAt: date)
        return legs.indices.contains { index in
            legs[index].times != nil && plan[index].pass == nil && (index == 0 || plan[index - 1].pass != nil)
        }
    }

    /// Por qué conviene esta y no las otras; `nil` si la diferencia no se nota.
    func advantage(over others: [Journey], at date: Date) -> String? {
        let others = others.filter { $0 != self }
        // De una ruta aprendida no hay horario: no se puede comparar.
        guard !others.isEmpty, learned == nil, others.allSatisfy({ $0.learned == nil }) else { return nil }
        // La que llega antes con las horas que se ven en pantalla, no la que pasa más seguido.
        let arrivals = others.compactMap { $0.arrival(leavingAt: date) }
        if let mine = arrival(leavingAt: date), !arrivals.isEmpty,
           arrivals.allSatisfy({ mine.addingTimeInterval(60) <= $0 }) {
            return String(localized: "Más rápida")
        }
        if walkMinutes + 2 <= others.map(\.walkMinutes).min() ?? 0 { return String(localized: "Caminas menos") }
        return nil
    }
}

/// Lo que se revisó para sugerir una ruta. Lo que se anima sale de aquí.
nonisolated struct RouteSearch: Equatable, Sendable {
    var journeys: [Journey] = []
    /// Paradas a pie de donde estás y de tu destino.
    var nearby: [RouteCoordinate] = []
    /// Por dónde se camina en cada viaje, por su `id`: a cada parada de subida y, al
    /// final, a tu destino.
    var walks: [String: [[RouteCoordinate]]] = [:]
}

/// Dónde bajarte de un camión para tomar el siguiente.
nonisolated struct Transfer: Equatable, Sendable {
    /// Cuántos cambios van antes de este.
    let index: Int
    /// El camión del que te bajas, en su parada de bajada.
    let from: RouteOption
    /// El que tomas después.
    let to: RouteOption

    /// "Toma ahí la R907", o "Toma la R907 en TAME 68".
    var instruction: String {
        guard to.walkToBoard >= 40 else { return String(localized: "Toma ahí \(to.route.called)") }
        return String(localized: "Toma \(to.route.called) en \(to.board.displayName)")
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
    /// Metros por segundo: más rápido que esto ya no vas caminando (≈ 11 km/h).
    static let ridingSpeed: CLLocationSpeed = 3
    /// "Despiértame 1 o 2 paradas antes de bajarme".
    static let stopsBeforeOptions = [1, 2]
    /// Metros por minuto.
    static let walkingSpeed = 75.0
    static let busSpeed = 300.0
    /// Caminar cansa más que ir sentado: cada minuto a pie cuenta doble.
    static let walkPenalty = 2.0
    static let streetFactor = 1.3

    /// Un viaje directo posible, antes de armar su trazo.
    private struct Direct { let pattern: Int; let board: Int; let alight: Int; let walk: Double; let walkAfter: Double; var cost: Double }

    /// Las mejores rutas directas, una por ruta, de la que menos cuesta a la que
    /// más. Con horarios, la espera cuenta: media frecuencia.
    static func options(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                        in network: TransitNetwork, limit: Int = 3, timetable: Timetable? = nil) -> [RouteOption] {
        Array(allOptions(from: origin, to: destination, in: network, limit: limit, timetable: timetable))
    }

    private static func allOptions(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                                   in network: TransitNetwork, limit: Int, timetable: Timetable?) -> [RouteOption] {
        let nearOrigin = walkable(network.stops, from: origin)
        let nearDestination = walkable(network.stops, from: destination)
        guard !nearOrigin.isEmpty, !nearDestination.isEmpty else { return [] }

        var candidates: [Direct] = []
        for (patternIndex, pattern) in network.patterns.enumerated() {
            // La mejor subida vista hasta ahora; el costo del viaje se suma al bajar.
            var board: (position: Int, cost: Double)?
            var best: Direct?
            for position in pattern.stops.indices {
                let stop = pattern.stops[position]
                let along = pattern.stopAlongs[position]
                if let current = board, let walk = nearDestination[stop], position > current.position {
                    let cost = current.cost + along / busSpeed + minutes(walking: walk)
                    if cost < best?.cost ?? .infinity {
                        best = Direct(pattern: patternIndex, board: current.position, alight: position,
                                      walk: nearOrigin[pattern.stops[current.position]] ?? 0, walkAfter: walk, cost: cost)
                    }
                }
                if let walk = nearOrigin[stop] {
                    let cost = minutes(walking: walk) - along / busSpeed
                    if cost < board?.cost ?? .infinity { board = (position, cost) }
                }
            }
            if let best { candidates.append(best) }
        }

        var byRoute: [Int: (ride: Direct, runs: Bool)] = [:]
        for var ride in candidates {
            let pattern = network.patterns[ride.pattern]
            let times = timetable?.stopTimes(route: pattern.route, from: pattern.stops[ride.board], to: pattern.stops[ride.alight])
            let wait = timetable.flatMap { table in
                times?.wait(arriving: table.now.addingTimeInterval(ride.walk * streetFactor / walkingSpeed * 60))
            }
            let runs = times == nil || wait != nil
            ride.cost += runs ? (wait ?? 0) / 60 : noService
            if ride.cost < byRoute[pattern.route]?.ride.cost ?? .infinity { byRoute[pattern.route] = (ride, runs) }
        }
        // Una ruta que hoy ya no pasa solo se sugiere si no queda ninguna otra.
        let running = byRoute.values.filter(\.runs)
        let usable = running.isEmpty ? Array(byRoute.values) : running
        let options = usable.sorted { ($0.ride.cost, $0.ride.pattern) < ($1.ride.cost, $1.ride.pattern) }.prefix(limit).map { item in
            option(network, item.ride.pattern, from: item.ride.board, to: item.ride.alight,
                   walkToBoard: item.ride.walk, walkFromAlight: item.ride.walkAfter, timetable: timetable)
        }
        return options
    }

    /// Lo que cuesta una ruta que hoy ya no pasa: queda al final.
    private static let noService = 600.0

    /// Lo más que se camina para cambiar de camión.
    static let transferWalk: CLLocationDistance = 250
    /// Esperar otro camión cuando no hay horarios: cuenta como 8 minutos.
    static let transferPenalty = 8.0
    /// Con transbordo, cada camión recorre al menos esto: una sola parada se camina.
    static let minimumLegStops = 2

    /// Rutas directas; si no hay ninguna (o ya no pasan), las mejores con un transbordo.
    static func journeys(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                         in network: TransitNetwork, limit: Int = 3, at date: Date? = nil) -> [Journey] {
        search(from: origin, to: destination, in: network, limit: limit, at: date).journeys
    }

    /// Lo mismo, con lo que se revisó para encontrarlas.
    static func search(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                       in network: TransitNetwork, limit: Int = 3, at date: Date? = nil,
                       streets map: OfflineMap? = nil) -> RouteSearch {
        let timetable = date.flatMap { Timetable(network, at: $0) }
        let near = Set(walkable(network.stops, from: origin).keys).union(walkable(network.stops, from: destination).keys)
        var result = RouteSearch(nearby: near.sorted().map {
            RouteCoordinate(latitude: network.stops[$0].latitude, longitude: network.stops[$0].longitude)
        })
        // Unas de más: la más rápida puede no estar entre las más cómodas.
        let wide = date == nil ? limit : limit + spareOptions
        let direct = allOptions(from: origin, to: destination, in: network, limit: wide, timetable: timetable)
        // Se mide antes de ordenar: la caminata real decide qué camión alcanzas.
        var walks: [String: [[RouteCoordinate]]] = [:]
        func measured(_ journey: Journey) -> Journey {
            guard let map else { return journey }
            let paths = WalkRouter.walks(of: journey, from: origin, to: destination, on: map)
            walks[journey.id] = paths
            return journey.measured(with: paths)
        }
        func finish(_ journeys: [Journey]) -> RouteSearch {
            result.journeys = fastestFirst(journeys, limit: limit, at: date)
            for journey in result.journeys { result.walks[journey.id] = walks[journey.id] }
            return result
        }
        let directJourneys = direct.map { measured(Journey(legs: [$0])) }
        func runs(_ journey: Journey) -> Bool {
            guard let date else { return true }
            return zip(journey.legs, journey.plan(leavingAt: date)).allSatisfy { $0.times == nil || $1.pass != nil }
        }
        if directJourneys.contains(where: runs) {
            return finish(directJourneys)
        }
        let changing = transfers(from: origin, to: destination, in: network, limit: wide, timetable: timetable).map(measured)
        let running = changing.filter(runs)
        return finish(!running.isEmpty ? running : directJourneys.isEmpty ? changing : directJourneys)
    }

    private static let spareOptions = 5

    /// Las que menos cuestan, de la que llega primero a la que llega al último. La más
    /// rápida siempre está. Sin horarios no se sabe: quedan como venían.
    static func fastestFirst(_ journeys: [Journey], limit: Int, at date: Date?) -> [Journey] {
        guard let date else { return Array(journeys.prefix(limit)) }
        let arrivals = journeys.map { $0.arrival(leavingAt: date) ?? .distantFuture }
        let order = journeys.indices.sorted {
            (arrivals[$0], journeys[$0].walkMinutes, $0) < (arrivals[$1], journeys[$1].walkMinutes, $1)
        }
        var kept = Set(journeys.indices.prefix(limit))
        if let fastest = order.first, !kept.contains(fastest) {
            kept.remove(limit - 1)
            kept.insert(fastest)
        }
        return order.filter(kept.contains).map { journeys[$0] }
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
                                  in network: TransitNetwork, limit: Int, timetable: Timetable?) -> [Journey] {
        let nearOrigin = walkable(network.stops, from: origin)
        let nearDestination = walkable(network.stops, from: destination)
        guard !nearOrigin.isEmpty, !nearDestination.isEmpty else { return [] }

        // Minutos de espera en una parada del recorrido, `minutes` después de salir.
        func wait(_ pattern: Int, _ position: Int, after minutes: Double) -> Double? {
            guard let timetable else { return nil }
            let arrival = timetable.now.addingTimeInterval(minutes * 60).timeIntervalSinceReferenceDate
            return StopTimes.wait(timetable.passes(pattern: pattern, at: position), arriving: arrival).map { $0 / 60 } ?? noService
        }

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
                        + (wait(patternIndex, position, after: walk * streetFactor / walkingSpeed) ?? 0)
                    if cost < board?.cost ?? .infinity { board = (position, cost, walk) }
                }
            }
        }

        // 2. Caminar un poco para cambiar de camión.
        let grid = StopGrid(network.stops)
        var transferAt: [Int: (cost: Double, from: Int, walk: Double)] = [:]
        for (stop, ride) in firstRide {
            for (other, walk) in grid.stops(near: network.stops[stop].coordinate, within: transferWalk) {
                let cost = ride.cost + minutes(walking: walk)
                if cost < transferAt[other]?.cost ?? .infinity { transferAt[other] = (cost, stop, walk) }
            }
        }

        // 3. El segundo camión, de otra ruta, hasta cerca del destino.
        var best: [String: (cost: Double, first: Ride, change: Double, second: Ride)] = [:]
        for (patternIndex, pattern) in network.patterns.enumerated() where pattern.stops.contains(where: { nearDestination[$0] != nil }) {
            // La espera es casi la misma en todo el recorrido: se calcula una vez.
            var secondWait: Double?
            var board: (position: Int, cost: Double, stop: Int)?
            for position in pattern.stops.indices {
                let stop = pattern.stops[position], along = pattern.stopAlongs[position]
                if let current = board, position - current.position >= minimumLegStops, let walk = nearDestination[stop],
                   let transfer = transferAt[current.stop], let ride = firstRide[transfer.from],
                   network.patterns[ride.pattern].route != pattern.route {
                    let cost = current.cost + along / busSpeed + minutes(walking: walk)
                    let key = "\(network.patterns[ride.pattern].route)-\(pattern.route)"
                    if cost < best[key]?.cost ?? .infinity {
                        best[key] = (cost, ride, transfer.walk, Ride(cost: cost, pattern: patternIndex, board: current.position,
                                                                     alight: position, walk: walk))
                    }
                }
                if let transfer = transferAt[stop], firstRide[transfer.from].map({ network.patterns[$0.pattern].route != pattern.route }) ?? false {
                    let waiting = secondWait ?? wait(patternIndex, position, after: transfer.cost) ?? transferPenalty
                    secondWait = waiting
                    let cost = transfer.cost + waiting - along / busSpeed
                    if cost < board?.cost ?? .infinity { board = (position, cost, stop) }
                }
            }
        }
        return best.sorted { ($0.value.cost, $0.key) < ($1.value.cost, $1.key) }.prefix(limit).map { _, trip in
            Journey(legs: [
                option(network, trip.first.pattern, from: trip.first.board, to: trip.first.alight,
                       walkToBoard: trip.first.walk, walkFromAlight: trip.change, timetable: timetable),
                option(network, trip.second.pattern, from: trip.second.board, to: trip.second.alight,
                       walkToBoard: trip.change, walkFromAlight: trip.second.walk, timetable: timetable),
            ])
        }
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
                               walkToBoard: Double, walkFromAlight: Double,
                               timetable: Timetable? = nil) -> RouteOption {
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
            rideAlongs: rideAlongs,
            times: timetable?.stopTimes(route: pattern.route, from: pattern.stops[boardPosition],
                                        to: pattern.stops[alightPosition]))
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
    func search(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) async -> RouteSearch
    /// Vas en otro camión que el del plan: la ruta desde ahí y el tramo en que vas, o `nil`.
    func replan(_ journey: Journey, after done: Int, alternatives: [Journey], track: [CLLocationCoordinate2D],
                destination: CLLocationCoordinate2D) async -> (journey: Journey, leg: Int)?
    /// Las caminatas de un viaje, por las calles.
    func walks(of journey: Journey, from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) async -> [[RouteCoordinate]]
}

extension TransitPlanning {
    func journeys(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) async -> [Journey] {
        await search(from: origin, to: destination).journeys
    }

    @concurrent
    func walks(of journey: Journey, from origin: CLLocationCoordinate2D,
               to destination: CLLocationCoordinate2D) async -> [[RouteCoordinate]] {
        WalkRouter.walks(of: journey, from: origin, to: destination, on: .merida)
    }
}

/// Las rutas de Mérida incluidas en la app. El archivo se lee en la primera consulta.
actor TransitDirectory: TransitPlanning {
    private let url: URL?
    private var cached: TransitNetwork?
    /// La hora para los horarios; se fija en las pruebas.
    private let clock: @Sendable () -> Date

    init(url: URL? = Bundle.main.url(forResource: "rutas_merida", withExtension: "json"),
         clock: @escaping @Sendable () -> Date = { .now }) {
        self.url = url
        self.clock = clock
    }

    init(network: TransitNetwork, clock: @escaping @Sendable () -> Date = { .now }) {
        url = nil
        cached = network
        self.clock = clock
    }

    func search(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) -> RouteSearch {
        guard let network = load() else { return RouteSearch() }
        return RoutePlanner.search(from: origin, to: destination, in: network, at: clock(), streets: .merida)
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
