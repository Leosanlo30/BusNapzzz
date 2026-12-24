import SwiftUI

/// El botón que inicia el viaje: uno por pantalla, siempre la misma cápsula y
/// siempre con el autobús de la luna. Crema sobre la noche; azul noche en claro.
struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    init(title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                BusMark()
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.headline)
            .foregroundStyle(Color.onAction)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: AppConstants.Layout.buttonHeight)
            .background(Color.action, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.hapticWide)
        .accessibilityLabel(title)
    }
}

#Preview {
    VStack(spacing: 20) {
        PrimaryButton(title: "Iniciar viaje") {}
        PrimaryButton(title: "Iniciar viaje a Casa") {}
    }
    .padding()
}
