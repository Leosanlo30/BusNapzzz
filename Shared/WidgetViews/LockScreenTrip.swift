//
//  LockScreenTrip.swift
//  BusNap
//
//  B8: la Live Activity en la pantalla de bloqueo, como Flighty: las dos horas
//  mandan (cuándo suena y cuándo llegas), la tira en medio y el estado en color.
//

import SwiftUI

struct LockScreenTrip: View {
    let place: String
    let state: TripActivityAttributes.ContentState

    var body: some View {
        switch state.phase {
        case .riding: riding
        case .alarm: alarm
        case .arrived: arrived
        }
    }

    private var riding: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .lastTextBaseline) {
                Group {
                    if let stops = state.alarmStops {
                        value(String(localized: "\(state.wakeVerb) en"),
                              TripActivityAttributes.ContentState.alarmStopsText(stops), alignment: .leading)
                    } else {
                        time(state.wakeVerb, state.alarmAt, alignment: .leading)
                    }
                }
                .foregroundStyle(Color.wake)
                Spacer()
                time(String(localized: "Llegas"), state.arriveAt, alignment: .trailing)
            }
            TripStripView(progress: state.progress, alarmMark: state.alarmMark)
            HStack(spacing: 8) {
                if let route = state.route {
                    RouteTagView(route: route, font: .footnote.weight(.heavy))
                }
                Text(state.stopsText ?? String(localized: "\(state.distanceText) a \(place)"))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                status
            }
            .font(.footnote.weight(.medium))
        }
        .padding(16)
    }

    private func time(_ label: String, _ date: Date?, alignment: HorizontalAlignment) -> some View {
        value(label, date.map { $0.formatted(date: .omitted, time: .shortened) } ?? "--:--", alignment: alignment)
    }

    private func value(_ label: String, _ text: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(text)
                .font(.system(size: 30, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    /// Con ruta, la línea es de las paradas: "Siguiéndote" queda en el punto verde.
    /// Si se pierde el GPS, siempre lo dice.
    private var status: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(state.isGPSLost ? Color.danger : Color.safe)
                .frame(width: 7, height: 7)
            if state.isGPSLost || state.route == nil {
                Text(state.isGPSLost ? "Perdí el GPS" : "Siguiéndote")
                    .foregroundStyle(state.isGPSLost ? Color.danger : Color.safe)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.isGPSLost ? "Perdí el GPS" : "Siguiéndote")
    }

    private var alarm: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.wakeTitle ?? String(localized: "Bájate en la siguiente"))
                .font(.title2.weight(.bold))
            Text(state.stopsText ?? String(localized: "Ya casi llegas a \(place)."))
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
        }
        .foregroundStyle(Color.night)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    private var arrived: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title)
                .foregroundStyle(Color.safe)
            VStack(alignment: .leading, spacing: 2) {
                Text("Llegaste a \(place)")
                    .font(.headline)
                    .lineLimit(2)
                Text("Desliza para quitar este aviso.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    /// Solo la alarma cambia el fondo: es lo único que debe llamar la atención.
    static func background(_ phase: TripActivityAttributes.ContentState.Phase) -> Color? {
        phase == .alarm ? .sunrise : nil
    }
}
