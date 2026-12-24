//
//  StartTripControl.swift
//  BusNapWidgets
//
//  B12: control del Centro de Control y del botón de acción, "BusNap: Casa".
//  Solo iOS 18 o posterior.
//

import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct StartTripControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.leonardo.BusNap.StartTrip",
                                      intent: ChooseTripControlIntent.self) { configuration in
            ControlWidgetButton(action: ControlTripIntent(favorite: configuration.favorite)) {
                Label(configuration.favorite.map { "BusNap: \($0.name)" } ?? "BusNap", systemImage: "moon.zzz.fill")
            }
        }
        .displayName("Iniciar viaje")
        .description("Inicia un viaje guardado de BusNap.")
        .promptsForUserConfiguration()
    }
}

@available(iOS 18.0, *)
struct ChooseTripControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Elegir viaje"

    @Parameter(title: "Viaje")
    var favorite: FavoriteEntity?

    init() {}
}
