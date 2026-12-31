//
//  RouteTones.swift
//  BusNap
//
//  La tarjeta del viaje va en el color de tu ruta. Muchos colores oficiales no
//  se leen con letra blanca encima: se guarda el matiz y se fija la claridad.
//  Una ruta clara (amarilla, lila) conserva su color, con letra oscura.
//

import SwiftUI

nonisolated struct RouteTones: Equatable, Sendable {
    /// El bloque de abajo, de izquierda a derecha, y su letra.
    let blockStart: Int
    let blockEnd: Int
    let onBlock: Int
    /// El número de la ruta.
    let badge: Int
    let onBadge: Int
    /// El camino recorrido.
    let line: Tone

    private static let night = 0x06191D
    /// Sin ruta: agua, el color de tu camino.
    private static let water = 0x0E8A8C

    init(_ route: RouteTag?) {
        let color = route.flatMap { Self.value($0.color) } ?? Self.water
        let hue = OKLCH(color)
        let isLight = route.flatMap { Self.value($0.textColor) } == 0 && hue.lightness > 0.75
        if isLight {
            blockStart = color
            blockEnd = hue.hex(lightness: hue.lightness - 0.05)
            onBlock = Self.night
            badge = Self.night
            onBadge = color
        } else {
            blockStart = hue.hex(lightness: 0.46, maxChroma: 0.17)
            blockEnd = hue.hex(lightness: 0.33, maxChroma: 0.12)
            onBlock = 0xFFFFFF
            badge = 0xFFFFFF
            onBadge = blockEnd
        }
        line = Tone(isLight ? hue.hex(lightness: hue.lightness - 0.06) : hue.hex(lightness: 0.66, maxChroma: 0.17),
                    hue.hex(lightness: 0.6, maxChroma: 0.17))
    }

    private static func value(_ hex: String) -> Int? {
        Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), radix: 16)
    }
}

/// Claridad, color y matiz como los ve el ojo: con la misma claridad, un verde y
/// un rojo se leen igual. Las constantes son las de Björn Ottosson (Oklab).
private nonisolated struct OKLCH {
    let lightness: Double
    let chroma: Double
    let hue: Double

    init(_ hex: Int) {
        func linear(_ shift: Int) -> Double {
            let v = Double(hex >> shift & 0xFF) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let r = linear(16), g = linear(8), b = linear(0)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let c = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        chroma = hypot(a, c)
        hue = atan2(c, a)
    }

    /// El mismo matiz con otra claridad. Si la pantalla no llega a ese color, se apaga
    /// poco a poco en vez de cambiar de matiz.
    func hex(lightness: Double, maxChroma: Double = .infinity) -> Int {
        var chroma = min(chroma, maxChroma)
        while true {
            let a = chroma * cos(hue), c = chroma * sin(hue)
            let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * c, 3)
            let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * c, 3)
            let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * c, 3)
            let rgb = [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                       -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                       -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s]
            if chroma < 0.002 || rgb.allSatisfy({ (-0.0005...1.0005).contains($0) }) {
                return rgb.reduce(0) { $0 << 8 | Self.byte($1) }
            }
            chroma -= 0.002
        }
    }

    private static func byte(_ value: Double) -> Int {
        let v = min(max(value, 0), 1)
        return Int((255 * (v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055)).rounded())
    }
}
