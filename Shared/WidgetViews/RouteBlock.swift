//
//  RouteBlock.swift
//  BusNap
//
//  El bloque de tu ruta, en su color: el letrero, a dónde vas y a qué hora llegas.
//  Es el mismo en la pantalla de bloqueo y en el widget de Inicio.
//

import SwiftUI

struct RouteBlock: View {
    let route: RouteTag?
    /// `false`: el color de la ruta, sin su número.
    var showsSign = true
    let title: String
    var detail: String? = nil
    /// Se perdió el GPS: el ícono acompaña al texto que lo dice.
    var warns = false
    var time: Date? = nil
    var hasArrived = false
    /// El widget pequeño: el lugar arriba y, abajo, la ruta con el detalle.
    var isSmall = false

    static let height: CGFloat = 48

    @Environment(\.dynamicTypeSize) private var typeSize

    private var tones: RouteTones { RouteTones(route) }

    /// Un nombre largo baja a otro renglón si hay lugar: sin detalle y sin letra muy grande.
    private var titleLines: Int { detail == nil && typeSize < .xxLarge ? 2 : 1 }

    var body: some View {
        Group {
            if isSmall {
                small
            } else if detail == nil {
                row(showsLabel: true)
            } else {
                // Con un detalle largo se quita la palabra "Llegas"; la hora se queda.
                ViewThatFits(in: .horizontal) {
                    row(showsLabel: true)
                    row(showsLabel: false)
                }
            }
        }
        .foregroundStyle(Color(hex: tones.onBlock))
        .padding(.horizontal, isSmall ? 12 : 14)
        .frame(minHeight: Self.height)
        .background(LinearGradient(colors: [Color(hex: tones.blockStart), Color(hex: tones.blockEnd)],
                                   startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private func row(showsLabel: Bool) -> some View {
        HStack(spacing: 9) {
            sign(17)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    if warns, detail == nil { warning }
                    Text(title)
                }
                .font(.headline)
                .lineLimit(titleLines)
                // Con letra muy grande, antes de cortar el nombre se achica: sigue más grande que la normal.
                .minimumScaleFactor(typeSize < .xxLarge ? 0.75 : 0.6)
                if let detail {
                    HStack(spacing: 4) {
                        if warns { warning }
                        Text(detail)
                    }
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
                    // Nunca menos de 11 pt.
                    .minimumScaleFactor(0.85)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let time { clock(time, showsLabel: showsLabel) }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.footnote.weight(.semibold))
            HStack(spacing: 5) {
                sign(12)
                if let detail {
                    Text(detail)
                        .font(.caption)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sign(_ size: CGFloat) -> some View {
        if let route, showsSign {
            TicketSign(name: route.name, ink: Color(hex: tones.onBadge), fill: Color(hex: tones.badge), size: size)
                .fixedSize()
                .accessibilityLabel("Ruta \(route.name)")
        }
    }

    private var warning: some View {
        Image(systemName: "location.slash.fill")
            .accessibilityHidden(true)
    }

    private func clock(_ time: Date, showsLabel: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if hasArrived {
                Image(systemName: "checkmark.circle.fill")
                    .font(.headline)
                    .accessibilityHidden(true)
            } else if showsLabel {
                Text("Llegas")
                    .font(.footnote)
                    .opacity(0.85)
            }
            Text(time.clockTime())
                .font(.system(size: 26, weight: .bold))
                .monospacedDigit()
        }
        .fixedSize()
        // Se oye "Llegas" aunque la palabra no quepa.
        .accessibilityElement()
        .accessibilityLabel(hasArrived ? Text(time.clockTime()) : Text("Llegas \(time.clockTime())"))
    }
}
