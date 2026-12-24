import SwiftUI

/// El botón que hace avanzar: uno por pantalla, siempre la misma cápsula.
/// Crema de luna sobre la noche; azul noche en el tema claro.
struct PrimaryButton: View {
    let title: String
    var icon: String?
    let action: () -> Void

    init(title: String, icon: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .accessibilityHidden(true)
                }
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
        .buttonStyle(.hapticLight)
        .accessibilityLabel(title)
    }
}

#Preview {
    VStack(spacing: 20) {
        PrimaryButton(title: "Iniciar viaje", icon: "bell.and.waves.left.and.right.fill") {}
        PrimaryButton(title: "Iniciar viaje a Casa") {}
    }
    .padding()
}
