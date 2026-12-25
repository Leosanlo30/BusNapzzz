//
//  UndoToast.swift
//  BusNap
//

import SwiftUI

/// "Viaje terminado · Deshacer". La cuenta atrás se ve, para que se entienda
/// que la opción desaparece. Flota: abajo en Inicio, arriba en el viaje.
struct UndoToast: View {
    let title: String
    var message: String?
    var window: Double = MapDashboardViewModel.undoWindow
    let undo: () -> Void

    @State private var start = Date.now

    var body: some View {
        HStack(spacing: Space.m) {
            TimelineView(.animation(minimumInterval: 0.1)) { context in
                let elapsed = context.date.timeIntervalSince(start)
                let remaining = max(0, 1 - elapsed / window)
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 3)
                    Circle().trim(from: 0, to: remaining)
                        .stroke(Color.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int(ceil(remaining * window)))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
                .fixedGlyph()
                .frame(width: 30, height: 30)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                }
            }
            Spacer(minLength: Space.s)
            Button("Deshacer", action: undo)
                .font(.body.weight(.semibold))
                .frame(minHeight: 44)
        }
        .padding(.leading, Space.l)
        .padding(.trailing, Space.l)
        .padding(.vertical, Space.s)
        .glassSurface(cornerRadius: Radius.floating)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
