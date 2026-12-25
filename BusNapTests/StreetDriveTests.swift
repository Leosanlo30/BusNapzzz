//
//  StreetDriveTests.swift
//  BusNapTests
//
//  Cómo llega el autobús del amanecer a la parada.
//

import Testing
@testable import BusNap

@MainActor
struct StreetDriveTests {

    @Test("Siempre se detiene justo en una parada", arguments: [0.0, 5, 14, 23.9, 24.1, 29.9, 30, 44, 71.3])
    func stopsAtShelter(position: Double) {
        let stop = StreetDrive.arrival(from: position)
        let end = (position + stop.distance) / StreetDrive.period
        #expect(abs(end - end.rounded()) < 1e-9)
        #expect(stop.distance >= StreetDrive.minimumBraking)
        #expect(stop.duration <= 2.4)
    }

    @Test("Frena sin salto de velocidad y sin pasarse")
    func brakesSmoothly() {
        for position in stride(from: 0.0, to: 30, by: 0.5) {
            let stop = StreetDrive.arrival(from: position)
            // Pendiente inicial de la curva × distancia ÷ duración = velocidad que llevaba.
            #expect(abs(stop.firstControlY * 3 * stop.distance / stop.duration - StreetDrive.speed) < 1e-9)
            #expect(stop.firstControlY <= 1)
        }
    }
}
