//
//  TripActivityAttributes.swift
//  BusNap
//
//  B8: la Live Activity del viaje. La hora primero ("Te despierto 6:46"),
//  después la parada y la tira bus → campana → bandera.
//

import ActivityKit
import Foundation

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
    }

    var destinationName: String
}
