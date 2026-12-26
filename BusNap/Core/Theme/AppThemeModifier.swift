import SwiftUI

extension View {
    /// Una lista sobre el fondo de la app; sus filas llevan `listRowBackground(Color.surface)`.
    func onGround() -> some View {
        scrollContentBackground(.hidden).background(Color.ground)
    }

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
