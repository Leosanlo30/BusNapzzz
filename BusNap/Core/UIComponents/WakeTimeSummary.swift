//
//  WakeTimeSummary.swift
//  BusNap
//
//  Lo que BusNap promete, en grande: a qué hora te despierta. Es el único dato
//  gigante de "Preparar viaje" y usa la misma cifra condensada que el viaje,
//  para que al iniciar se sienta como la misma pieza.
//

import SwiftUI

struct WakeTimeSummary: View {
    let alarm: Date?
    let arrival: Date?
    let leadMinutes: Int
    let place: String
    /// "Viajas 31 min · 8.8 km"; `nil` mientras no se conoce la ruta.
    let journey: String?
    let isLoading: Bool
    let alarmMark: Double
    let vehicle: VehicleKind

    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 68

    private var blockInk: Color? { PaletteValues.current.wakeInk.map { Color(uiColor: UIColor(hex: $0)) } }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Te despierto")
                    .font(.headline)
                figure
                Text(alarm == nil ? "de llegar a \(place)" : "\(leadMinutes) min antes de llegar a \(place)")
                    .font(.subheadline)
                    .foregroundStyle(blockInk ?? .muted)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            .wakeBlock()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenAlarm)

            VStack(spacing: Space.s) {
                TripStripView(progress: 0, alarmMark: alarmMark, vehicleSymbol: vehicle.symbol)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline) {
                    Text(journey ?? (isLoading ? "Calculando ruta…" : "Sin ruta todavía"))
                        .foregroundStyle(Color.muted)
                    Spacer(minLength: Space.s)
                    if let arrival {
                        Text("Bajas \(arrival.formatted(date: .omitted, time: .shortened))")
                            .fontWeight(.semibold)
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.busnapSnap, value: alarm)
        .animation(.busnapSnap, value: leadMinutes)
    }

    /// Al cambiar el aviso, los números ruedan a la hora nueva: se ve el efecto de lo que tocaste.
    private var figure: some View {
        let parts = figureParts
        return HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Text(parts.value)
                .font(.system(size: figureSize, weight: .bold).width(.condensed))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(parts.unit)
                .font(.title3.weight(.semibold))
        }
        .foregroundStyle(blockInk ?? .wake)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .redacted(reason: isLoading && alarm == nil ? .placeholder : [])
    }

    private var figureParts: (value: String, unit: String) {
        guard let alarm else {
            // El hueco mide lo mismo que la hora: cuando llega, nada salta.
            return isLoading ? ("00:00", "a.m.") : ("\(leadMinutes)", "min antes")
        }
        return Self.split(alarm)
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

private extension View {
    /// El bloque amarillo de los faros, solo en la paleta que lo pide.
    @ViewBuilder func wakeBlock() -> some View {
        if let ink = PaletteValues.current.wakeInk {
            padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Color(uiColor: UIColor(hex: ink)))
                .background(Color.sunrise, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        } else {
            self
        }
    }
}
