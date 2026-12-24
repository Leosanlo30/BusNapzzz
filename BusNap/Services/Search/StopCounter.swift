//
//  StopCounter.swift
//  BusNap
//
//  B11: paradas que faltan. Las paradas a menos de 25 m de la ruta, por delante
//  del usuario. La ruta de MapKit es la de un coche, así que el número es "≈".
//

import CoreLocation

nonisolated enum StopCounter {
    /// Distancia máxima de la parada a la línea de la ruta.
    static let corridor: CLLocationDistance = 25
    /// Dos paradas así de cerca a lo largo de la ruta son la misma (una a cada lado).
    static let samePlace: CLLocationDistance = 60

    /// Posición (0…1) de cada parada en lo que falta de ruta, en orden.
    static func stopsAhead(_ stops: [BusStop], path: [RouteCoordinate],
                           from user: CLLocationCoordinate2D) -> [Double] {
        guard path.count >= 2, !stops.isEmpty else { return [] }
        let origin = user
        let points = path.map { project(CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude), origin) }
        var lengths = [0.0]
        for index in 1..<points.count {
            lengths.append(lengths[index - 1] + distance(points[index - 1], points[index]))
        }

        // Dónde va el usuario sobre la ruta.
        let here = nearest(on: points, lengths, to: project(user, origin), from: 0)
        let remaining = lengths[lengths.count - 1] - here.along
        guard remaining > samePlace else { return [] }

        let alongs = stops.compactMap { stop -> Double? in
            let match = nearest(on: points, lengths, to: project(stop.coordinate, origin), from: here.along)
            guard match.distance <= corridor, match.along > here.along else { return nil }
            return match.along - here.along
        }.sorted()

        var merged: [Double] = []
        for along in alongs where merged.last.map({ along - $0 > samePlace }) ?? true {
            merged.append(along)
        }
        return merged.map { min($0 / remaining, 1) }
    }

    // MARK: - Geometría local (metros alrededor del usuario)

    private struct Point { let x: Double; let y: Double }

    private static func project(_ coordinate: CLLocationCoordinate2D, _ origin: CLLocationCoordinate2D) -> Point {
        Point(x: (coordinate.longitude - origin.longitude) * 111_320 * cos(origin.latitude * .pi / 180),
              y: (coordinate.latitude - origin.latitude) * 110_540)
    }

    private static func distance(_ a: Point, _ b: Point) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    /// El punto de la ruta más cercano a `point`, sin mirar atrás de `minimumAlong`.
    private static func nearest(on points: [Point], _ lengths: [Double], to point: Point,
                                from minimumAlong: Double) -> (distance: Double, along: Double) {
        var best = (distance: Double.infinity, along: 0.0)
        for index in 1..<points.count where lengths[index] >= minimumAlong {
            let a = points[index - 1], b = points[index]
            let segment = lengths[index] - lengths[index - 1]
            guard segment > 0 else { continue }
            var t = ((point.x - a.x) * (b.x - a.x) + (point.y - a.y) * (b.y - a.y)) / (segment * segment)
            t = min(max(t, 0), 1)
            let along = lengths[index - 1] + t * segment
            guard along >= minimumAlong else { continue }
            let gap = distance(point, Point(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y)))
            if gap < best.distance { best = (gap, along) }
        }
        return best
    }
}

