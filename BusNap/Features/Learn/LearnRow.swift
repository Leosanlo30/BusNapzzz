//
//  LearnRow.swift
//  BusNap
//

import SwiftUI

/// En Preparar, cuando no hay ruta: "No conozco tu camión". Se aprende viajando.
struct LearnRow: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Toggle(isOn: $settings.learnsRoutes) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Aprender tu ruta")
                    .font(.body.weight(.semibold))
                Text("No conozco tu camión. Usa más batería y se guarda solo en tu iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Color.choice)
        .frame(minHeight: 44)
    }
}
