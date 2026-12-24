//
//  WakeTimeSummary.swift
//  BusNap
//
//  El viaje en tres renglones: viajas, te despierto, bajas. Todo va en gris
//  menos la campana de la alarma, que es lo que BusNap promete.
//

import SwiftUI

struct WakeTimeSummary: View {
    let alarm: Date?
    let arrival: Date?
    let leadMinutes: Int
    let place: String
    /// "Viajas unos 31 min"; `nil` mientras no se conoce la ruta.
    let journey: String?
    let distance: String?
    let isLoading: Bool
    let vehicle: VehicleKind

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            row(title: journey ?? (isLoading ? "Calculando ruta…" : "Sin ruta todavía"), subtitle: distance) {
                stop(fill: .card) { Image(systemName: vehicle.symbol) }
            } trailing: {
                if isLoading { ProgressView() }
            }
            link
            row(title: "Te despierto", subtitle: "\(leadMinutes) min antes") {
                stop(fill: .sunrise) {
                    Image(systemName: "bell.fill").foregroundStyle(Color.night)
                }
            } trailing: {
                time(alarm)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenAlarm)
            link
            row(title: "Bajas", subtitle: place) {
                stop(fill: .card) { Image(systemName: "flag.fill") }
            } trailing: {
                time(arrival)
            }
        }
        .animation(.busnapSnap, value: alarm)
        .animation(.busnapSnap, value: leadMinutes)
    }

    private func row(title: String, subtitle: String?, @ViewBuilder icon: () -> some View,
                     @ViewBuilder trailing: () -> some View) -> some View {
        // Con letra muy grande la hora baja de renglón: lado a lado, una de las dos se corta.
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.m))
        return HStack(spacing: Space.m) {
            icon()
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Color.muted)
                            .contentTransition(.numericText())
                    }
                }
                .lineLimit(large ? 2 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
            }
        }
        .frame(minHeight: 48)
    }

    private func stop(fill: Color, @ViewBuilder glyph: () -> some View) -> some View {
        glyph()
            .font(.body.weight(.semibold))
            .fixedGlyph()
            .frame(width: 44, height: 44)
            .background(fill, in: Circle())
            .accessibilityHidden(true)
    }

    /// El camino entre una parada y la siguiente.
    private var link: some View {
        Capsule()
            .fill(Color.muted.opacity(0.5))
            .frame(width: 3, height: 10)
            .frame(width: 44)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
    }

    /// Al cambiar el aviso, los números ruedan a la hora nueva: se ve el efecto de lo que tocaste.
    @ViewBuilder private func time(_ date: Date?) -> some View {
        if let date {
            Text(date.formatted(date: .omitted, time: .shortened))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
        }
    }

    private var spokenAlarm: String {
        guard let alarm else { return "Te despierto \(leadMinutes) minutos antes de llegar a \(place)" }
        return "Te despierto a las \(alarm.formatted(date: .omitted, time: .shortened)), \(leadMinutes) minutos antes de llegar a \(place)"
    }
}
