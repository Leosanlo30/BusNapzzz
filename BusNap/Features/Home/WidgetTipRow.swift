//
//  WidgetTipRow.swift
//  BusNap
//
//  B21: una sola vez, después de 3 viajes a lugares guardados. Enseña el
//  widget de verdad (en miniatura) y los dos pasos para ponerlo.
//

import SwiftUI
import WidgetKit

struct WidgetTipRow: View {
    let favorites: [SharedFavorite]
    let dismiss: () -> Void

    private var name: String { favorites.first?.name ?? String(localized: "tu viaje") }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .top, spacing: 16) {
                preview
                VStack(alignment: .leading, spacing: 8) {
                    Text("Inicia \(name) sin abrir BusNap")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    step(1, String(localized: "Mantén presionado un espacio vacío de tu pantalla de inicio."))
                    step(2, String(localized: "Toca + y busca BusNap."))
                }
            }
            Button(action: dismiss) {
                Text("Entendido")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .padding(Space.m)
        .themeCard()
        .accessibilityElement(children: .contain)
    }

    /// El widget pequeño tal cual se verá, a escala.
    private var preview: some View {
        TripsWidgetView(entry: TripsEntry(date: .now, favorites: favorites, trip: nil),
                        previewFamily: .systemSmall)
            .padding(16)
            .frame(width: 158, height: 158)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .scaleEffect(0.58)
            .frame(width: 92, height: 92)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
                .background(Color.secondary.opacity(0.15), in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
