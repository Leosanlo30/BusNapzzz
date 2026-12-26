//
//  RouteLearner.swift
//  BusNap
//
//  De las posiciones de un viaje, saca por dónde va el camión, cuánto tarda y
//  dónde se detiene. Quita lo que caminaste antes y después.
//

import CoreLocation
import Foundation

/// Una posición del viaje.
nonisolated struct TracePoint: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    let time: Date

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var place: RouteCoordinate { .init(latitude: latitude, longitude: longitude) }
}

nonisolated enum RouteLearner {
    /// Peor que esto, la posición no sirve para dibujar una calle.
    static let maxError: CLLocationAccuracy = 65
    /// Un viaje más corto no enseña nada.
    static let minLength = 800.0
    /// Con un hueco mayor no se sabe por dónde pasó.
    static let maxGap = 1_500.0
    /// Más rápido que esto (160 km/h) es un salto del GPS.
    private static let maxSpeed = 45.0
    /// Quieto este tiempo, sin moverse más que esto: se detuvo.
    private static let haltTime = 12.0, haltRadius = 25.0
    /// Metros en que se decide si ibas a pie o en camión.
    private static let window = 150.0

    /// Lo que se aprendió de un viaje.
    struct Lesson: Equatable, Sendable {
        let path: [RouteCoordinate]
        let ride: LearnedRoute.Ride
    }

    static func lesson(from trace: [TracePoint], to destination: CLLocationCoordinate2D) -> Lesson? {
        var points = clean(trace)
        // Si te pasaste o seguiste a pie, la ruta termina en lo más cerca de tu parada.
        if let nearest = points.indices.min(by: {
            Geometry.distance(points[$0].coordinate, destination) < Geometry.distance(points[$1].coordinate, destination)
        }), Geometry.distance(points[nearest].coordinate, destination) <= RoutePlanner.maxWalk {
            points = Array(points[...nearest])
        }
        points = ridden(points)
        guard let first = points.first, let last = points.last,
              Geometry.distance(last.coordinate, destination) <= RoutePlanner.maxWalk else { return nil }

        let gap = zip(points, points.dropFirst()).map { Geometry.distance($0.coordinate, $1.coordinate) }.max() ?? 0
        let steady = smooth(points.map(\.place)), alongs = Geometry.alongs(steady), length = alongs.last ?? 0
        let seconds = last.time.timeIntervalSince(first.time)
        guard length >= minLength, gap <= maxGap, seconds > 60 else { return nil }

        // El ritmo de los últimos 10 minutos, o de la segunda mitad si el viaje es corto.
        let tail = min(600, seconds / 2)
        let from = points.firstIndex { last.time.timeIntervalSince($0.time) <= tail } ?? 0
        let tailTime = last.time.timeIntervalSince(points[from].time)
        let endPace = tailTime > 0 ? (length - alongs[from]) / (tailTime / 60) : length / (seconds / 60)

        return Lesson(path: simplify(steady),
                      ride: .init(date: first.time, meters: length, seconds: seconds, endPace: endPace,
                                  halts: halts(points), gap: gap))
    }

    // MARK: - Limpiar

    static func clean(_ trace: [TracePoint]) -> [TracePoint] {
        trace.reduce(into: []) { kept, point in
            guard let last = kept.last else { kept.append(point); return }
            let time = point.time.timeIntervalSince(last.time)
            guard time > 0, Geometry.distance(last.coordinate, point.coordinate) / time <= maxSpeed else { return }
            kept.append(point)
        }
    }

    /// El GPS tiembla unos metros a cada lado: sin esto, la ruta saldría más larga.
    /// Los huecos y las puntas se quedan como están.
    private static func smooth(_ path: [RouteCoordinate]) -> [RouteCoordinate] {
        path.indices.map { index in
            let near = path[max(0, index - 2)...min(path.count - 1, index + 2)]
            guard index > 1, index < path.count - 2,
                  zip(near, near.dropFirst()).allSatisfy({ Geometry.distance($0.coordinate, $1.coordinate) <= 40 }) else { return path[index] }
            return RouteCoordinate(latitude: near.map(\.latitude).reduce(0, +) / Double(near.count),
                                   longitude: near.map(\.longitude).reduce(0, +) / Double(near.count))
        }
    }

    /// Del primer al último tramo que se hizo más rápido que a pie.
    private static func ridden(_ points: [TracePoint]) -> [TracePoint] {
        guard points.count > 2 else { return [] }
        let alongs = Geometry.alongs(points.map(\.place))
        func speed(_ a: Int, _ b: Int) -> Double {
            (alongs[b] - alongs[a]) / max(points[b].time.timeIntervalSince(points[a].time), 0.1)
        }
        var end = 0
        let start = points.indices.first { i in
            while end < points.count - 1, alongs[end] - alongs[i] < window { end += 1 }
            return alongs[end] - alongs[i] >= window && speed(i, end) >= RoutePlanner.ridingSpeed
        }
        var begin = points.count - 1
        let finish = points.indices.reversed().first { j in
            while begin > 0, alongs[j] - alongs[begin] < window { begin -= 1 }
            return alongs[j] - alongs[begin] >= window && speed(begin, j) >= RoutePlanner.ridingSpeed
        }
        guard var first = start, var last = finish, first < last else { return [] }
        // En la orilla de la ventana quedan unos pasos a pie.
        while first < last - 1, speed(first, first + 1) < 2.5 { first += 1 }
        while last > first + 1, speed(last - 1, last) < 2.5 { last -= 1 }
        return Array(points[first...last])
    }

    /// Dónde se quedó quieto.
    private static func halts(_ points: [TracePoint]) -> [RouteCoordinate] {
        var found: [RouteCoordinate] = [], index = 0
        while index < points.count - 1 {
            var last = index
            while last < points.count - 1,
                  Geometry.distance(points[index].coordinate, points[last + 1].coordinate) <= haltRadius { last += 1 }
            if points[last].time.timeIntervalSince(points[index].time) >= haltTime {
                found.append(points[index].place)
                index = last + 1
            } else {
                index += 1
            }
        }
        return found
    }

    /// Quita los puntos que no cambian el dibujo (Douglas–Peucker, 6 m).
    static func simplify(_ path: [RouteCoordinate], tolerance: Double = 6) -> [RouteCoordinate] {
        guard path.count > 2 else { return path }
        var keep = Set([0, path.count - 1]), pending = [(0, path.count - 1)]
        while let (a, b) = pending.popLast() {
            guard b - a > 1 else { continue }
            let line = [path[a], path[b]], alongs = Geometry.alongs(line)
            var far = (index: a, distance: 0.0)
            for index in (a + 1)..<b {
                let distance = Geometry.nearest(to: path[index].coordinate, on: line, alongs: alongs).distance
                if distance > far.distance { far = (index, distance) }
            }
            guard far.distance > tolerance else { continue }
            keep.insert(far.index)
            pending += [(a, far.index), (far.index, b)]
        }
        return keep.sorted().map { path[$0] }
    }

    // MARK: - Juntar viajes

    enum Match: Equatable { case same, longer, part, other }

    /// ¿Es el mismo camión? Compara por dónde pasaron y en qué sentido.
    static func match(_ path: [RouteCoordinate], with route: [RouteCoordinate]) -> Match {
        guard let end = path.last, let routeEnd = route.last,
              Geometry.distance(end.coordinate, routeEnd.coordinate) <= 400 else { return .other }
        let onRoute = share(of: path, on: route) >= 0.85, covers = share(of: route, on: path) >= 0.85
        switch (onRoute, covers) {
        case (true, true): return .same
        case (false, true): return .longer
        case (true, false): return .part
        case (false, false): return .other
        }
    }

    /// Qué parte de un camino va sobre otro, midiendo cada 50 m.
    private static func share(of path: [RouteCoordinate], on other: [RouteCoordinate]) -> Double {
        let alongs = Geometry.alongs(path), others = Geometry.alongs(other)
        guard let length = alongs.last, length > 0 else { return 0 }
        let marks = Array(stride(from: 0, through: length, by: 50))
        let near = marks.count { mark in
            Geometry.point(at: mark, on: path, alongs: alongs).map {
                Geometry.nearest(to: $0, on: other, alongs: others).distance <= 80
            } ?? false
        }
        return Double(near) / Double(marks.count)
    }

    /// La ruta con un viaje más; `nil` si el viaje fue solo un pedazo y no enseña nada nuevo.
    static func add(_ lesson: Lesson, to route: LearnedRoute) -> LearnedRoute? {
        var route = route
        switch match(lesson.path, with: route.path) {
        case .other, .part: return nil
        case .longer: route.path = lesson.path
        // Se queda el dibujo con menos huecos de GPS.
        case .same: if lesson.ride.gap < (route.rides.map(\.gap).min() ?? .infinity) { route.path = lesson.path }
        }
        route.rides = Array((route.rides + [lesson.ride]).suffix(8))
        return route
    }
}
