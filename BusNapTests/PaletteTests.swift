//
//  PaletteTests.swift
//  BusNapTests
//
//  Los colores se tienen que poder leer: texto ≥ 4.5:1; íconos y bordes ≥ 3:1.
//

import Foundation
import Testing
@testable import BusNap

struct PaletteTests {
    private static func luminance(_ hex: Int) -> Double {
        let channels = [hex >> 16 & 0xFF, hex >> 8 & 0xFF, hex & 0xFF].map { value -> Double in
            let c = Double(value) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    private static func contrast(_ a: Int, _ b: Int) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test("Los textos se leen en claro y en oscuro", arguments: [\Tone.dark, \Tone.light])
    func readable(_ side: KeyPath<Tone, Int> & Sendable) {
        #expect(Self.contrast(Tones.onAction[keyPath: side], Tones.action[keyPath: side]) >= 7)
        #expect(Self.contrast(Tones.onChoice[keyPath: side], Tones.choice[keyPath: side]) >= 4.5)
        for background in [Tones.ground, Tones.surface, Tones.card] {
            for text in [Tones.muted, Tones.choice, Tones.wake, Tones.safe, Tones.danger] {
                #expect(Self.contrast(text[keyPath: side], background[keyPath: side]) >= 4.5)
            }
        }
    }

    @Test("El icono blanco se ve sobre el color de cada lugar", arguments: TripColor.allCases)
    func placeIcons(_ color: TripColor) {
        #expect(Self.contrast(0xFFFFFF, color.hex) >= 3)
    }
}
