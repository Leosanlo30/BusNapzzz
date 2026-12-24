import SwiftUI

extension View {
    /// Tarjeta de contenido dentro de la hoja: un relleno sólido, sin material.
    /// La hoja ya es la única capa de vidrio; apilar otra cuesta un desenfoque
    /// más por tarjeta y resta legibilidad.
    func themeCard(cornerRadius: CGFloat = Radius.card) -> some View {
        background(Color.card,
                   in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Un icono dentro de un círculo o cuadro de tamaño fijo: crece con la letra
    /// del sistema solo hasta donde cabe.
    func fixedGlyph() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// Botón circular de 44 pt para usar dentro de la hoja.
    func sheetCircleControl() -> some View {
        fixedGlyph()
            .frame(width: 44, height: 44)
            .background(Color.card, in: Circle())
            .symbolRenderingMode(.hierarchical)
    }
}
