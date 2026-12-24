//
//  TimelineRow.swift
//  BusNap
//

import SwiftUI

/// Fila con una cápsula de color, unida a la siguiente por una línea.
/// Solo usa figuras planas: es barata aunque haya muchas.
struct TimelineRow<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: String
    var subtitle: String?
    var capsuleHeight: CGFloat = 52
    /// Color de la fila siguiente, o `nil` si es la última.
    var nextColor: Color?
    /// Texto en lugar del ícono, como el número de ruta ("R64").
    var label: String?
    var labelColor: Color = .white
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Group {
                    if let label {
                        Text(label)
                            .font(.subheadline.weight(.heavy))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 4)
                            .foregroundStyle(labelColor)
                    } else {
                        Image(systemName: icon)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 52, height: capsuleHeight)
                .background(color, in: Capsule())

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            if let nextColor {
                LinearGradient(colors: [color, nextColor], startPoint: .top, endPoint: .bottom)
                    .frame(width: 4, height: 14)
                    .padding(.leading, 24)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Hora alineada a la derecha de una fila.
struct TimelineTime: View {
    let date: Date?

    var body: some View {
        if let date {
            Text(date.formatted(date: .omitted, time: .shortened))
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
    }
}
