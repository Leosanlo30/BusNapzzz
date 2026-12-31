//
//  TripLiveActivity.swift
//  BusNapWidgets
//
//  B8: pantalla de bloqueo (ver `LockScreenTrip`) e isla dinámica. Compacta:
//  la hora a la que suena. Expandida: las dos horas, la tira y "Terminar viaje".
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            LockScreenTrip(place: context.attributes.destinationName, state: context.state)
                .activityBackgroundTint(LockScreenTrip.background(context.state.phase))
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if let stops = state.alarmStops {
                        islandValue(String(localized: "\(state.wakeVerb) en"),
                                    TripActivityAttributes.ContentState.alarmStopsText(stops), color: .sunrise)
                    } else {
                        islandTime(state.wakeVerb, state.alarmAt, color: .sunrise)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    islandTime(String(localized: "Llegas"), state.arriveAt, color: .white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if state.phase == .riding {
                        VStack(spacing: 10) {
                            TripStripView(progress: state.progress, alarmMark: state.alarmMark)
                            HStack {
                                if let route = state.route {
                                    RouteTagView(route: route, font: .footnote.weight(.heavy))
                                }
                                Text(state.stopsText ?? String(localized: "\(state.distanceText) a \(context.attributes.destinationName)"))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Button(intent: EndTripIntent()) {
                                    Text("Terminar")
                                        .font(.footnote.weight(.semibold))
                                }
                                .tint(.danger)
                            }
                        }
                    } else {
                        Text(state.phase == .alarm ? state.wakeTitle ?? String(localized: "Bájate en la siguiente")
                                                   : String(localized: "Llegaste a \(context.attributes.destinationName)"))
                            .font(.headline)
                    }
                }
            } compactLeading: {
                Image(systemName: state.phase == .arrived ? "checkmark.circle.fill" : "alarm.fill")
                    .foregroundStyle(state.phase == .arrived ? Color.safe : Color.sunrise)
            } compactTrailing: {
                if state.phase == .riding, let route = state.route {
                    // Con aviso por paradas no hay hora: el camión en que vas.
                    Text(route.name)
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color(routeHex: route.color) == .black ? .white : Color(routeHex: route.color))
                } else {
                    Text(state.phase == .riding
                         ? state.alarmAt.map { $0.clockTime() } ?? state.distanceText
                         : state.phase == .alarm ? String(localized: "Ya") : String(localized: "Listo"))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
            } minimal: {
                Image(systemName: state.phase == .arrived ? "checkmark" : "alarm.fill")
                    .foregroundStyle(state.phase == .arrived ? Color.safe : Color.sunrise)
            }
            .keylineTint(.sunrise)
        }
    }

    private func islandTime(_ label: String, _ date: Date?, color: Color) -> some View {
        islandValue(label, date.map { $0.formatted(date: .omitted, time: .shortened) } ?? "--:--", color: color)
    }

    private func islandValue(_ label: String, _ text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(.horizontal, 4)
    }
}
