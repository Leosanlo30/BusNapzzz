//
//  TripActivityAttributes.swift
//  BusNap
//
//  B8: la Live Activity del viaje. La hora primero ("Te despierto 6:46"),
//  después la parada y la tira bus → campana → bandera.
//

import ActivityKit
import Foundation

/// El número de ruta en sus colores, como el letrero del camión.
nonisolated struct RouteTag: Codable, Hashable, Sendable {
    let name: String
    /// "A41000": el color de la ruta y el de su texto.
    let color: String
    let textColor: String
}

nonisolated struct TripActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        nonisolated enum Phase: String, Codable, Hashable, Sendable {
            /// En camino: descanso.
            case riding
            /// Sonó la alarma: "Bájate en la siguiente".
            case alarm
            /// Deslizó: "Llegaste" y se cierra en 2 min.
            case arrived
        }

        var phase: Phase
        var distanceText: String
        var alarmAt: Date?
        var arriveAt: Date?
        /// Como el estado de un vuelo: verde si te sigue, rojo si perdió el GPS.
        var isGPSLost: Bool
        /// 0…1 del viaje recorrido y punto donde suena.
        var progress: Double
        var alarmMark: Double
        /// Con ruta del Va y Ven: el camión en que vas o el que tomas.
        var route: RouteTag? = nil
        /// "Bajas en 4 paradas", "Cambias a la R2 en 5 paradas"…
        var stopsText: String? = nil
        /// Con aviso por paradas: cuántas faltan para que suene. Va en lugar de la hora.
        var alarmStops: Int? = nil
        /// Al sonar por paradas: "Te bajas en 2 paradas". Sin él, "Bájate en la siguiente".
        var wakeTitle: String? = nil
        /// A pie vas despierto: "Te aviso". Opcional: hay viajes guardados sin él.
        var isOnFoot: Bool? = nil

        static func wakeVerb(onFoot: Bool?) -> String { onFoot == true ? String(localized: "Te aviso") : String(localized: "Te despierto") }
        var wakeVerb: String { Self.wakeVerb(onFoot: isOnFoot) }

        static func alarmStopsText(_ count: Int) -> String {
            count == 1 ? String(localized: "1 parada") : String(localized: "\(count) paradas")
        }
    }

    var destinationName: String
}
