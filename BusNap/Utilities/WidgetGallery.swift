//
//  WidgetGallery.swift
//  BusNap
//
//  Solo DEBUG (`-demo widgets`): la Live Activity (B8) y el widget (B21, B12)
//  en sus estados, para revisarlos sin bloquear el teléfono ni añadir widgets.
//

#if DEBUG
import SwiftUI
import WidgetKit

struct WidgetGallery: View {
    private typealias State = TripActivityAttributes.ContentState
    private let alarm = Date.now.addingTimeInterval(18 * 60)
    private let arrive = Date.now.addingTimeInterval(23 * 60)
    private let route = RouteTag(name: "R105", color: "B71C50", textColor: "FFFFFF")
    private let favorites = [
        SharedFavorite(id: "1", name: String(localized: "Casa"), icon: "house.fill", color: "coral", summary: String(localized: "Te aviso \(5) min antes")),
        SharedFavorite(id: "2", name: String(localized: "Trabajo"), icon: "briefcase.fill", color: "azul", summary: String(localized: "Te aviso \(8) min antes")),
        SharedFavorite(id: "3", name: String(localized: "Escuela"), icon: "graduationcap.fill", color: "verde", summary: String(localized: "Te aviso \(5) min antes, sin sonido")),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                activity(.init(phase: .riding, distanceText: "2.2 km", alarmAt: alarm, arriveAt: arrive,
                               isGPSLost: false, progress: 0.35, alarmMark: 0.8))
                activity(.init(phase: .riding, distanceText: "3.1 km", alarmAt: nil, arriveAt: arrive,
                               isGPSLost: false, progress: 0.3, alarmMark: 0.75, route: route,
                               stopsText: String(localized: "Cambias a la \("R907") en \(State.alarmStopsText(3))"), alarmStops: 1))
                activity(.init(phase: .alarm, distanceText: "600 m", alarmAt: alarm, arriveAt: arrive,
                               isGPSLost: false, progress: 0.82, alarmMark: 0.8))
                activity(.init(phase: .alarm, distanceText: "600 m", alarmAt: nil, arriveAt: arrive,
                               isGPSLost: false, progress: 0.82, alarmMark: 0.8,
                               stopsText: String(localized: "Camina \(4) min a \("TAME 68")"), wakeTitle: String(localized: "Te bajas en \(2) paradas")))
                activity(.init(phase: .arrived, distanceText: "0 m", alarmAt: alarm, arriveAt: arrive,
                               isGPSLost: false, progress: 1, alarmMark: 0.8))
                HStack(spacing: 12) {
                    widget(.systemSmall, trip: SharedTripState(destinationName: String(localized: "Casa"), alarmAt: alarm, arriveAt: arrive),
                           size: CGSize(width: 158, height: 158))
                    widget(.systemSmall, trip: SharedTripState(destinationName: "Paseo de Montejo", alarmAt: nil, arriveAt: arrive,
                                                               route: route, alarmStops: 3),
                           size: CGSize(width: 158, height: 158))
                }
                widget(.systemSmall, trip: nil, size: CGSize(width: 158, height: 158))
                widget(.systemMedium, trip: nil, size: CGSize(width: 338, height: 158))
                widget(.systemMedium, trip: nil, size: CGSize(width: 338, height: 158))
                    .environment(\.colorScheme, .dark)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
    }

    private func activity(_ state: State) -> some View {
        LockScreenTrip(place: "Walmart Paseo de Montejo", state: state)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LockScreenTrip.background(state.phase) ?? Color(.secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func widget(_ family: WidgetFamily, trip: SharedTripState?, size: CGSize) -> some View {
        TripsWidgetView(entry: TripsEntry(date: .now, favorites: favorites, trip: trip), previewFamily: family)
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
