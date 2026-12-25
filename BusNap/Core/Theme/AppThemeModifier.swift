import SwiftUI

extension View {
    /// Tarjeta de contenido: un relleno sólido, sin material.
    func themeCard(cornerRadius: CGFloat = Radius.card) -> some View {
        background(Color.card,
                   in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Un icono dentro de un círculo o cuadro de tamaño fijo: crece con la letra
    /// del sistema solo hasta donde cabe.
    func fixedGlyph() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
