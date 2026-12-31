//
//  TripActivityAttributes.swift
//  BusNap
//
//  B8: la Live Activity del viaje y lo que dice en cada momento: en camino, al
//  sonar y al llegar.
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

        nonisolated enum Boarding: String, Codable, Hashable, Sendable { case walking, waiting }

        var phase: Phase
        var distanceText: String
        var alarmAt: Date?
        var arriveAt: Date?
        /// Como el estado de un vuelo: verde si te sigue, rojo si perdió el GPS.
        var isGPSLost: Bool
        /// 0…1 del viaje recorrido y punto donde suena.
        var progress: Double
        var alarmMark: Double
        /// Con ruta del Va y Ven: el camión en que vas o el que tomas. Al sonar, el que dejas.
        var route: RouteTag? = nil
        /// "Bajas en 4 paradas", "Cambias a la R2 en 5 paradas"…
        var stopsText: String? = nil
        /// Con aviso por paradas: cuántas faltan para que suene. Va en lugar de la hora.
        var alarmStops: Int? = nil
        /// Al sonar por paradas: "Te bajas en 2 paradas". Sin él, "Bájate en la siguiente".
        var wakeTitle: String? = nil
        /// A pie vas despierto: "Te aviso". Opcional: hay viajes guardados sin él.
        var isOnFoot: Bool? = nil
        /// Antes de subir: caminas a tu parada o esperas en ella. Opcional por lo mismo.
        var boarding: Boarding? = nil
        /// Al llegar: el viaje que se imprime en el boleto. Opcional por lo mismo.
        var ticket: FinishedTrip? = nil

        /// Quién va por la línea: el camión solo cuando ya vas en él, porque antes no se sabe dónde viene.
        var traveler: String {
            switch boarding {
            case .walking: "figure.walk"
            case .waiting: "figure.stand"
            case nil: isOnFoot == true ? "figure.walk" : "bus.fill"
            }
        }

        /// El renglón grande de la tarjeta: en el mismo lugar durante todo el viaje.
        var title: String {
            switch phase {
            case .riding: ridingTitle
            case .alarm: wakeTitle ?? (isOnFoot == true ? String(localized: "Ya casi llegas") : String(localized: "Bájate en la siguiente"))
            case .arrived: String(localized: "Llegaste")
            }
        }

        private var ridingTitle: String {
            if let alarmStops {
                guard alarmStops > 0 else {
                    return isOnFoot == true ? String(localized: "Ya casi te aviso") : String(localized: "Ya casi te despierto")
                }
                return String(localized: "\(wakeVerb) en \(Self.alarmStopsText(alarmStops))")
            }
            if let time = alarmAt?.clockTime() {
                return isOnFoot == true ? String(localized: "Te aviso \(time)") : String(localized: "Te despierto \(time)")
            }
            return knownDistance.map { String(localized: "Faltan \($0)") } ?? String(localized: "En camino")
        }

        /// En camino, lo que va debajo del lugar: qué sigue o, si se perdió, el GPS.
        var detail: String? {
            guard phase == .riding else { return nil }
            if isGPSLost { return String(localized: "Perdí el GPS") }
            return stopsText ?? (alarmStops == nil && alarmAt == nil ? nil : knownDistance)
        }

        /// Mientras no hay ubicación, la distancia llega como "…".
        private var knownDistance: String? { distanceText.contains(where: \.isNumber) ? distanceText : nil }

        static func wakeVerb(onFoot: Bool?) -> String { onFoot == true ? String(localized: "Te aviso") : String(localized: "Te despierto") }
        var wakeVerb: String { Self.wakeVerb(onFoot: isOnFoot) }

        static func alarmStopsText(_ count: Int) -> String {
            count == 1 ? String(localized: "1 parada") : String(localized: "\(count) paradas")
        }
    }

    var destinationName: String
}
