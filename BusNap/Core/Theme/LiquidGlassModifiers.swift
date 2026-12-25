//
//  LiquidGlassModifiers.swift
//  BusNap
//
//  Vidrio nativo de iOS 26, solo para controles que flotan sobre el mapa.
//  El contenido usa listas del sistema o rellenos sólidos (`themeCard`).
//  En iOS 17–25 no existe `glassEffect`: se usa material translúcido.
//

import SwiftUI

// MARK: - Glass Surface

extension View {
    /// Solo para lo que flota: controles sobre el mapa y avisos que se van solos.
    /// `glassEffect` ya incluye borde, sombra y la versión opaca de "Reducir transparencia".
    @ViewBuilder
    func glassSurface(cornerRadius: CGFloat = Radius.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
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
