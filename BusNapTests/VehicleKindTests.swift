//
//  VehicleKindTests.swift
//  BusNapTests
//
//  En el mapa eres lo que usas para viajar: camión, coche o una flecha a pie.
//

import Testing
@testable import BusNap

struct VehicleKindTests {

    @Test("Cada forma de viajar tiene su figura", arguments: [
        (TravelMode.transit, VehicleKind.bus),
        (TravelMode.automobile, VehicleKind.car),
        (TravelMode.walking, VehicleKind.walker),
    ])
    func kindForMode(mode: TravelMode, kind: VehicleKind) {
        #expect(VehicleKind(mode) == kind)
    }

    @Test("VoiceOver dice qué figura es")
    func accessibilityNames() {
        #expect(VehicleKind.bus.accessibilityName == "Tu autobús")
        #expect(VehicleKind.car.accessibilityName == "Tu coche")
        #expect(VehicleKind.walker.accessibilityName == "Tu ubicación")
    }
}
