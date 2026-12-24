//
//  LoadingDrive.swift
//  BusNap
//
//  Pantalla de carga: cuándo sale y cómo frena el autobús en la parada.
//  Separado de la vista para probarlo.
//

import CoreGraphics
import Foundation

enum LoadingDrive {
    /// Metros de calle que se repiten: hay un paradero cada 30 m.
    static let period = 30.0
    /// Metros por segundo mientras carga.
    static let speed = 8.0
    /// Donde empieza: a 16 m de la primera parada.
    static let start = 14.0
    /// Para frenar sin brusquedad hacen falta al menos estos metros.
    static let minimumBraking = 6.0
    /// Aunque el mapa ya esté, la calle se ve al menos este tiempo.
    static let minimumTime = 1.0
    /// Sin mapa (p. ej. sin conexión) no se espera más que esto.
    static let timeout = 4.0
    /// Lo que se ve la puerta abierta antes de pasar al mapa.
    static let hold = 0.6

    /// Solo la primera vez, antes de la guía: a diario la app abre directo al
    /// mapa, y con un viaje en curso manda el viaje.
    static func shouldShow(isFirstTime: Bool, isTripActive: Bool, demoMode: String? = nil) -> Bool {
        guard !isTripActive else { return false }
        if let demoMode { return demoMode == "loading" }
        return isFirstTime
    }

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

    /// Avance de la barra mientras carga: se acerca a 85 % sin llegar.
    static func progress(at time: Double) -> Double {
        0.85 * (1 - exp(-max(0, time) / 1.3))
    }
}
