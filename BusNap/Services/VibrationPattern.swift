//
//  VibrationPattern.swift
//  BusNap
//

import Foundation

/// Patrón de vibración hecho con ráfagas del motor del sistema
/// (`kSystemSoundID_Vibrate`, unos 0.4 s cada una).
struct VibrationPattern: Equatable, Sendable {
    struct Step: Equatable, Sendable {
        /// Ráfagas seguidas, sin pausa entre ellas.
        let bursts: Int
        /// Silencio después del paso.
        let pause: Duration

        var vibratingTime: Duration { VibrationPattern.burstDuration * bursts }
    }

    /// Duración aproximada de una ráfaga del sistema.
    static let burstDuration: Duration = .milliseconds(400)

    let steps: [Step]
    /// Si se repite hasta que alguien la detenga.
    let repeats: Bool

    var vibratingTime: Duration { steps.reduce(.zero) { $0 + $1.vibratingTime } }
    var cycleDuration: Duration { steps.reduce(.zero) { $0 + $1.vibratingTime + $1.pause } }

    /// Tres vibraciones largas (~1.2 s) casi seguidas y un respiro corto:
    /// vibra el 72 % del tiempo, para sentirse en el bolsillo aun dormido.
    static let alarm = VibrationPattern(
        steps: [
            Step(bursts: 3, pause: .milliseconds(300)),
            Step(bursts: 3, pause: .milliseconds(300)),
            Step(bursts: 3, pause: .milliseconds(800)),
        ],
        repeats: true
    )

    /// "Pide tu parada" con el teléfono en la mano (B17): dos toques cortos,
    /// una sola vez. Avisa sin sonar como alarma.
    static let nudge = VibrationPattern(
        steps: [
            Step(bursts: 1, pause: .milliseconds(150)),
            Step(bursts: 1, pause: .zero),
        ],
        repeats: false
    )

    /// Una vibración larga de la alarma, para probarla en Ajustes.
    static let preview = VibrationPattern(steps: [alarm.steps[0]], repeats: false)
}
