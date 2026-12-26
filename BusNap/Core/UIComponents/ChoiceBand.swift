import SwiftUI

/// Opciones en una sola banda: se elige, no se avanza. Lo elegido va en
/// turquesa para que no se confunda con `PrimaryButton`.
extension View {
    func choiceBand() -> some View {
        padding(Space.xs)
            .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    /// Una opción de la banda. Con la banda mide al menos 56 pt.
    func choiceSegment(isSelected: Bool) -> some View {
        fontWeight(isSelected ? .semibold : .medium)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isSelected ? Look.isNew ? Color.primary : Color.onChoice : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                if isSelected {
                    let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    if Look.isNew {
                        // El borde dice cuál es; el relleno fuerte queda para "Iniciar viaje".
                        shape.fill(Color.ground).strokeBorder(Color.choice, lineWidth: 2)
                    } else {
                        shape.fill(Color.choice)
                    }
                }
            }
            .contentShape(Rectangle())
    }
}
