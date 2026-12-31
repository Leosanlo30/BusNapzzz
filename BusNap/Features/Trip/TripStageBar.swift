//
//  TripStageBar.swift
//  BusNap
//
//  El viaje en cuatro tramos. Se llena solo cuando tú avanzas; el punto ámbar
//  marca dónde suena la alarma.
//

import SwiftUI

struct TripStageBar: View {
    let stage: TripStage
    /// El camión que toca no es el último: al final se cambia, no se llega.
    let changesBus: Bool
    /// 0 → 1 la enciende al empezar el viaje.
    var reveal: Double = 1

    @Environment(\.dynamicTypeSize) private var typeSize
    private static let height: CGFloat = 6
    private static let gap: CGFloat = 6

    /// Dónde suena: entre dormir y bajar. De ahí sale el sol.
    static func alarmPoint(in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + frame.width * 0.75, y: frame.minY + height / 2)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(TripStage.Kind.allCases, id: \.self) { kind in
                VStack(spacing: Space.s) {
                    segment(kind)
                    // Con letra muy grande no caben cuatro: el paso ya lo dice el título.
                    if !typeSize.isAccessibilitySize {
                        Text(name(kind))
                            .font(.footnote.weight(kind == stage.kind ? .semibold : .regular))
                            .foregroundStyle(.white.opacity(kind == stage.kind ? 1 : 0.7))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .overlay {
            GeometryReader { proxy in
                Circle()
                    .fill(Color.sunrise)
                    .frame(width: 14, height: 14)
                    .position(Self.alarmPoint(in: CGRect(origin: .zero, size: proxy.size)))
            }
        }
        .opacity(reveal)
        .animation(.easeOut(duration: 0.5), value: stage)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paso \(stage.kind.rawValue + 1) de 4: \(name(stage.kind))")
    }

    private func segment(_ kind: TripStage.Kind) -> some View {
        let fill = kind.rawValue < stage.kind.rawValue ? 1 : kind == stage.kind ? stage.fraction : 0
        return Capsule()
            .fill(.white.opacity(0.25))
            .overlay {
                GeometryReader { proxy in
                    // Un poco siempre: así se ve en cuál vas aunque no se sepa cuánto llevas.
                    let width = proxy.size.width * max(fill, kind == stage.kind ? 0.08 : 0) * reveal
                    Capsule().fill(kind == .getOff ? Color.sunrise : .white).frame(width: width)
                }
            }
            .clipShape(Capsule())
            .frame(height: Self.height)
    }

    private func name(_ kind: TripStage.Kind) -> String {
        switch kind {
        case .walk: String(localized: "Camina")
        case .wait: String(localized: "Espera")
        case .ride: String(localized: "Duerme")
        case .getOff: changesBus ? String(localized: "Cambia") : String(localized: "Baja")
        }
    }
}
