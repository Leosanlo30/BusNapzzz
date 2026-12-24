import SwiftUI

extension View {
    /// Tarjeta de contenido dentro de la hoja: un relleno sólido, sin material.
    /// La hoja ya es la única capa de vidrio; apilar otra cuesta un desenfoque
    /// más por tarjeta y resta legibilidad.
    func themeCard(cornerRadius: CGFloat = Radius.card) -> some View {
        background(Color.card,
                   in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Botón circular de 44 pt para usar dentro de la hoja.
    func sheetCircleControl() -> some View {
        frame(width: 44, height: 44)
            .background(Color.card, in: Circle())
            .symbolRenderingMode(.hierarchical)
    }
}
