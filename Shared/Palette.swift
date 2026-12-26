//
//  Palette.swift
//  BusNap
//
//  Cada color tiene un solo trabajo:
//  - agua (link, choice, safe, moonlight): lo que se toca, tu camino y "te sigo".
//  - sol (action, wake, sunrise): tu alarma. Ponerla, su hora y cuando suena.
//  - cenote (night, card): el fondo del descanso.
//  - danger: algo falla, se borra o se termina.
//  Los números de ruta llevan el color oficial de la ATY; por eso no hay más colores.
//  Ver `Documentation/Design/GUIA_DE_DISENO.md`.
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

/// Prueba de paletas: `-paleta 1`, `2` o `3`. Sin nada, la de hoy.
nonisolated enum Look {
    static let current = UserDefaults.standard.integer(forKey: "paleta")
    static var isNew: Bool { current > 0 }
    static func pick(_ today: Color, _ soft: Tone, _ whole: Tone) -> Color {
        current == 0 ? today : current == 1 ? soft.color : whole.color
    }
}

/// Los colores que cambian con el tema. Las pruebas miden su contraste.
nonisolated enum Tones {
    /// Texto de apoyo (el gris del sistema no llega a 4.5:1 en claro).
    static let muted = Look.isNew ? Tone(0xA4BDC0, 0x435C5F) : Tone(0xAEAEB2, 0x5B5B62)
    static let action = Tone(0xFFC233, 0xFFC233)
    static let onAction = Tone(0x06191D, 0x06191D)
    static let choice = Tone(0x5FD4CF, 0x0A6B6E)
    static let onChoice = Tone(0x06191D, 0xFFFFFF)
    static let wake = Tone(0xFFC233, 0x8A5200)
    static let safe = choice
    static let danger = Tone(0xFF8F7D, 0xB3261E)
}

nonisolated extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

nonisolated extension Color {
    private static func fixed(_ hex: Int) -> Color { Color(uiColor: UIColor(hex: hex)) }

    // MARK: Cenote

    /// Fondo del viaje y texto sobre el sol.
    static let night = fixed(0x06191D)
    /// La parte alta de la noche, un poco más clara.
    static let nightMid = fixed(0x0D2F35)

    // MARK: Agua

    /// Fondo del logo, el mismo del ícono.
    static let brand = fixed(0x0E8A8C)
    /// Ruta, vehículo y acentos sobre la noche.
    static let moonlight = fixed(0x5FD4CF)
    /// La ruta que BusNap va aprendiendo, sobre la noche.
    static let learned = fixed(0x8FCB74)
    static let link = Tones.choice.color
    static let choice = Tones.choice.color
    static let onChoice = Tones.onChoice.color
    /// GPS correcto, permiso dado, llegada.
    static let safe = Tones.safe.color

    // MARK: Sol

    /// El único botón que avanza: pone la alarma.
    static let action = Tones.action.color
    static let onAction = Tones.onAction.color
    /// La hora en que despiertas, escrita.
    static let wake = Tones.wake.color
    /// Amanecer: la alarma, de arriba abajo.
    static let sunrise = fixed(0xFFC233)
    static let sunriseDeep = fixed(0xFF8F3D)
    /// Luz de la mañana: el paso del amanecer al día al llegar.
    static let morning = fixed(0xFFDD9A)
    /// Día: el cielo de "Llegaste". Solo después de deslizar.
    static let day = fixed(0xFFF7E6)
    /// La campana sobre el amanecer y la perilla que apaga.
    static let moonCream = fixed(0xFFF6DF)

    // MARK: Lo demás

    /// Algo se perdió, falta un permiso o se borra.
    static let danger = Tones.danger.color
    /// Texto e iconos de apoyo.
    static let muted = Tones.muted.color
    /// Relleno de lo que va encima del fondo del sistema.
    static let card = Look.pick(Color(uiColor: .secondarySystemFill), Tone(0x22393B, 0xE1E9E9), Tone(0x1A3A3D, 0xE6EFEC))
    /// Fondo de Inicio, Preparar y Ajustes: la noche del viaje, o la mañana de la llegada.
    static let ground = Look.pick(Color(uiColor: .systemGroupedBackground), Tone(0x000000, 0xF1F5F5), Tone(0x031B20, 0xFCF7EB))
    /// Las tarjetas y filas.
    static let surface = Look.pick(Color(uiColor: .secondarySystemGroupedBackground), Tone(0x122426, 0xFFFFFF), Tone(0x0B292E, 0xFEFDF8))
    /// Lo elegido en una banda.
    static let selected = Look.isNew ? Tone(0x0A6B6E, 0xAEE4E0).color : choice
    static let onSelected = Look.isNew ? Tone(0xE6FBFA, 0x004749).color : onChoice
    /// Contorno y noche del mapa Caricatura.
    static let ink = Color(red: 0.13, green: 0.10, blue: 0.28)
    static let cartoonRed = Color(red: 0.96, green: 0.33, blue: 0.30)
}
