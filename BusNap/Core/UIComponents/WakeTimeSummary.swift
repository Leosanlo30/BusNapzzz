//
//  WakeTimeSummary.swift
//  BusNap
//
//  El viaje en tres renglones: viajas, te despierto, bajas. Todo va en gris
//  menos la alarma, que es lo que BusNap promete: su campana y su hora.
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

    @ScaledMetric(relativeTo: .title) private var wakeSize: CGFloat = 40

    var body: some View {
        VStack(spacing: 0) {
            row(title: journey ?? (isLoading ? "Calculando ruta…" : "Sin ruta todavía"), subtitle: distance) {
                stop(fill: .card) { vehicleGlyph }
            } trailing: {
                if isLoading { ProgressView() }
            }
            link
            row(title: "Te despierto", subtitle: "\(leadMinutes) min antes") {
                stop(fill: .sunrise) {
                    Image(systemName: "bell.fill").foregroundStyle(Color.night)
                }
            } trailing: {
                wakeTime
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenAlarm)
            link
            row(title: "Bajas", subtitle: place) {
                stop(fill: .card) { Image(systemName: "flag.fill") }
            } trailing: {
                if let arrival {
                    Text(arrival.formatted(date: .omitted, time: .shortened))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                }
            }
        }
        .animation(.busnapSnap, value: alarm)
        .animation(.busnapSnap, value: leadMinutes)
    }

    private func row(title: String, subtitle: String?, @ViewBuilder icon: () -> some View,
                     @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: Space.m) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                        .contentTransition(.numericText())
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .frame(minHeight: 48)
    }

    private func stop(fill: Color, @ViewBuilder glyph: () -> some View) -> some View {
        glyph()
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .background(fill, in: Circle())
            .accessibilityHidden(true)
    }

    @ViewBuilder private var vehicleGlyph: some View {
        if vehicle == .bus {
            // Sobre el vidrio, una figura sin color propio sale apagada.
            BusMark().fill(Color(uiColor: .label)).frame(width: 24, height: 24)
        } else {
            Image(systemName: vehicle.symbol)
        }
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
    @ViewBuilder private var wakeTime: some View {
        if let alarm {
            let parts = Self.split(alarm)
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Text(parts.value)
                    .font(.system(size: wakeSize, weight: .bold).width(.condensed))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(parts.unit).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.wake)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
    }

    private var spokenAlarm: String {
        guard let alarm else { return "Te despierto \(leadMinutes) minutos antes de llegar a \(place)" }
        return "Te despierto a las \(alarm.formatted(date: .omitted, time: .shortened)), \(leadMinutes) minutos antes de llegar a \(place)"
    }

    /// "1:28 p.m." separado en hora y a.m./p.m.; con reloj de 24 horas no hay segunda parte.
    static func split(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> (value: String, unit: String) {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = timeZone
        let text = date.formatted(style.attributed)
        var value = "", unit = ""
        for run in text.runs {
            let piece = String(text[run.range].characters)
            if run.dateField == .amPM { unit += piece } else { value += piece }
        }
        return (value.trimmingCharacters(in: .whitespacesAndNewlines), unit.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
