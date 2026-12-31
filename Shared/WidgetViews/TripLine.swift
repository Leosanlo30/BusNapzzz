//
//  TripLine.swift
//  BusNap
//
//  Tu camino en la tarjeta del viaje: lo recorrido en el color de la ruta y, al
//  final, la campana. El camión avanza en camino, al sonar queda junto a la
//  campana y al llegar termina.
//

import SwiftUI

struct TripLine: View {
    let state: TripActivityAttributes.ContentState
    let tint: Color

    static let height: CGFloat = 48
    private static let marker: CGFloat = 28

    /// Dónde va el camión, de 0 a 1. Al sonar es siempre el mismo dibujo: una parada antes.
    static func position(_ state: TripActivityAttributes.ContentState) -> CGFloat {
        switch state.phase {
        case .riding: 0.06 + 0.58 * min(max(state.progress / max(state.alarmMark, 0.01), 0), 1)
        case .alarm: 0.8
        case .arrived: 1
        }
    }

    private var position: CGFloat { Self.position(state) }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .topLeading) {
                TripWave(to: 1)
                    .stroke(Color(uiColor: .label).opacity(0.2), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                TripWave(to: position, isClosed: true)
                    .fill(LinearGradient(colors: [tint.opacity(0.5), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                TripWave(to: position)
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                end
                    .position(x: width - Self.marker / 2, y: TripWave.y(1, height: Self.height))
                marker(state.traveler, ink: .notice,
                       // Sin GPS no se sabe por dónde va.
                       fill: state.isGPSLost ? .muted : Color(uiColor: .label))
                    .opacity(state.phase == .arrived ? 0 : 1)
                    .position(x: width * position, y: TripWave.y(position, height: Self.height))
            }
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }

    /// La campana se enciende cuando suena.
    @ViewBuilder
    private var end: some View {
        switch state.phase {
        case .riding: marker("bell.fill", ink: .wake, fill: .card)
        case .alarm: marker("bell.fill", ink: .night, fill: .sunrise)
        case .arrived: marker("checkmark", ink: .onChoice, fill: .choice)
        }
    }

    private func marker(_ symbol: String, ink: Color, fill: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: Self.marker, height: Self.marker)
            .background(fill, in: Circle())
            .padding(3)
            .background(Color.notice, in: Circle())
    }
}

/// Una calle que sube y baja, hasta `to` del ancho.
private struct TripWave: Shape {
    var to: CGFloat
    /// Cerrada por abajo, para rellenarla.
    var isClosed = false

    var animatableData: CGFloat {
        get { to }
        set { to = newValue }
    }

    static func y(_ t: CGFloat, height: CGFloat) -> CGFloat {
        height / 2 + height / 4 * cos(2 * .pi * (t - 0.64) / 0.72)
    }

    func path(in rect: CGRect) -> Path {
        let steps = 48
        let points = (0...steps).map { step -> CGPoint in
            let t = to * CGFloat(step) / CGFloat(steps)
            return CGPoint(x: rect.minX + rect.width * t, y: rect.minY + Self.y(t, height: rect.height))
        }
        var path = Path()
        path.addLines(points)
        if isClosed {
            path.addLine(to: CGPoint(x: rect.minX + rect.width * to, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
