//
//  TripsWidget.swift
//  BusNapWidgets
//
//  B21: "Avísame en Casa". Pequeño: un viaje a elegir, todo el widget es el
//  botón. Mediano: hasta 3 viajes, como "Mis viajes". B12: también en la
//  pantalla de bloqueo.
//

import AppIntents
import SwiftUI
import WidgetKit

/// Qué viaje muestra el widget pequeño (como el widget de Atajos).
struct ChooseTripWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Elegir viaje"
    static let description = IntentDescription("El viaje que inicia el widget.")

    @Parameter(title: "Viaje")
    var favorite: FavoriteEntity?

    init() {}
}

struct TripsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TripsEntry {
        TripsEntry(date: .now,
                   favorites: [SharedFavorite(id: "casa", name: String(localized: "Casa"), icon: "house.fill",
                                              color: "coral", summary: String(localized: "Te aviso 5 min antes")),
                               SharedFavorite(id: "trabajo", name: String(localized: "Trabajo"), icon: "briefcase.fill",
                                              color: "azul", summary: String(localized: "Te aviso 5 min antes"))],
                   trip: nil)
    }

    func snapshot(for configuration: ChooseTripWidgetIntent, in context: Context) async -> TripsEntry {
        let entry = current(configuration)
        return entry.favorites.isEmpty && context.isPreview ? placeholder(in: context) : entry
    }

    func timeline(for configuration: ChooseTripWidgetIntent, in context: Context) async -> Timeline<TripsEntry> {
        // La app pide recargar al guardar viajes y al iniciar o terminar uno.
        Timeline(entries: [current(configuration)], policy: .never)
    }

    private func current(_ configuration: ChooseTripWidgetIntent) -> TripsEntry {
        let favorites = SharedTrips.favorites()
        let chosen = configuration.favorite.flatMap { choice in favorites.first { $0.id == choice.id } }
        return TripsEntry(date: .now, favorites: favorites, trip: SharedTrips.trip(), chosen: chosen)
    }
}

struct TripsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: SharedTrips.widgetKind, intent: ChooseTripWidgetIntent.self,
                               provider: TripsProvider()) { entry in
            TripsWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("Avísame en…")
        .description("Inicia un viaje guardado con un toque.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
