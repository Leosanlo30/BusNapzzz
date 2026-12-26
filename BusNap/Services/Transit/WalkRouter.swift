//
//  WalkRouter.swift
//  BusNap
//
//  Por dónde se camina: el camino más corto por las calles del mapa incluido.
//  Sirve sin internet y siempre da lo mismo.
//

import CoreLocation
import MapKit

nonisolated enum WalkRouter {
    /// Menos que esto no es una caminata: la parada está ahí mismo.
    static let shortest: CLLocationDistance = 25
    /// Las calles del archivo van simplificadas: dos que se tocan pueden quedar a un metro.
    private static let joint = 3.0
    /// La calle más cercana, si está a más de esto, no es la tuya.
    private static let maxToStreet = 250.0
    /// Junto al Periférico o una carretera solo si no hay otra: cuenta como el doble.
    private static let highwayCost = 2.0

    /// El camino, de `origin` a `destination`. Sin calles que los unan, la línea recta.
    static func path(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                     on map: OfflineMap?) -> [RouteCoordinate] {
        guard Geometry.distance(origin, destination) >= shortest else { return [] }
        return map.flatMap { streets(from: origin, to: destination, on: $0) }
            ?? [origin, destination].map { RouteCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
    }

    /// Las caminatas de un viaje, en orden: a cada parada de subida y, al final, a tu
    /// destino. Vacía donde no se camina.
    static func walks(of journey: Journey, from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                      on map: OfflineMap?) -> [[RouteCoordinate]] {
        let starts = [origin] + journey.legs.map(\.alight.coordinate)
        let ends = journey.legs.map(\.board.coordinate) + [destination]
        return zip(starts, ends).map { path(from: $0, to: $1, on: map) }
    }

    /// Lo que mide un camino; `nil` si es la línea recta o no se camina.
    static func length(_ path: [RouteCoordinate]) -> CLLocationDistance? {
        path.count > 2 ? Geometry.alongs(path).last : nil
    }

    /// Lo que falta de un camino desde donde estás; `nil` si vas por otra calle.
    static func left(on path: [RouteCoordinate], from here: CLLocationCoordinate2D) -> CLLocationDistance? {
        guard let total = length(path) else { return nil }
        let hit = Geometry.nearest(to: here, on: path, alongs: Geometry.alongs(path))
        return hit.distance <= offPath ? total - hit.along + hit.distance : nil
    }

    /// Más lejos que esto del camino, vas por otra calle.
    static let offPath: CLLocationDistance = 60

    // MARK: - Calles

    private struct Segment {
        let a: CGPoint, b: CGPoint
        /// Cuánto pesa cada metro.
        let weight: Double
        /// Dónde la cortan otras calles, de 0 a 1.
        var cuts: [(t: Double, node: Int)] = []

        func point(_ t: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

        /// Lo más cerca que pasa de `p`.
        func nearest(_ p: CGPoint) -> (t: Double, distance: Double) {
            let dx = b.x - a.x, dy = b.y - a.y, square = dx * dx + dy * dy
            let t = square == 0 ? 0 : min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / square, 0), 1)
            return (t, distance(point(t), p))
        }

        /// Dónde se cruza con otra, medido en las dos.
        func crossing(_ other: Segment) -> (Double, Double)? {
            let rx = b.x - a.x, ry = b.y - a.y, sx = other.b.x - other.a.x, sy = other.b.y - other.a.y
            let cross = rx * sy - ry * sx
            guard abs(cross) > 1e-6 else { return nil }
            let qx = other.a.x - a.x, qy = other.a.y - a.y
            let t = (qx * sy - qy * sx) / cross, u = (qx * ry - qy * rx) / cross
            return (0...1).contains(t) && (0...1).contains(u) ? (Double(t), Double(u)) : nil
        }
    }

    private struct Graph {
        var points: [CGPoint] = []
        var edges: [[(to: Int, length: Double)]] = []
        private var index: [SIMD2<Int>: Int] = [:]

        /// El mismo punto es el mismo cruce.
        mutating func node(_ point: CGPoint) -> Int {
            let key = SIMD2(Int(point.x.rounded()), Int(point.y.rounded()))
            if let known = index[key] { return known }
            points.append(point)
            edges.append([])
            index[key] = points.count - 1
            return points.count - 1
        }

        mutating func join(_ a: Int, _ b: Int, weight: Double = 1) {
            guard a != b else { return }
            let length = distance(points[a], points[b]) * weight
            edges[a].append((b, length))
            edges[b].append((a, length))
        }

        /// A*: siempre sigue por donde el total puede quedar más corto.
        func shortest(from start: Int, to end: Int) -> [Int]? {
            var cost = [start: 0.0], previous: [Int: Int] = [:], done: Set<Int> = []
            var open = [start: distance(points[start], points[end])]
            while let here = open.min(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key {
                if here == end {
                    var path = [end]
                    while let before = previous[path[path.count - 1]] { path.append(before) }
                    return path.reversed()
                }
                open[here] = nil
                done.insert(here)
                for edge in edges[here] where !done.contains(edge.to) {
                    let total = cost[here]! + edge.length
                    guard total < cost[edge.to] ?? .infinity else { continue }
                    cost[edge.to] = total
                    previous[edge.to] = here
                    open[edge.to] = total + distance(points[edge.to], points[end])
                }
            }
            return nil
        }
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(b.x - a.x, b.y - a.y) }

    private static func streets(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D,
                                on map: OfflineMap) -> [RouteCoordinate]? {
        let perMeter = MKMapPointsPerMeterAtLatitude(origin.latitude)
        let ends = [origin, destination].map { coordinate in
            let point = MKMapPoint(coordinate)
            return CGPoint(x: point.x, y: point.y)
        }
        // Las calles de alrededor: a veces hay que rodear una manzana grande.
        let margin = max(400 * perMeter, distance(ends[0], ends[1]) * 0.5)
        let area = CGRect(x: min(ends[0].x, ends[1].x), y: min(ends[0].y, ends[1].y),
                          width: abs(ends[0].x - ends[1].x), height: abs(ends[0].y - ends[1].y))
            .insetBy(dx: -margin, dy: -margin)

        var segments = map.lines(in: area).flatMap { line in
            zip(line.points, line.points.dropFirst()).map {
                Segment(a: $0, b: $1, weight: line.road == .highway ? highwayCost : 1)
            }
        }
        .filter { box($0).intersects(area) }
        guard !segments.isEmpty else { return nil }

        var graph = Graph()
        for index in segments.indices {
            segments[index].cuts = [(0, graph.node(segments[index].a)), (1, graph.node(segments[index].b))]
        }

        // Tú y la parada entran por la calle que les queda más cerca.
        var doors: [Int] = []
        for end in ends {
            var best = (index: 0, t: 0.0, distance: Double.infinity)
            for index in segments.indices {
                let hit = segments[index].nearest(end)
                if hit.distance < best.distance { best = (index, hit.t, hit.distance) }
            }
            guard best.distance <= maxToStreet * perMeter else { return nil }
            let node = graph.node(segments[best.index].point(best.t))
            segments[best.index].cuts.append((best.t, node))
            doors.append(node)
        }

        connect(&segments, in: &graph, joint: joint * perMeter)
        for segment in segments {
            let cuts = segment.cuts.sorted { $0.t < $1.t }
            for (a, b) in zip(cuts, cuts.dropFirst()) { graph.join(a.node, b.node, weight: segment.weight) }
        }

        guard let nodes = graph.shortest(from: doors[0], to: doors[1]) else { return nil }
        let points = tidy([ends[0]] + nodes.map { graph.points[$0] } + [ends[1]], closerThan: perMeter)
        return points.map {
            let coordinate = MKMapPoint(x: $0.x, y: $0.y).coordinate
            return RouteCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
    }

    /// Une las calles donde se cruzan o donde una termina en otra.
    private static func connect(_ segments: inout [Segment], in graph: inout Graph, joint: Double) {
        // De izquierda a derecha: cada calle se compara solo con las que la alcanzan.
        let boxes = segments.map { box($0).insetBy(dx: -joint, dy: -joint) }
        let order = segments.indices.sorted { boxes[$0].minX < boxes[$1].minX }
        for (position, i) in order.enumerated() {
            for j in order[(position + 1)...] {
                if boxes[j].minX > boxes[i].maxX { break }
                guard boxes[i].intersects(boxes[j]) else { continue }
                if let (t, u) = segments[i].crossing(segments[j]) {
                    let node = graph.node(segments[i].point(t))
                    segments[i].cuts.append((t, node))
                    segments[j].cuts.append((u, node))
                    continue
                }
                for (one, other) in [(i, j), (j, i)] {
                    for end in [segments[one].a, segments[one].b] {
                        let hit = segments[other].nearest(end)
                        guard hit.distance <= joint else { continue }
                        let node = graph.node(segments[other].point(hit.t))
                        segments[other].cuts.append((hit.t, node))
                        graph.join(node, graph.node(end))
                    }
                }
            }
        }
    }

    private static func box(_ segment: Segment) -> CGRect {
        CGRect(x: min(segment.a.x, segment.b.x), y: min(segment.a.y, segment.b.y),
               width: abs(segment.a.x - segment.b.x) + 1, height: abs(segment.a.y - segment.b.y) + 1)
    }

    /// Sin puntos encimados, que hacen brincar una línea punteada.
    private static func tidy(_ points: [CGPoint], closerThan gap: Double) -> [CGPoint] {
        var kept = [points[0]]
        for point in points.dropFirst() where distance(kept[kept.count - 1], point) >= gap { kept.append(point) }
        if kept.count == 1 { kept.append(points[points.count - 1]) }
        return kept
    }
}
