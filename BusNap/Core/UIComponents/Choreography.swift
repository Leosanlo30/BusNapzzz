//
//  Choreography.swift
//  BusNap
//

import SwiftUI

/// Una secuencia de animaciones en la que cada paso empieza a su hora y en su
/// propia actualización de la vista.
///
/// Varias `withAnimation(….delay(…))` seguidas dentro de `onAppear` u
/// `onChange` se funden en una sola transacción: se pierden los retrasos y
/// todo se mueve a la vez. Separar los pasos en el tiempo conserva la curva y
/// el momento de cada uno. Los pasos van en orden; dos pasos a la misma hora
/// comparten actualización, así que llevan la misma animación.
enum Choreography {
    /// Un cuadro a 60 Hz: para separar dos pasos que empiezan juntos.
    static let frame = 1.0 / 60

    struct Step {
        let at: Double
        let animation: Animation
        let change: () -> Void

        init(at: Double, _ animation: Animation, _ change: @escaping () -> Void) {
            self.at = at
            self.animation = animation
            self.change = change
        }
    }

    /// Reproduce los pasos. Cancela la tarea devuelta para detenerlos.
    static func play(_ steps: [Step]) -> Task<Void, Never> {
        Task {
            var elapsed = 0.0
            for step in steps {
                if step.at > elapsed {
                    try? await Task.sleep(for: .seconds(step.at - elapsed))
                    elapsed = step.at
                }
                guard !Task.isCancelled else { return }
                withAnimation(step.animation) { step.change() }
            }
        }
    }
}
