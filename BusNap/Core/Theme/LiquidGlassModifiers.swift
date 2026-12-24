//
//  LiquidGlassModifiers.swift
//  BusNap
//
//  Vidrio nativo de iOS 26, solo para controles que flotan sobre el mapa.
//  El contenido de la hoja usa rellenos sólidos (`themeCard`).
//  En iOS 17–25 no existe `glassEffect`: se usa material translúcido.
//

import SwiftUI

// MARK: - Glass Surface

/// Superficie flotante. `glassEffect` ya incluye borde, sombra y la versión
/// opaca de "Reducir transparencia". Claro y Oscuro usan un color sólido.
private struct GlassSurfaceModifier: ViewModifier {
    @Environment(ThemeManager.self) private var theme
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch theme.mode {
        case .liquidGlass:
            if #available(iOS 26.0, *) {
                content.glassEffect(.regular, in: shape)
            } else {
                content.background(.regularMaterial, in: shape)
            }
        case .light, .dark:
            content.background(PaletteValues.current.sheet == nil || PaletteValues.current.isImmersive ? Color(UIColor.secondarySystemBackground) : .sheet, in: shape)
        }
    }
}

extension View {
    /// Solo para controles sobre el mapa, nunca dentro de la hoja.
    func glassSurface(cornerRadius: CGFloat = Radius.card) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Vidrio oscuro para los controles del viaje, sobre la noche.
    /// En iOS 17–25, material oscuro con el mismo tinte.
    @ViewBuilder
    func nightGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            let glass = Glass.regular.tint(.black.opacity(0.5))
            glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color.black.opacity(0.35)))
                    .environment(\.colorScheme, .dark)
            }
        }
    }

    /// Relleno tenue para opciones no seleccionadas.
    func innerClearContainer(cornerRadius: CGFloat = 12) -> some View {
        background(Color(UIColor.tertiarySystemFill),
                   in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: - Shared Motion Constants

extension Animation {
    /// The signature BusNap spring — fluid, Apple-native feel.
    static var busnapSpring: Animation {
        .spring(response: 0.4, dampingFraction: 0.75)
    }

    /// Slightly snappier variant for small state changes (filters, chips).
    static var busnapSnap: Animation {
        .spring(response: 0.3, dampingFraction: 0.8)
    }
}
