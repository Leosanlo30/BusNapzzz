//
//  DestinationRow.swift
//  BusNap
//

import SwiftUI

/// Un lugar guardado: su icono sobre su color, el nombre y cuándo te avisa.
/// Las filas no se unen entre sí: Casa y Trabajo son destinos, no una ruta.
struct DestinationRow<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .fixedGlyph()
                .frame(width: 44, height: 44)
                .background(color, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

            trailing
        }
        .contentShape(Rectangle())
    }
}
