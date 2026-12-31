//
//  WidgetGallery.swift
//  BusNap
//
//  Solo DEBUG (`-demo widgets`): la Live Activity (B8) y el widget (B21, B12)
//  en sus estados, para revisarlos sin bloquear el teléfono ni añadir widgets.
//  `-demo card`, la tarjeta en los tres momentos de un viaje; `-demo alarms`, al sonar
//  con cada clase de ruta; `-demo arrivals`, al llegar.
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
                switch DemoLaunch.mode {
                case "card": card
                case "alarms": alarms
                case "arrivals": arrivals
                default: widgets
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
    }

    /// Un viaje, de principio a fin: la misma tarjeta.
    @ViewBuilder
    private var card: some View {
        activity(ridingState(stops: 3, progress: 0.2, text: String(localized: "Bajas en \(4) paradas")), place: "Paseo 60")
        activity(alarmState(route), place: "Paseo 60")
        activity(arrivalState(hour: 16.3, minutes: 24, routes: [route]), place: "Paseo 60")
        activity(ridingState(stops: 3, progress: 0.4, text: nil, isGPSLost: true), place: "Paseo 60")
        activity(boardingState(.walking, text: String(localized: "Camina \(4) min a \("TAME 68")")), place: "Paseo 60")
        activity(boardingState(.waiting, text: String(localized: "Espera \("R105")")), place: "Paseo 60")
    }

    /// Antes de subir: a pie a la parada, o ya en ella.
    private func boardingState(_ boarding: State.Boarding, text: String) -> State {
        .init(phase: .riding, distanceText: "3.1 km", alarmAt: nil, arriveAt: arrive, isGPSLost: false,
              progress: 0, alarmMark: 0.8, route: route, stopsText: text, boarding: boarding)
    }

    private func ridingState(stops: Int, progress: Double, text: String?, isGPSLost: Bool = false) -> State {
        .init(phase: .riding, distanceText: "3.1 km", alarmAt: nil, arriveAt: arrive, isGPSLost: isGPSLost,
              progress: progress, alarmMark: 0.8, route: route, stopsText: text, alarmStops: stops)
    }

    /// Ruta oscura, verde, amarilla, sin ruta, a pie y en un cambio de camión.
    @ViewBuilder
    private var alarms: some View {
        activity(alarmState(route), place: "Paseo 60")
        activity(alarmState(RouteTag(name: "R107", color: "0B592D", textColor: "FFFFFF")))
        activity(alarmState(RouteTag(name: "R71", color: "FDD22B", textColor: "000000")), place: "Paseo 60")
        activity(alarmState(nil), place: String(localized: "Casa"))
        activity(alarmState(nil, onFoot: true), place: String(localized: "Casa"))
        activity(alarmState(route, title: String(localized: "Te bajas en \(2) paradas"),
                            text: String(localized: "Toma \("R907") en \("TAME 68")")))
    }

    /// De día con una ruta, de noche con dos, sin ruta, y un viaje de una versión anterior.
    @ViewBuilder
    private var arrivals: some View {
        activity(arrivalState(hour: 16.3, minutes: 24, routes: [route]), place: "Paseo 60")
        activity(arrivalState(hour: 21, minutes: 72, routes: [RouteTag(name: "R64", color: "B45C18", textColor: "000000"),
                                                             RouteTag(name: "R702", color: "55278F", textColor: "FFFFFF")]))
        activity(arrivalState(hour: 7, minutes: 31, routes: nil), place: String(localized: "Casa"))
        activity(arrivalState(hour: 18, minutes: 12, routes: nil, onFoot: true), place: String(localized: "Escuela"))
        activity(.init(phase: .arrived, distanceText: "0 m", isGPSLost: false, progress: 1, alarmMark: 0.8))
    }

    private func alarmState(_ route: RouteTag?, title: String? = nil, text: String? = nil, onFoot: Bool? = nil) -> State {
        .init(phase: .alarm, distanceText: "600 m", alarmAt: nil, arriveAt: arrive, isGPSLost: false, progress: 1,
              alarmMark: 0.8, route: route, stopsText: text, wakeTitle: title, isOnFoot: onFoot)
    }

    private func arrivalState(hour: Double, minutes: Int, routes: [RouteTag]?, onFoot: Bool? = nil) -> State {
        let date = Calendar.current.startOfDay(for: .now).addingTimeInterval(hour * 3_600)
        return .init(phase: .arrived, distanceText: "0 m", isGPSLost: false, progress: 1, alarmMark: 0.8,
                     ticket: FinishedTrip(date: date, minutes: minutes, routes: routes, onFoot: onFoot))
    }

    @ViewBuilder
    private var widgets: some View {
        activity(.init(phase: .riding, distanceText: "2.2 km", alarmAt: alarm, arriveAt: arrive,
                       isGPSLost: false, progress: 0.35, alarmMark: 0.8))
        activity(.init(phase: .riding, distanceText: "3.1 km", alarmAt: nil, arriveAt: arrive,
                       isGPSLost: false, progress: 0.3, alarmMark: 0.75, route: route,
                       stopsText: String(localized: "Cambias a la \("R907") en \(State.alarmStopsText(3))"), alarmStops: 1))
        HStack(spacing: 12) {
            widget(.systemSmall, trip: SharedTripState(destinationName: String(localized: "Casa"), alarmAt: alarm, arriveAt: arrive),
                   size: CGSize(width: 158, height: 158))
            widget(.systemSmall, trip: SharedTripState(destinationName: "Paseo de Montejo", alarmAt: nil, arriveAt: arrive,
                                                       route: route, alarmStops: 3),
                   size: CGSize(width: 158, height: 158))
        }
        widget(.systemMedium, trip: SharedTripState(destinationName: "Paseo de Montejo", alarmAt: nil, arriveAt: arrive,
                                                    route: route, alarmStops: 3), size: CGSize(width: 338, height: 158))
        widget(.systemSmall, trip: nil, size: CGSize(width: 158, height: 158))
        widget(.systemMedium, trip: nil, size: CGSize(width: 338, height: 158))
        widget(.systemMedium, trip: nil, size: CGSize(width: 338, height: 158))
            .environment(\.colorScheme, .dark)
    }

    private func activity(_ state: State, place: String = "Walmart Paseo de Montejo") -> some View {
        LockScreenTrip(place: place, state: state)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.notice)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func widget(_ family: WidgetFamily, trip: SharedTripState?, size: CGSize) -> some View {
        TripsWidgetView(entry: TripsEntry(date: .now, favorites: favorites, trip: trip), previewFamily: family)
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
