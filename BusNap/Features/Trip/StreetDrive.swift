//
//  StreetDrive.swift
//  BusNap
//
//  Cómo avanza el autobús del amanecer y cómo frena en la parada.
//  Separado de la vista para probarlo.
//

import CoreGraphics
import Foundation

enum StreetDrive {
    /// Metros de calle que se repiten: hay un paradero cada 30 m.
    static let period = 30.0
    /// Metros por segundo en marcha.
    static let speed = 8.0
    /// Donde empieza: a 16 m de la primera parada.
    static let start = 14.0
    /// Para frenar sin brusquedad hacen falta al menos estos metros.
    static let minimumBraking = 6.0

    struct Arrival: Equatable {
        /// Metros hasta la parada.
        let distance: Double
        /// Segundos hasta quedar detenido.
        let duration: Double
        /// Segundo punto de control (vertical) de la curva cúbica: hace que el
        /// frenado empiece a la velocidad que ya llevaba, sin saltos.
        let firstControlY: Double
    }

    /// Frenado desde `position` (metros recorridos) hasta la siguiente parada.
    static func arrival(from position: Double) -> Arrival {
        let phase = position.truncatingRemainder(dividingBy: period)
        var distance = period - (phase < 0 ? phase + period : phase)
        if distance < minimumBraking { distance += period }
        let duration = min(2 * distance / speed, 1.2 + distance * 0.03)
        // Bézier con tiempos en 1/3 y 2/3 = cúbica de Hermite: la pendiente
        // inicial es v·T/d, y la final es cero.
        return Arrival(distance: distance, duration: duration,
                       firstControlY: speed * duration / (3 * distance))
    }
}
