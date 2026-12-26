//
//  WakeTimeSummary.swift
//  BusNap
//
//  El viaje en tres renglones: viajas, te despierto, bajas. Todo va en gris
//  menos la campana de la alarma, que es lo que BusNap promete, y el número de
//  cada camión, que va en el color de su letrero.
//

import SwiftUI

struct WakeTimeSummary: View {
    let alarm: Date?
    let arrival: Date?
    /// "5 min antes" o "2 paradas antes de cada bajada".
    let leadText: String
    /// "Te despierto" o, a pie, "Te aviso".
    var verb = "Te despierto"
    let place: String
    /// "Viajas unos 31 min"; `nil` mientras no se conoce la ruta.
    let journey: String?
    let distance: String?
    let isLoading: Bool
    var loadingText = "Calculando ruta…"
    let vehicle: VehicleKind
    /// Los camiones de la ruta elegida, en orden; vacío si no hay ruta.
    var buses: [Bus] = []

    struct Bus {
        let route: TransitNetwork.Route
        let title: String
        let subtitle: String
        /// "Cada 9 min. Programado a las 2:32 p.m."
        var note: String?
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if buses.isEmpty {
                row(title: journey ?? (isLoading ? loadingText : "Sin ruta todavía"), subtitle: distance) {
                    stop(fill: .card) { Image(systemName: vehicle.symbol) }
                } trailing: {
                    if isLoading { ProgressView() }
                }
                link
            }
            ForEach(Array(buses.enumerated()), id: \.offset) { _, bus in
                row(title: bus.title, subtitle: bus.subtitle, note: bus.note, wraps: true) {
                    routeStop(bus.route)
                } trailing: {}
                .accessibilityElement(children: .combine)
                link
            }
            row(title: verb, subtitle: leadText) {
                stop(fill: .sunrise) {
                    Image(systemName: "bell.fill").foregroundStyle(Color.night)
                }
            } trailing: {
                time(alarm)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenAlarm)
            link
            row(title: buses.isEmpty ? "Llegas" : "Bajas", subtitle: place, wraps: !buses.isEmpty) {
                stop(fill: .card) { Image(systemName: "flag.fill") }
            } trailing: {
                time(arrival)
            }
        }
        .animation(.busnapSnap, value: alarm)
        .animation(.busnapSnap, value: leadText)
    }

    private func row(title: String, subtitle: String?, note: String? = nil, wraps: Bool = false, @ViewBuilder icon: () -> some View,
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
                    if let note {
                        Text(note)
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Color.muted)
                    }
                }
                // El nombre de la parada es para encontrarla: no se corta.
                .lineLimit(large ? 3 : wraps ? 2 : 1)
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

    /// El número de ruta en el lugar del ícono, como en el letrero del camión.
    private func routeStop(_ route: TransitNetwork.Route) -> some View {
        Text(route.name)
            .font(.subheadline.weight(.heavy))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(Color(routeHex: route.textColor))
            .padding(.horizontal, Space.xs)
            .fixedGlyph()
            .frame(width: 44, height: 44)
            .background(Color(routeHex: route.color), in: Circle())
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
        guard let alarm else { return "\(verb) \(leadText), \(place)" }
        return "\(verb) a las \(alarm.formatted(date: .omitted, time: .shortened)), \(leadText), \(place)"
    }
}
