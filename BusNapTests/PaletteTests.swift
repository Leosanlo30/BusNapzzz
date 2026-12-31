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
    @Test("Los textos se leen en claro y en oscuro", arguments: [\Tone.dark, \Tone.light])
    func readable(_ side: KeyPath<Tone, Int> & Sendable) {
        #expect(Contrast.ratio(Tones.onAction[keyPath: side], Tones.action[keyPath: side]) >= 7)
        #expect(Contrast.ratio(Tones.onChoice[keyPath: side], Tones.choice[keyPath: side]) >= 4.5)
        for background in [Tones.ground, Tones.surface, Tones.card] {
            for text in [Tones.muted, Tones.choice, Tones.wake, Tones.safe, Tones.danger] {
                #expect(Contrast.ratio(text[keyPath: side], background[keyPath: side]) >= 4.5)
            }
        }
    }

    @Test("El icono blanco se ve sobre el color de cada lugar", arguments: TripColor.allCases)
    func placeIcons(_ color: TripColor) {
        #expect(Contrast.ratio(0xFFFFFF, color.hex) >= 3)
    }
}
