//
//  TripStripView.swift
//  BusNap
//
//  La tira del viaje (bus → campana → bandera), como en la app. Se lee sobre
//  fondo claro u oscuro: la pantalla de bloqueo puede ser cualquiera.
//

import SwiftUI

struct TripStripView: View {
    let progress: Double
    let alarmMark: Double

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let marker: CGFloat = 22
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.3)).frame(height: 4)
                Capsule().fill(Color.choice).frame(width: max(4, width * progress), height: 4)
                symbol("bell.fill", foreground: .night, background: .sunrise)
                    .offset(x: (width - marker) * alarmMark)
                symbol("flag.fill", foreground: Color(uiColor: .systemBackground), background: Color(uiColor: .label))
                    .offset(x: width - marker)
                BusMark()
                    .fill(Color.onChoice)
                    .frame(width: 14, height: 14)
                    .frame(width: marker, height: marker)
                    .background(Color.choice, in: Circle())
                    .offset(x: (width - marker) * progress)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 22)
        .accessibilityElement()
        .accessibilityLabel("Avance del viaje")
        .accessibilityValue("\(Int(progress * 100)) %")
    }

    private func symbol(_ name: String, foreground: Color, background: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(foreground)
            .frame(width: 22, height: 22)
            .background(background, in: Circle())
    }
}
