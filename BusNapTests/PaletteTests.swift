//
//  PaletteTests.swift
//  BusNapTests
//
//  Toda paleta se tiene que poder leer: texto ≥ 4.5:1 y lo elegido ≥ 3:1.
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

    @Test("Los textos de cada paleta se leen en claro y en oscuro", arguments: PaletteOption.allCases)
    func readable(_ option: PaletteOption) {
        let p = PaletteValues.values(for: option)
        let sheet = p.sheet ?? Tone(0x1C1C1E, 0xFFFFFF)
        // En las hojas de color pleno el lado claro solo pinta los controles sobre el mapa claro.
        for side in p.isImmersive ? [\Tone.dark] : [\Tone.dark, \Tone.light] {
            #expect(Self.contrast(p.onAction[keyPath: side], p.action[keyPath: side]) >= 4.5)
            #expect(Self.contrast(p.onChoice[keyPath: side], p.choice[keyPath: side]) >= 4.5)
            for text in [p.link, p.wake, p.safe, p.danger, p.muted] {
                #expect(Self.contrast(text[keyPath: side], sheet[keyPath: side]) >= 4.5)
            }
            if let card = p.card {
                #expect(Self.contrast(p.muted[keyPath: side], card[keyPath: side]) >= 4.5)
                #expect(Self.contrast(p.choice[keyPath: side], card[keyPath: side]) >= 3)
            }
        }
        for sky in [p.sunrise, p.sunriseDeep, p.morning, p.day, p.moonCream] {
            #expect(Self.contrast(p.night, sky) >= 7)
        }
        #expect(Self.contrast(p.moonlight, p.night) >= 7)
        if let ink = p.wakeInk { #expect(Self.contrast(ink, p.sunrise) >= 7) }
    }

    @Test("El cielo deja leer a cualquier hora", arguments: SkyPhase.allCases)
    func skyIsReadable(_ phase: SkyPhase) {
        let p = PaletteValues.values(for: .cielo)
        for stop in phase.stops {
            for text in [0xFFFFFF, p.muted.dark, p.wake.dark, p.safe.dark, p.danger.dark] {
                #expect(Self.contrast(text, stop) >= 4.5)
            }
        }
    }

    @Test("Cada hora tiene su cielo", arguments: [(4, SkyPhase.noche), (6, .amanecer), (12, .dia), (18, .atardecer), (20, .noche)])
    func skyByHour(_ hour: Int, _ phase: SkyPhase) {
        #expect(SkyPhase.at(hour: hour) == phase)
    }
}

struct WakeTimeSummaryTests {
    private let noon = Date(timeIntervalSince1970: 1_766_600_880) // 18:28 UTC
    private let utc = TimeZone(identifier: "UTC")!

    @Test("La hora se separa de a.m./p.m.")
    func twelveHours() {
        let parts = WakeTimeSummary.split(noon, locale: Locale(identifier: "es_MX"), timeZone: utc)
        #expect(parts.value == "6:28")
        #expect(parts.unit == "p.m.")
    }

    @Test("Con reloj de 24 horas no sobra nada")
    func twentyFourHours() {
        let parts = WakeTimeSummary.split(noon, locale: Locale(identifier: "es_ES"), timeZone: utc)
        #expect(parts.value == "18:28")
        #expect(parts.unit.isEmpty)
    }
}
