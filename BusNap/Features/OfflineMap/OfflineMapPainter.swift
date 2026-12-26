//
//  OfflineMapPainter.swift
//  BusNap
//
//  Dibuja el mapa sin conexión con Core Graphics. MapKit lo llama desde varios
//  hilos a la vez, así que todo lo que usa es de solo lectura.
//

import MapKit
import UIKit

nonisolated struct OfflineMapPalette: Sendable {
    let ground, park, water, airport, casing, text, stop: Int
    /// En el orden de `OfflineMap.Road`.
    let roads: [Int]

    static let dark = OfflineMapPalette(ground: 0x0C2227, park: 0x12392F, water: 0x0F4A5C, airport: 0x14292F,
                                        casing: 0x081A1E, text: 0xD6E8E8, stop: 0x5FD4CF,
                                        roads: [0x6F9EA3, 0x557F85, 0x40666C, 0x325359, 0x254147, 0x1E363C])
    static let light = OfflineMapPalette(ground: 0xF1F4F3, park: 0xD0E7D2, water: 0xB5DEE6, airport: 0xE4E9E8,
                                         casing: 0xCBD6D6, text: 0x24444A, stop: 0x0A6B6E,
                                         roads: [0x8FC2C4, 0xB5D8D9, 0xD6E9E9, 0xFFFFFF, 0xFFFFFF, 0xF8FBFB])

    static func color(_ hex: Int) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

nonisolated final class OfflineMapPainter: @unchecked Sendable {
    let map: OfflineMap
    let palette: OfflineMapPalette
    let stops: [CGPoint]

    /// Las etiquetas se acomodan una vez por acercamiento, para toda la ciudad:
    /// así cada cuadro del mapa dibuja las mismas y no se cortan en las orillas.
    private var labels: [Int: [Label]] = [:]
    private let lock = NSLock()

    init(map: OfflineMap, palette: OfflineMapPalette, stops: [CGPoint] = []) {
        self.map = map
        self.palette = palette
        self.stops = stops
    }

    /// `scale`: puntos de pantalla por punto de mapa. El contexto ya está en puntos de mapa.
    func draw(_ rect: CGRect, scale: CGFloat, in context: CGContext, withLabels: Bool = true) {
        let zoom = 20 + log2(scale)
        context.setFillColor(OfflineMapPalette.color(palette.ground).cgColor)
        context.fill(rect)

        for shape in map.shapes(in: rect) where max(shape.bounds.width, shape.bounds.height) * scale > 3 {
            let hex = switch shape.area { case .park: palette.park; case .water: palette.water; case .airport: palette.airport }
            context.setFillColor(OfflineMapPalette.color(hex).cgColor)
            context.addLines(between: shape.points)
            context.closePath()
            context.fillPath()
        }

        let margin = 30 / scale
        let visible = Dictionary(grouping: map.lines(in: rect.insetBy(dx: -margin, dy: -margin)), by: \.road)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        // De la calle más chica a la más grande; el borde va debajo de cada una.
        for road in OfflineMap.Road.allCases.reversed() where zoom >= Self.minimumZoom(road) {
            guard let lines = visible[road] else { continue }
            let width = Self.width(road, scale: scale)
            for isCasing in [true, false] where !isCasing || width > 3 {
                lines.forEach { context.addLines(between: $0.points) }
                context.setLineWidth((width + (isCasing ? 1.6 : 0)) / scale)
                context.setStrokeColor(OfflineMapPalette.color(isCasing ? palette.casing : palette.roads[Int(road.rawValue)]).cgColor)
                context.strokePath()
            }
        }

        if zoom >= 14 {
            let radius = min(5, 2 + (zoom - 14)) / scale
            for stop in stops where rect.insetBy(dx: -radius * 2, dy: -radius * 2).contains(stop) {
                let circle = CGRect(x: stop.x - radius, y: stop.y - radius, width: radius * 2, height: radius * 2)
                context.setFillColor(OfflineMapPalette.color(palette.stop).cgColor)
                context.fillEllipse(in: circle)
                context.setStrokeColor(OfflineMapPalette.color(palette.ground).cgColor)
                context.setLineWidth(1.5 / scale)
                context.strokeEllipse(in: circle)
            }
        }
        if withLabels { drawLabels(in: rect, scale: scale, zoom: zoom, context: context) }
    }

    private static func minimumZoom(_ road: OfflineMap.Road) -> CGFloat {
        switch road {
        case .highway, .primary: 0
        case .secondary: 10.5
        case .tertiary: 12
        case .street: 13
        case .path: 15
        }
    }

    /// Ancho en pantalla: el real de la calle, sin bajar de lo que se alcanza a ver.
    static func width(_ road: OfflineMap.Road, scale: CGFloat) -> CGFloat {
        let pointsPerMeter = 7.17 * scale
        let (meters, minimum): (CGFloat, CGFloat) = switch road {
        case .highway: (18, 2.6)
        case .primary: (15, 2.2)
        case .secondary: (12, 1.6)
        case .tertiary: (10, 1.1)
        case .street: (7, 0.7)
        case .path: (3, 0.7)
        }
        return max(minimum, meters * pointsPerMeter)
    }

    // MARK: - Etiquetas

    private struct Label {
        let text: String
        let center: CGPoint
        let angle: CGFloat
        let size: CGFloat
        let isPlace: Bool
        /// Espacio que ocupa, en puntos de mapa.
        let box: CGRect
    }

    private func font(_ size: CGFloat, isPlace: Bool) -> UIFont {
        .systemFont(ofSize: size, weight: isPlace ? .semibold : .medium)
    }

    private func drawLabels(in rect: CGRect, scale: CGFloat, zoom: CGFloat, context: CGContext) {
        let level = min(19, max(9, Int(zoom.rounded())))
        let visible = lock.withLock {
            if labels[level] == nil { labels[level] = arrange(level: level) }
            return labels[level] ?? []
        }.filter { $0.box.intersects(rect) }
        guard !visible.isEmpty else { return }

        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        for label in visible {
            let font = font(label.size, isPlace: label.isPlace)
            let ink = OfflineMapPalette.color(palette.text).withAlphaComponent(label.isPlace ? 1 : 0.85)
            let halo = NSAttributedString(string: label.text, attributes: [
                .font: font, .strokeColor: OfflineMapPalette.color(palette.ground), .strokeWidth: 26])
            let fill = NSAttributedString(string: label.text, attributes: [.font: font, .foregroundColor: ink])
            let size = fill.size()
            context.saveGState()
            context.translateBy(x: label.center.x, y: label.center.y)
            context.rotate(by: label.angle)
            context.scaleBy(x: 1 / scale, y: 1 / scale)
            let origin = CGPoint(x: -size.width / 2, y: -size.height / 2)
            halo.draw(at: origin)
            fill.draw(at: origin)
            context.restoreGState()
        }
    }

    /// Primero las zonas, luego las calles por importancia; la que choca no sale.
    private func arrange(level: Int) -> [Label] {
        let scale = pow(2, CGFloat(level) - 20)
        var taken: [Int: [CGRect]] = [:]
        var result: [Label] = []
        let cell = 256 / scale

        func place(_ label: Label) {
            let range = (Int(label.box.minX / cell)...Int(label.box.maxX / cell), Int(label.box.minY / cell)...Int(label.box.maxY / cell))
            for x in range.0 { for y in range.1 where taken[x << 24 | y]?.contains(where: label.box.intersects) == true { return } }
            for x in range.0 { for y in range.1 { taken[x << 24 | y, default: []].append(label.box) } }
            result.append(label)
        }

        func box(_ center: CGPoint, _ size: CGSize, _ angle: CGFloat, margin: CGFloat) -> CGRect {
            let w = (abs(size.width * cos(angle)) + abs(size.height * sin(angle)) + margin) / scale
            let h = (abs(size.width * sin(angle)) + abs(size.height * cos(angle)) + margin) / scale
            return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        }

        // (acercamiento mínimo, máximo, letra) por rango: ciudad, pueblo, zona, colonia.
        let ranks: [(Int, Int, CGFloat)] = [(0, 13, 17), (10, 15, 14), (12, 17, 13), (13, 18, 12)]
        for item in map.places {
            let (low, high, size) = ranks[min(item.rank, 3)]
            guard (low...high).contains(level) else { continue }
            let measured = (item.name as NSString).size(withAttributes: [.font: font(size, isPlace: true)])
            place(Label(text: item.name, center: item.point, angle: 0, size: size, isPlace: true,
                        box: box(item.point, measured, 0, margin: 14)))
        }

        let minimum: [OfflineMap.Road: Int] = [.highway: 13, .primary: 13, .secondary: 14, .tertiary: 15, .street: 16, .path: 17]
        var widths: [Int: CGSize] = [:]
        for road in OfflineMap.Road.allCases where level >= minimum[road] ?? 16 {
            let size: CGFloat = road.rawValue <= 2 ? 12 : 11
            widths.removeAll(keepingCapacity: true)
            for line in map.lines where line.road == road && line.name > 0 {
                let text = map.names[line.name]
                let measured = widths[line.name] ?? (text as NSString).size(withAttributes: [.font: font(size, isPlace: false)])
                widths[line.name] = measured
                for spot in Self.spots(on: line.points, width: (measured.width + 8) / scale, every: 340 / scale) {
                    place(Label(text: text, center: spot.center, angle: spot.angle, size: size, isPlace: false,
                                box: box(spot.center, measured, spot.angle, margin: 10)))
                }
            }
        }
        return result
    }

    /// Tramos rectos donde cabe el nombre, repartidos a lo largo de la calle.
    static func spots(on points: [CGPoint], width: CGFloat, every spacing: CGFloat) -> [(center: CGPoint, angle: CGFloat)] {
        var total: CGFloat = 0
        var lengths: [CGFloat] = [0]
        for (a, b) in zip(points, points.dropFirst()) {
            total += hypot(b.x - a.x, b.y - a.y)
            lengths.append(total)
        }
        guard total >= width else { return [] }
        var segment = 1
        func at(_ distance: CGFloat) -> CGPoint {
            while segment > 1, lengths[segment - 1] > distance { segment -= 1 }
            while segment < points.count - 1, lengths[segment] < distance { segment += 1 }
            let a = points[segment - 1], b = points[segment], length = lengths[segment] - lengths[segment - 1]
            let t = length > 0 ? (distance - lengths[segment - 1]) / length : 0
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
        let count = max(1, Int(total / spacing))
        return (0..<count).compactMap { index in
            let middle = total * (CGFloat(index) + 0.5) / CGFloat(count)
            guard middle - width / 2 >= 0, middle + width / 2 <= total else { return nil }
            let a = at(middle - width / 2), center = at(middle), b = at(middle + width / 2)
            // En una curva el nombre se saldría de la calle.
            guard hypot(b.x - a.x, b.y - a.y) > width * 0.985 else { return nil }
            var angle = atan2(b.y - a.y, b.x - a.x)
            if angle > .pi / 2 { angle -= .pi } else if angle <= -.pi / 2 { angle += .pi }
            return (center, angle)
        }
    }
}

// MARK: - Imagen para el fondo del viaje

nonisolated extension OfflineMapPainter {
    /// Pasa de coordenadas a la imagen, igual que `MKMapSnapshotter.Snapshot`.
    struct Projection: Sendable {
        let center: CGPoint
        let scale: CGFloat
        /// Radianes, en sentido horario desde el norte.
        let heading: CGFloat
        let size: CGSize

        func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
            let point = MKMapPoint(coordinate)
            let dx = (point.x - center.x) * scale, dy = (point.y - center.y) * scale
            return CGPoint(x: size.width / 2 + dx * cos(heading) + dy * sin(heading),
                           y: size.height / 2 - dx * sin(heading) + dy * cos(heading))
        }
    }

    func image(_ projection: Projection) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let reach = hypot(projection.size.width, projection.size.height) / 2 / projection.scale
        let rect = CGRect(x: projection.center.x - reach, y: projection.center.y - reach, width: reach * 2, height: reach * 2)
        return UIGraphicsImageRenderer(size: projection.size, format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: projection.size.width / 2, y: projection.size.height / 2)
            context.rotate(by: -projection.heading)
            context.scaleBy(x: projection.scale, y: projection.scale)
            context.translateBy(x: -projection.center.x, y: -projection.center.y)
            // El mapa va girado hacia el destino: los nombres saldrían de cabeza.
            draw(rect, scale: projection.scale, in: context, withLabels: false)
        }
    }
}
