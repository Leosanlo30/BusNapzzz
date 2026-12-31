//
//  TripsWidgetView.swift
//  BusNap
//
//  B21 y B12: el widget "Avísame en…". Como "Mis viajes" en la app: cada viaje
//  con su color, lo que la app recuerda y "Iniciar". Con viaje en curso, como
//  la alarma del Reloj: la hora en grande.
//

import AppIntents
import SwiftUI
import WidgetKit

struct TripsEntry: TimelineEntry {
    let date: Date
    let favorites: [SharedFavorite]
    let trip: SharedTripState?
    /// El viaje elegido para el widget pequeño (o el primero).
    var chosen: SharedFavorite? = nil
}

struct TripsWidgetView: View {
    @Environment(\.widgetFamily) private var systemFamily
    let entry: TripsEntry
    /// Solo para la galería de depuración: el sistema da el tamaño real.
    var previewFamily: WidgetFamily?

    private var family: WidgetFamily { previewFamily ?? systemFamily }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: home
        }
    }

    // MARK: - Pantalla de inicio

    @ViewBuilder
    private var home: some View {
        if let trip = entry.trip {
            tripNow(trip)
        } else if let first = entry.chosen ?? entry.favorites.first {
            if family == .systemSmall {
                oneTap(first)
            } else {
                list(Array(entry.favorites.prefix(3)))
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sin viajes guardados")
                    .font(.headline)
                Text("Guarda Casa o Trabajo en BusNap.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    /// Pequeño: un solo viaje, todo el widget es el botón.
    private func oneTap(_ favorite: SharedFavorite) -> some View {
        Button(intent: StartTripIntent(favorite: FavoriteEntity(favorite))) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    badge(favorite, size: 40)
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(favorite.tripColor.color)
                }
                Spacer(minLength: 0)
                Text(favorite.name)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(favorite.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Iniciar viaje a \(favorite.name). \(favorite.summary)")
    }

    /// Mediano: la lista de "Mis viajes".
    private func list(_ favorites: [SharedFavorite]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(favorites.enumerated()), id: \.element.id) { index, favorite in
                if index > 0 { Divider().padding(.leading, 42) }
                Button(intent: StartTripIntent(favorite: FavoriteEntity(favorite))) {
                    HStack(spacing: 12) {
                        badge(favorite, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(favorite.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(favorite.summary)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text("Iniciar")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: 26)
                            .background(favorite.tripColor.color, in: Capsule())
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Iniciar viaje a \(favorite.name)")
            }
        }
    }

    /// Con viaje en curso: como la alarma del Reloj.
    private func tripNow(_ trip: SharedTripState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(trip.alarmStops == nil ? trip.wakeVerb : String(localized: "\(trip.wakeVerb) en"), systemImage: "alarm.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.wake)
            if let stops = trip.alarmStops {
                // Con aviso por paradas: el número manda, como la hora.
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(stops)")
                        .font(.system(size: 44, weight: .semibold))
                        .monospacedDigit()
                    Text(stops == 1 ? "parada" : "paradas")
                        .font(.headline)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            } else {
                Text(trip.alarmAt.map { $0.clockTime() } ?? "--:--")
                    .font(.system(size: 44, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if let route = trip.route {
                    RouteTagView(route: route, font: .caption.weight(.heavy))
                }
                Text(trip.destinationName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            if let arriveAt = trip.arriveAt {
                Text("Llegas \(arriveAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// El ícono del viaje sobre su color, igual que en la app.
    private func badge(_ favorite: SharedFavorite, size: CGFloat) -> some View {
        Image(systemName: favorite.icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(favorite.tripColor.color, in: Circle())
    }

    // MARK: - Pantalla de bloqueo

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let stops = entry.trip?.alarmStops {
                VStack(spacing: 0) {
                    Image(systemName: "alarm.fill").font(.caption2)
                    Text("\(stops)")
                        .font(.system(size: 17, weight: .semibold))
                        .monospacedDigit()
                }
            } else if let alarmAt = entry.trip?.alarmAt {
                VStack(spacing: 0) {
                    Image(systemName: "alarm.fill").font(.caption2)
                    Text(alarmAt.clockTime())
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                }
            } else {
                Image(systemName: "bus.fill").font(.title3)
            }
        }
        .widgetAccentable()
        .accessibilityLabel(circularLabel)
    }

    private var circularLabel: String {
        if let stops = entry.trip?.alarmStops {
            return String(localized: "BusNap: te despierto en \(TripActivityAttributes.ContentState.alarmStopsText(stops))")
        }
        guard let trip = entry.trip, let alarmAt = trip.alarmAt else { return String(localized: "Abrir BusNap") }
        let time = alarmAt.formatted(date: .omitted, time: .shortened)
        return trip.isOnFoot == true ? String(localized: "BusNap: te aviso \(time)") : String(localized: "BusNap: te despierto \(time)")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let trip = entry.trip {
                Label(trip.alarmStops.map { String(localized: "En \(TripActivityAttributes.ContentState.alarmStopsText($0))") }
                      ?? trip.alarmAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? String(localized: "Viaje en curso"),
                      systemImage: "alarm.fill")
                    .font(.headline)
                    .widgetAccentable()
                Text(trip.route.map { String(localized: "\($0.name) a \(trip.destinationName)") } ?? trip.destinationName)
            } else if let first = entry.favorites.first {
                Text("Avísame en \(first.name)")
                    .font(.headline)
                    .widgetAccentable()
                Text(first.summary)
            } else {
                Text("BusNap").font(.headline).widgetAccentable()
                Text("Guarda un viaje")
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
