//
//  RouteReveal.swift
//  BusNap
//
//  El mapa enseña cómo se encontró tu ruta: las paradas que te quedan a pie, las
//  otras rutas que llegan y la elegida, que se dibuja con el camión encima. Todo
//  sale de la búsqueda, que ya terminó: no hace esperar, y el botón de iniciar
//  sirve desde el principio.
//
//  Va en una capa sobre el mapa quieto. Cambiar las líneas de MapKit en cada
//  cuadro lo satura y deja la ciudad en gris.
//

import SwiftUI

/// Un instante de la animación. Valores de 0 a 1.
nonisolated struct RouteReveal: Equatable {
    let stops: Double
    let others: Double
    /// Cuánto de las otras rutas ya se dibujó: una después de otra.
    let checked: Double
    /// Cuánto de la ruta elegida ya se dibujó.
    let drawn: Double
    /// Al final toda la capa se desvanece: debajo ya está la línea del mapa.
    let opacity: Double

    /// La ruta ya está completa: el mapa puede poner la suya debajo.
    static let complete = 1.7
    static let duration = 2.0

    /// Paradas (0–0.6 s), las otras rutas (0.1–1 s), la elegida (0.8–1.7 s) y el
    /// fundido (1.75–2 s). Lo revisado se apaga mientras avanza la elegida: al
    /// final solo queda una cosa que mirar.
    init(at time: Double) {
        func ramp(_ start: Double, _ end: Double) -> Double { min(max((time - start) / (end - start), 0), 1) }
        stops = ramp(0, 0.2) * (1 - ramp(0.4, 0.6))
        others = ramp(0, 0.1) * (1 - ramp(1.1, Self.complete))
        checked = ramp(0.1, 1)
        let t = ramp(0.8, Self.complete)
        drawn = t * t * (3 - 2 * t)
        opacity = 1 - ramp(1.75, Self.duration)
    }

    /// Qué parte de cada tramo va dibujada: el segundo empieza al terminar el primero.
    static func fractions(of lengths: [CGFloat], drawn: Double) -> [Double] {
        var left = lengths.reduce(0, +) * drawn
        return lengths.map { length in
            defer { left -= length }
            return length > 0 ? min(max(left / length, 0), 1) : 0
        }
    }
}

/// La búsqueda en puntos de la pantalla, con el mapa quieto.
struct RouteRevealScene {
    struct Line {
        let path: Path
        let length: CGFloat
        let color: Color

        init(_ points: [CGPoint], color: Color) {
            path = Path { $0.addLines(points) }
            length = zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
            self.color = color
        }
    }

    let stops: [CGPoint]
    let others: [Line]
    let legs: [Line]
    /// El letrero de la parada de subida: va encima de la línea, como en el mapa.
    let board: (route: TransitNetwork.Route, point: CGPoint)?
    let accent: Color
    /// El borde de la línea en los mapas de satélite y caricatura.
    let halo: (color: Color, width: CGFloat)?
    let width: CGFloat
    let pitch: Double
    let start = Date.now
}

/// "R105" sobre la parada donde te subes.
struct BoardingBadge: View {
    let route: TransitNetwork.Route

    var body: some View {
        RouteBadge(route: route)
            .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
    }
}

struct RouteRevealLayer: View {
    let scene: RouteRevealScene

    var body: some View {
        TimelineView(.animation) { now in
            let reveal = RouteReveal(at: now.date.timeIntervalSince(scene.start))
            let fractions = RouteReveal.fractions(of: scene.legs.map(\.length), drawn: reveal.drawn)
            let drawn = zip(scene.legs, fractions).filter { $1 > 0 }.map { (path: $0.path.trimmedPath(from: 0, to: $1), color: $0.color) }
            ZStack {
                Canvas { context, _ in
                    context.opacity = reveal.others
                    let checked = RouteReveal.fractions(of: scene.others.map { _ in 1 }, drawn: reveal.checked)
                    for (line, fraction) in zip(scene.others, checked) where fraction > 0 {
                        context.stroke(line.path.trimmedPath(from: 0, to: fraction), with: .color(line.color.opacity(0.5)), style: Self.stroke(4))
                    }
                    context.opacity = reveal.stops
                    for stop in scene.stops {
                        let dot = Path(ellipseIn: CGRect(x: stop.x - 3, y: stop.y - 3, width: 6, height: 6))
                        context.fill(dot, with: .color(scene.accent))
                        context.stroke(dot, with: .color(.white.opacity(0.9)), lineWidth: 1)
                    }
                    context.opacity = 1
                    if let halo = scene.halo {
                        for leg in drawn { context.stroke(leg.path, with: .color(halo.color), style: Self.stroke(halo.width)) }
                    }
                    for leg in drawn { context.stroke(leg.path, with: .color(leg.color), style: Self.stroke(scene.width)) }
                }
                if let board = scene.board {
                    Color.clear.frame(width: 0, height: 0)
                        .overlay(alignment: .bottom) { BoardingBadge(route: board.route).fixedSize() }
                        .position(board.point)
                }
                if let path = drawn.last?.path, let tip = path.currentPoint {
                    bus(angle: Self.angle(of: path, at: tip))
                        .position(tip)
                }
            }
            .opacity(reveal.opacity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// El mismo camión del viaje, sin la animación de giro de `VehicleMarker`: aquí
    /// cada cuadro ya trae su ángulo, y al fundirse se veían dos.
    @ViewBuilder private func bus(angle: Double) -> some View {
        if let sprite = BusSpriteRenderer.shared.sprite(heading: angle, pitch: scene.pitch) {
            Image(uiImage: sprite.image)
                .resizable()
                .frame(width: 56, height: 56)
                .rotationEffect(.degrees(remainder(angle - sprite.heading, 360)))
        }
    }

    private static func stroke(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    /// Hacia dónde va, medido desde unos puntos atrás: en cada vértice no tiembla.
    private static func angle(of path: Path, at tip: CGPoint) -> Double {
        var behind = tip
        path.forEach { element in
            let point: CGPoint? = switch element {
            case .move(let to), .line(let to): to
            default: nil
            }
            if let point, hypot(point.x - tip.x, point.y - tip.y) > 14 { behind = point }
        }
        return atan2(tip.x - behind.x, behind.y - tip.y) * 180 / .pi
    }
}
