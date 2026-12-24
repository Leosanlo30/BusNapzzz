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

/// Las propuestas de color. En DEBUG se elige con `-paleta cobalto`, `cielo` o `faros`.
nonisolated enum PaletteOption: String, CaseIterable, Sendable {
    /// Los colores de siempre.
    case actual
    /// El azul del ícono llena la hoja; la luna es el botón y los faros, la hora.
    case cobalto
    /// La hoja es el cielo a la hora que viajas: día, atardecer, noche o amanecer.
    case cielo
    /// Hoja limpia y un bloque del amarillo de los faros con la hora en que despiertas.
    case faros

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
    /// La hoja lleva color pleno en los dos temas: su texto siempre es claro.
    var isImmersive = false
    /// Degradado de la hoja, de arriba abajo.
    var sky: [Int]?
    /// Tinta sobre el bloque `sunrise` que envuelve la hora. `nil`: la hora va suelta.
    var wakeInk: Int?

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
        case .cobalto:
            PaletteValues(sheet: Tone(0x2C46D8, 0x2C46D8), card: Tone(0x2036B5, 0x2036B5), muted: Tone(0xD3DAFF, 0xD3DAFF),
                          action: Tone(0xFDF6E0, 0xFDF6E0), onAction: Tone(0x14104A, 0x14104A),
                          choice: Tone(0x9DB0FF, 0x9DB0FF), onChoice: Tone(0x100D3A, 0x100D3A),
                          link: Tone(0xDCE2FF, 0x2C46D8), wake: Tone(0xFFD071, 0xFFD071),
                          safe: Tone(0xA8F0C8, 0x1C7A4A), danger: Tone(0xFFD0C8, 0xB3261E),
                          night: 0x100D3A, nightMid: 0x2C46D8, moonlight: 0x9DB0FF,
                          sunrise: 0xFFC24D, sunriseDeep: 0xFFA63D, morning: 0xFFD98F, day: 0xFDF6E0,
                          moonCream: 0xFDF6E0, isImmersive: true)
        case .cielo:
            PaletteValues(sheet: Tone(SkyPhase.current.stops[1], SkyPhase.current.stops[1]), card: nil, muted: Tone(0xEEF1FF, 0xEEF1FF),
                          action: Tone(0xFFFFFF, 0xFFFFFF), onAction: Tone(0x14104A, 0x14104A),
                          choice: Tone(0xFFFFFF, 0xFFFFFF), onChoice: Tone(0x14104A, 0x14104A),
                          link: Tone(0xDCE6FF, 0x1F4FA8), wake: Tone(0xFFE3A3, 0xFFE3A3),
                          safe: Tone(0xD9FBE6, 0x1C7A4A), danger: Tone(0xFFE4DE, 0xB3261E),
                          night: 0x0C1036, nightMid: 0x1D3A8F, moonlight: 0xB9CBFF,
                          sunrise: 0xFFC46B, sunriseDeep: 0xFF9F5A, morning: 0xFFD89D, day: 0xFFF6E8,
                          moonCream: 0xFFFFFF, isImmersive: true, sky: SkyPhase.current.stops)
        case .faros:
            PaletteValues(sheet: Tone(0x111018, 0xFFFFFF), card: Tone(0x23212F, 0xEEEFF6), muted: Tone(0xB4B3C4, 0x555568),
                          action: Tone(0x4562F2, 0x2C46D8), onAction: Tone(0xFFFFFF, 0xFFFFFF),
                          choice: Tone(0xF1F0FA, 0x14104A), onChoice: Tone(0x14104A, 0xFFFFFF),
                          link: Tone(0xA9B8FF, 0x2C46D8), wake: Tone(0xFFC24D, 0x8A4B00),
                          safe: Tone(0x7FD3A8, 0x1C7A4A), danger: Tone(0xFF8A7A, 0xB3261E),
                          night: 0x0D0B24, nightMid: 0x1C1A3E, moonlight: 0xA9B8FF,
                          sunrise: 0xFFC24D, sunriseDeep: 0xFFB02E, morning: 0xFFD98F, day: 0xFDF6E0,
                          moonCream: 0xFDF6E0, wakeInk: 0x14104A)
        }
    }
}

/// El cielo según la hora. Todas sus luces dejan leer texto blanco encima.
nonisolated enum SkyPhase: String, CaseIterable, Sendable {
    case amanecer, dia, atardecer, noche

    static let current: SkyPhase = {
        #if DEBUG
        if let forced = UserDefaults.standard.string(forKey: "cielo").flatMap(SkyPhase.init) { return forced }
        #endif
        return at(hour: Calendar.current.component(.hour, from: .now))
    }()

    static func at(hour: Int) -> SkyPhase {
        switch hour {
        case 5..<8: .amanecer
        case 8..<17: .dia
        case 17..<20: .atardecer
        default: .noche
        }
    }

    /// De arriba abajo.
    var stops: [Int] {
        switch self {
        case .amanecer: [0x1F4C86, 0x3E5A86, 0x8C5032]
        case .dia: [0x0A5CA8, 0x0B63A8, 0x0A6B91]
        case .atardecer: [0x1B2C66, 0x3F3A66, 0x9E4524]
        case .noche: [0x0A0F33, 0x14226B, 0x23409E]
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
    static let card = palette.sky != nil ? Color.black.opacity(0.2) : palette.card?.color ?? Color(uiColor: .secondarySystemFill)
    /// Riel de la tira del viaje.
    static let track = palette.isImmersive ? Color.white.opacity(0.35) : Color(uiColor: .systemGray3)

    /// Ruta y autobús. Nombre heredado: antes era el ámbar del atardecer.
    static let dusk = moonlight
    /// Contorno y noche del mapa Caricatura.
    static let ink = Color(red: 0.13, green: 0.10, blue: 0.28)
    static let cartoonRed = Color(red: 0.96, green: 0.33, blue: 0.30)
}
