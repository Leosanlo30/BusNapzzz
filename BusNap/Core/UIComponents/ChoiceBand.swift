import SwiftUI

/// Opciones en una sola banda: se elige, no se avanza. Lo elegido va en azul
/// luna para que no se confunda con `PrimaryButton`.
extension View {
    func choiceBand() -> some View {
        padding(4)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Una opción de la banda. Con la banda mide al menos 56 pt.
    func choiceSegment(isSelected: Bool) -> some View {
        fontWeight(isSelected ? .semibold : .medium)
            .foregroundStyle(isSelected ? Color.onChoice : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.choice)
                }
            }
            .contentShape(Rectangle())
    }
}
