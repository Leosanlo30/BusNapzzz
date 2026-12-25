//
//  CalmMinutesSection.swift
//  BusNap
//
//  B10 en Ajustes: el total que solo crece y lo que falta para el siguiente hito.
//

import SwiftUI

struct CalmMinutesSection: View {
    let total: Int

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Space.s) {
                Text(CalmMinutes.totalLine(total))
                    .font(.headline)
                ProgressView(value: progress)
                    .tint(Color.moonlight)
                Text(CalmMinutes.nextLine(total))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, Space.s)
            .accessibilityElement(children: .combine)
            if let reached = CalmMinutes.reached(total) {
                CalmShareButton(milestone: reached, tint: .link)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } header: {
            ListHeader("Viajes tranquilos")
        } footer: {
            Text("Suma los minutos de cada viaje en que BusNap te avisó. Nunca vuelve a cero.")
        }
    }

    /// Avance desde el hito anterior hasta el siguiente.
    private var progress: Double {
        let next = CalmMinutes.next(after: total)
        let previous = CalmMinutes.reached(total) ?? 0
        guard next > previous else { return 0 }
        return Double(total - previous) / Double(next - previous)
    }
}
