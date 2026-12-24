//
//  OfflineMap.swift
//  BusNap
//
//  Mapa de Mérida incluido en la app, para cuando no hay internet. MapKit no
//  permite descargar el suyo, así que este sale de OpenStreetMap.
//  `mapa_merida.bin` se genera con `Data/build_map.py`, que describe el formato.
//

import CoreGraphics
import Foundation
import MapKit

/// Cuándo se usa el mapa incluido en lugar del de Apple.
nonisolated enum OfflineMapPolicy {
    /// En el camión la señal va y viene: se regresa al mapa de Apple solo si la
    /// conexión aguanta este tiempo, para no cambiar de mapa a cada rato.
    static let steadyConnection: Duration = .seconds(15)

    /// Fuera de Mérida no hay calles que mostrar: sirve más lo que Apple tenga guardado.
    static func shouldUse(isOffline: Bool, always: Bool, isInsideMerida: Bool) -> Bool {
        (isOffline || always) && isInsideMerida
    }
}

nonisolated struct OfflineMap: Sendable {

    enum Road: UInt8, CaseIterable { case highway, primary, secondary, tertiary, street, path }
    enum Area: UInt8, CaseIterable { case park, water, airport }

    struct Line: Sendable { let road: Road; let name: Int; let points: [CGPoint]; let bounds: CGRect }
    struct Shape: Sendable { let area: Area; let points: [CGPoint]; let bounds: CGRect }
    struct Place: Sendable { let rank: Int; let name: String; let point: CGPoint }

    let names: [String]
    let lines: [Line]
    let shapes: [Shape]
    let places: [Place]
    /// Líneas y áreas por casilla, para dibujar solo lo que se ve.
    private let lineGrid: [Int: [Int]]
    private let shapeGrid: [Int: [Int]]

    /// Lo que cubre el archivo (el mismo recuadro que `Data/build_map.py`).
    static let latitudes = 20.83...21.11
    static let longitudes = -89.79 ... -89.48

    static func covers(_ coordinate: CLLocationCoordinate2D) -> Bool {
        latitudes.contains(coordinate.latitude) && longitudes.contains(coordinate.longitude)
    }

    /// Se lee una sola vez, la primera vez que hace falta.
    static let merida: OfflineMap? = Bundle.main.url(forResource: "mapa_merida", withExtension: "bin")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap(OfflineMap.init)

    init?(data: Data) {
        var reader = Reader(data: data)
        guard reader.text(4) == "BNM1",
              let nameCount: UInt32 = reader.next(), let lineCount: UInt32 = reader.next(),
              let areaCount: UInt32 = reader.next(), let placeCount: UInt32 = reader.next() else { return nil }

        var names: [String] = [], lines: [Line] = [], shapes: [Shape] = [], places: [Place] = []
        for _ in 0..<nameCount {
            guard let length: UInt8 = reader.next(), let name = reader.text(Int(length)) else { return nil }
            names.append(name)
        }
        for _ in 0..<lineCount {
            guard let road = reader.next().flatMap(Road.init(rawValue:)), let name: UInt16 = reader.next(),
                  Int(name) < names.count, let points = reader.points() else { return nil }
            lines.append(Line(road: road, name: Int(name), points: points, bounds: Self.bounds(points)))
        }
        for _ in 0..<areaCount {
            guard let area = reader.next().flatMap(Area.init(rawValue:)), let points = reader.points() else { return nil }
            shapes.append(Shape(area: area, points: points, bounds: Self.bounds(points)))
        }
        for _ in 0..<placeCount {
            guard let rank: UInt8 = reader.next(), let x: Int32 = reader.next(), let y: Int32 = reader.next(),
                  let length: UInt8 = reader.next(), let name = reader.text(Int(length)) else { return nil }
            places.append(Place(rank: Int(rank), name: name, point: CGPoint(x: Double(x) * 2, y: Double(y) * 2)))
        }
        self.names = names
        self.lines = lines
        self.shapes = shapes
        self.places = places
        lineGrid = Self.grid(lines.map(\.bounds))
        shapeGrid = Self.grid(shapes.map(\.bounds))
    }

    func lines(in rect: CGRect) -> [Line] { Self.find(rect, in: lineGrid).map { lines[$0] }.filter { $0.bounds.intersects(rect) } }
    func shapes(in rect: CGRect) -> [Shape] { Self.find(rect, in: shapeGrid).map { shapes[$0] }.filter { $0.bounds.intersects(rect) } }

    // MARK: Casillas (de unos 1.1 km)

    private static let cell = 8_192.0
    private static func key(_ x: Int, _ y: Int) -> Int { x << 20 | y }

    private static func cells(_ rect: CGRect) -> (x: ClosedRange<Int>, y: ClosedRange<Int>) {
        (Int(rect.minX / cell)...Int(rect.maxX / cell), Int(rect.minY / cell)...Int(rect.maxY / cell))
    }

    private static func grid(_ bounds: [CGRect]) -> [Int: [Int]] {
        var grid: [Int: [Int]] = [:]
        for (index, rect) in bounds.enumerated() {
            let range = cells(rect)
            for x in range.x { for y in range.y { grid[key(x, y), default: []].append(index) } }
        }
        return grid
    }

    private static func find(_ rect: CGRect, in grid: [Int: [Int]]) -> [Int] {
        // El mapa puede pedir el mundo entero: solo cuenta lo que hay en Mérida.
        let visible = rect.intersection(coverage)
        guard !visible.isNull else { return [] }
        let range = cells(visible)
        var found: Set<Int> = []
        for x in range.x { for y in range.y { found.formUnion(grid[key(x, y)] ?? []) } }
        return found.sorted()
    }

    /// Con margen: una calle larga puede salirse un poco del recuadro.
    static let coverage: CGRect = {
        let a = MKMapPoint(CLLocationCoordinate2D(latitude: latitudes.upperBound, longitude: longitudes.lowerBound))
        let b = MKMapPoint(CLLocationCoordinate2D(latitude: latitudes.lowerBound, longitude: longitudes.upperBound))
        return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y).insetBy(dx: -40_000, dy: -40_000)
    }()

    private static func bounds(_ points: [CGPoint]) -> CGRect {
        var low = points[0], high = points[0]
        for point in points {
            low = CGPoint(x: min(low.x, point.x), y: min(low.y, point.y))
            high = CGPoint(x: max(high.x, point.x), y: max(high.y, point.y))
        }
        // Una calle recta mide 0 de alto o de ancho: así nunca queda vacía.
        return CGRect(x: low.x, y: low.y, width: high.x - low.x + 1, height: high.y - low.y + 1)
    }

    // MARK: Lectura

    private struct Reader {
        let data: Data
        var offset = 0

        mutating func next<T: FixedWidthInteger>() -> T? {
            let size = MemoryLayout<T>.size
            guard offset + size <= data.count else { return nil }
            defer { offset += size }
            return data.withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: T.self)) }
        }

        mutating func text(_ length: Int) -> String? {
            guard offset + length <= data.count else { return nil }
            defer { offset += length }
            return String(data: data.subdata(in: offset..<offset + length), encoding: .utf8)
        }

        /// El primer punto completo; los demás, como diferencia con el anterior.
        mutating func points() -> [CGPoint]? {
            guard let count: UInt16 = next(), count > 0, var x: Int32 = next(), var y: Int32 = next() else { return nil }
            var points = [CGPoint(x: Double(x) * 2, y: Double(y) * 2)]
            points.reserveCapacity(Int(count))
            for _ in 1..<Int(count) {
                guard let dx: Int16 = next(), let dy: Int16 = next() else { return nil }
                x += Int32(dx)
                y += Int32(dy)
                points.append(CGPoint(x: Double(x) * 2, y: Double(y) * 2))
            }
            return points
        }
    }
}
