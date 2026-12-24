//
//  Palette.swift
//  BusNap
//
//  Cada color tiene un solo trabajo:
//  - night / sheet / card: el fondo. Descanso.
//  - moonlight: la ruta y el vehículo. Calma, guía.
//  - wake / sunrise: despertar. Solo la hora de la alarma y la alarma.
//  - safe: "todo bien, te sigo". Solo estados correctos.
//  - danger: algo se perdió o se borra.
//  - action: el único botón que avanza. choice: lo elegido en una banda.
//
//  Los valores viven en `PaletteValues`, una propuesta por paleta.
//

import SwiftUI

/// Las propuestas de color. En DEBUG se elige con `-paleta luna`, `henequen` o `farol`.
nonisolated enum PaletteOption: String, CaseIterable, Sendable {
    /// Los colores de siempre.
    case actual
    /// La noche del ícono: la luna en el parabrisas, con fondos teñidos de azul.
    case luna
    /// El verde de la penca y el color crudo del sosquil, la fibra de las haciendas.
    case henequen
    /// Paseo de Montejo de noche: piedra, y una sola luz de farol. Solo la alarma tiene color.
    case farol

    static let current: PaletteOption = {
        #if DEBUG
        UserDefaults.standard.string(forKey: "paleta").flatMap(PaletteOption.init) ?? .actual
        #else
        .actual
        #endif
    }()
}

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

nonisolated struct PaletteValues: Sendable {
    /// Hoja y tarjetas. `nil`: los grises del sistema.
    var sheet: Tone?
    var card: Tone?
    /// Texto de apoyo: ≥ 4.5:1 sobre la hoja y las tarjetas (el gris del sistema no llega en claro).
    var muted: Tone
    var action: Tone
    var onAction: Tone
    var choice: Tone
    var onChoice: Tone
    /// Enlaces y acentos sobre la hoja.
    var link: Tone
    /// La hora en que despiertas, sobre la hoja.
    var wake: Tone
    var safe: Tone
    var danger: Tone

    // El viaje y la alarma no cambian con el tema.
    var night: Int
    var nightMid: Int
    var moonlight: Int
    var sunrise: Int
    var sunriseDeep: Int
    var morning: Int
    var day: Int
    var moonCream: Int

    static let current = values(for: .current)

    static func values(for option: PaletteOption) -> PaletteValues {
        switch option {
        case .actual:
            PaletteValues(sheet: nil, card: nil, muted: Tone(0xAEAEB2, 0x5B5B62),
                          action: Tone(0xFDF6E0, 0x0B1530), onAction: Tone(0x0B1530, 0xFDF6E0),
                          choice: Tone(0x9CC2FF, 0x2456C7), onChoice: Tone(0x0B1530, 0xFFFFFF),
                          link: Tone(0x9CC2FF, 0x2456C7), wake: Tone(0xFFC46B, 0x8A4B00),
                          safe: Tone(0x3DD68C, 0x1C7A4A), danger: Tone(0xFF8A7A, 0xB3261E),
                          night: 0x0B1530, nightMid: 0x122652, moonlight: 0x9CC2FF,
                          sunrise: 0xFFC46B, sunriseDeep: 0xFF9F5A, morning: 0xFFD89D, day: 0xFFF6E8,
                          moonCream: 0xFDF6E0)
        case .luna:
            PaletteValues(sheet: Tone(0x0E1628, 0xF6F7FB), card: Tone(0x1A2540, 0xE6EAF4), muted: Tone(0xA7B0C6, 0x525C75),
                          action: Tone(0xFDF6E0, 0x0B1530), onAction: Tone(0x0B1530, 0xFDF6E0),
                          choice: Tone(0x5074B8, 0x2456C7), onChoice: Tone(0xFFFFFF, 0xFFFFFF),
                          link: Tone(0x9CC2FF, 0x2456C7), wake: Tone(0xFFC46B, 0x8A4B00),
                          safe: Tone(0x7FD3A8, 0x1C7A4A), danger: Tone(0xFF8A7A, 0xB3261E),
                          night: 0x0B1530, nightMid: 0x122652, moonlight: 0x9CC2FF,
                          sunrise: 0xFFC46B, sunriseDeep: 0xFF9F5A, morning: 0xFFD89D, day: 0xFFF6E8,
                          moonCream: 0xFDF6E0)
        case .henequen:
            PaletteValues(sheet: Tone(0x0E1A16, 0xF5F7F2), card: Tone(0x1B2B25, 0xE4EAE1), muted: Tone(0xA3B5AB, 0x4E5F56),
                          action: Tone(0xEADFBD, 0x173D2F), onAction: Tone(0x10201A, 0xF6F1DC),
                          choice: Tone(0x437F64, 0x2C6B51), onChoice: Tone(0xFFFFFF, 0xFFFFFF),
                          link: Tone(0x9BCDB0, 0x1F6148), wake: Tone(0xF4B942, 0x825200),
                          safe: Tone(0x9BCDB0, 0x1F6148), danger: Tone(0xFF9582, 0xAE2A1C),
                          night: 0x0A1712, nightMid: 0x143328, moonlight: 0xA9D8BC,
                          sunrise: 0xF7C65B, sunriseDeep: 0xEFA63A, morning: 0xFBDD94, day: 0xFBF6E3,
                          moonCream: 0xEADFBD)
        case .farol:
            PaletteValues(sheet: Tone(0x151412, 0xF7F6F3), card: Tone(0x262421, 0xE9E7E1), muted: Tone(0xB5AFA3, 0x5F5A50),
                          action: Tone(0xF3EFE6, 0x1B1916), onAction: Tone(0x171512, 0xF7F6F3),
                          choice: Tone(0x746D61, 0x57524A), onChoice: Tone(0xFFFFFF, 0xFFFFFF),
                          link: Tone(0xE9E3D6, 0x3A362F), wake: Tone(0xFFB454, 0x8F4A00),
                          safe: Tone(0xE9E3D6, 0x3A362F), danger: Tone(0xFF8F7D, 0xB3261E),
                          night: 0x0F0E0C, nightMid: 0x24211C, moonlight: 0xEDE6D6,
                          sunrise: 0xFFBF69, sunriseDeep: 0xF79A4B, morning: 0xFFD9A0, day: 0xFFF4E4,
                          moonCream: 0xF3EFE6)
        }
    }
}

nonisolated extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

nonisolated extension Color {
    private static var palette: PaletteValues { .current }
    private static func fixed(_ hex: Int) -> Color { Color(uiColor: UIColor(hex: hex)) }

    /// Fondo del viaje y texto sobre la alarma.
    static let night = fixed(palette.night)
    /// La parte alta de la noche, un poco más clara.
    static let nightMid = fixed(palette.nightMid)
    /// Ruta, vehículo y acentos sobre la noche.
    static let moonlight = fixed(palette.moonlight)
    /// GPS correcto, alarma lista, llegada.
    static let safe = palette.safe.color
    /// Algo se perdió, falta un permiso o se borra.
    static let danger = palette.danger.color
    /// La hora en que despiertas: es lo único ámbar fuera de la alarma.
    static let wake = palette.wake.color
    /// Amanecer: la alarma, de arriba abajo.
    static let sunrise = fixed(palette.sunrise)
    static let sunriseDeep = fixed(palette.sunriseDeep)
    /// Luz de la mañana: el paso del amanecer al día al llegar.
    static let morning = fixed(palette.morning)
    /// Día: el cielo de "Llegaste". Solo después de deslizar.
    static let day = fixed(palette.day)
    /// La luna del ícono: el botón que avanza y la perilla que apaga.
    static let moonCream = fixed(palette.moonCream)

    static let action = palette.action.color
    static let onAction = palette.onAction.color
    static let choice = palette.choice.color
    static let onChoice = palette.onChoice.color
    static let link = palette.link.color
    /// Texto e iconos de apoyo.
    static let muted = palette.muted.color

    /// Fondo de la hoja y de lo que va encima de ella.
    static let sheet = palette.sheet?.color ?? Color(uiColor: .systemBackground)
    static let card = palette.card?.color ?? Color(uiColor: .secondarySystemFill)

    /// Ruta y autobús. Nombre heredado: antes era el ámbar del atardecer.
    static let dusk = moonlight
    /// Contorno y noche del mapa Caricatura.
    static let ink = Color(red: 0.13, green: 0.10, blue: 0.28)
    static let cartoonRed = Color(red: 0.96, green: 0.33, blue: 0.30)
}
