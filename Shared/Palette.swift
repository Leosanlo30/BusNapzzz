//
//  Palette.swift
//  BusNap
//
//  Cada color tiene un solo trabajo:
//  - night / card: el fondo. Descanso.
//  - moonlight: la ruta y el vehículo. Calma, guía.
//  - wake / sunrise: despertar. Solo la hora de la alarma y la alarma.
//  - safe: "todo bien, te sigo". Solo estados correctos.
//  - danger: algo se perdió o se borra.
//  - action: el único botón que avanza. choice: lo elegido en una banda.
//

import SwiftUI

/// Un color para fondo oscuro y otro para fondo claro.
nonisolated struct Tone: Sendable {
    let dark: Int
    let light: Int

    init(_ dark: Int, _ light: Int) {
        self.dark = dark
        self.light = light
    }

    var color: Color {
        let dark = dark, light = light
        // SwiftUI puede pedir el color fuera del hilo principal: por eso `@Sendable`.
        return Color(uiColor: UIColor { @Sendable traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// Los colores que cambian con el tema. Las pruebas miden su contraste.
nonisolated enum Tones {
    /// Texto de apoyo (el gris del sistema no llega a 4.5:1 en claro).
    static let muted = Tone(0xAEAEB2, 0x5B5B62)
    static let action = Tone(0xFDF6E0, 0x0B1530)
    static let onAction = Tone(0x0B1530, 0xFDF6E0)
    static let choice = Tone(0x9CC2FF, 0x2456C7)
    static let onChoice = Tone(0x0B1530, 0xFFFFFF)
    static let wake = Tone(0xFFC46B, 0x8A4B00)
    static let safe = Tone(0x3DD68C, 0x1C7A4A)
    static let danger = Tone(0xFF8A7A, 0xB3261E)
}

nonisolated extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

nonisolated extension Color {
    private static func fixed(_ hex: Int) -> Color { Color(uiColor: UIColor(hex: hex)) }

    /// Fondo del viaje y texto sobre la alarma.
    static let night = fixed(0x0B1530)
    /// La parte alta de la noche, un poco más clara.
    static let nightMid = fixed(0x122652)
    /// Ruta, vehículo y acentos sobre la noche.
    static let moonlight = fixed(0x9CC2FF)
    /// GPS correcto, alarma lista, llegada.
    static let safe = Tones.safe.color
    /// Algo se perdió, falta un permiso o se borra.
    static let danger = Tones.danger.color
    /// La hora en que despiertas: es lo único ámbar fuera de la alarma.
    static let wake = Tones.wake.color
    /// Amanecer: la alarma, de arriba abajo.
    static let sunrise = fixed(0xFFC46B)
    static let sunriseDeep = fixed(0xFF9F5A)
    /// Luz de la mañana: el paso del amanecer al día al llegar.
    static let morning = fixed(0xFFD89D)
    /// Día: el cielo de "Llegaste". Solo después de deslizar.
    static let day = fixed(0xFFF6E8)
    /// La luna del ícono: el botón que avanza y la perilla que apaga.
    static let moonCream = fixed(0xFDF6E0)

    static let action = Tones.action.color
    static let onAction = Tones.onAction.color
    static let choice = Tones.choice.color
    static let onChoice = Tones.onChoice.color
    static let link = Tones.choice.color
    /// Texto e iconos de apoyo.
    static let muted = Tones.muted.color

    /// Relleno de lo que va encima de la hoja; la hoja es vidrio o el fondo del sistema.
    static let card = Color(uiColor: .secondarySystemFill)

    /// Ruta y autobús. Nombre heredado: antes era el ámbar del atardecer.
    static let dusk = moonlight
    /// Contorno y noche del mapa Caricatura.
    static let ink = Color(red: 0.13, green: 0.10, blue: 0.28)
    static let cartoonRed = Color(red: 0.96, green: 0.33, blue: 0.30)
}
