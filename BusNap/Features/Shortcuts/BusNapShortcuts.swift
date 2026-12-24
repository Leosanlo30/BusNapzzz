//
//  BusNapShortcuts.swift
//  BusNap
//
//  B12: las frases de Siri. Solo la app las declara; los intents viven en Shared.
//

import AppIntents

struct BusNapShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTripIntent(),
                    phrases: ["Despiértame en \(\.$favorite) con \(.applicationName)",
                              "Avísame en \(\.$favorite) con \(.applicationName)",
                              "Inicia mi viaje a \(\.$favorite) en \(.applicationName)"],
                    shortTitle: "Despiértame en…",
                    systemImageName: "moon.zzz.fill")
    }
}

extension SharedFavorite {
    init(_ destination: Destination, summary: String = "") {
        self.init(id: PlaceFeedback.key(for: destination),
                  name: destination.name ?? "Viaje guardado",
                  icon: destination.icon ?? "star.fill",
                  color: destination.tripColor.rawValue,
                  summary: summary)
    }
}

extension FavoriteEntity {
    init(_ destination: Destination) {
        self.init(SharedFavorite(destination))
    }
}
