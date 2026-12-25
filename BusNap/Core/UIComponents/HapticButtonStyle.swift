import SwiftUI

/// Respuesta al toque de toda la app: el botón cede bajo el dedo y se siente.
/// Con "Reducir movimiento" se atenúa en lugar de encogerse.
struct HapticButtonStyle: ButtonStyle {
    enum Feedback {
        /// Una acción: empieza, abre, borra.
        case impact(UIImpactFeedbackGenerator.FeedbackStyle)
        /// Elegir entre opciones: el mismo toque que los selectores de iOS.
        case selection
    }

    let feedback: Feedback
    /// Los botones de lado a lado se encogen menos: al 94 % perderían 20 pt.
    var pressedScale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        PressableLabel(configuration: configuration, feedback: feedback, pressedScale: pressedScale)
    }

    private struct PressableLabel: View {
        let configuration: ButtonStyleConfiguration
        let feedback: Feedback
        let pressedScale: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let isPressed = configuration.isPressed
            configuration.label
                // Todo el recuadro responde, no solo el dibujo: si no, un toque en la
                // orilla del engrane pasa al mapa y pone un pin.
                .contentShape(Rectangle())
                .scaleEffect(isPressed && !reduceMotion ? pressedScale : 1)
                .opacity(isEnabled ? (isPressed ? 0.8 : 1) : 0.45)
                .animation(.busnapSnap, value: isPressed)
                .onChange(of: isPressed) { _, pressed in
                    if pressed { play() }
                }
        }

        private func play() {
            switch feedback {
            case .impact(let style): UIImpactFeedbackGenerator(style: style).impactOccurred()
            case .selection: UISelectionFeedbackGenerator().selectionChanged()
            }
        }
    }
}

extension ButtonStyle where Self == HapticButtonStyle {
    static var hapticLight: HapticButtonStyle { HapticButtonStyle(feedback: .impact(.light)) }
    static var hapticMedium: HapticButtonStyle { HapticButtonStyle(feedback: .impact(.medium)) }
    static var hapticHeavy: HapticButtonStyle { HapticButtonStyle(feedback: .impact(.heavy)) }
    /// Botón o fila de lado a lado.
    static var hapticWide: HapticButtonStyle { HapticButtonStyle(feedback: .impact(.light), pressedScale: 0.98) }
    /// Opción de una banda.
    static var hapticSelection: HapticButtonStyle { HapticButtonStyle(feedback: .selection, pressedScale: 0.97) }
}
