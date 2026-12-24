//
//  LoadingDriveTests.swift
//  BusNapTests
//
//  Pantalla de carga: cuándo sale y cómo llega el autobús a la parada.
//

import Testing
@testable import BusNap

@MainActor
struct LoadingDriveTests {

    @Test("Con un viaje en curso no sale")
    func skipsDuringTrip() {
        #expect(!LoadingDrive.shouldShow(isFirstTime: true, isTripActive: true))
    }

    @Test("Solo sale la primera vez; a diario se abre directo al mapa")
    func onlyFirstTime() {
        #expect(LoadingDrive.shouldShow(isFirstTime: true, isTripActive: false))
        #expect(!LoadingDrive.shouldShow(isFirstTime: false, isTripActive: false))
    }

    @Test("Las demos de captura no la muestran, salvo la suya")
    func demos() {
        #expect(!LoadingDrive.shouldShow(isFirstTime: true, isTripActive: false, demoMode: "home"))
        #expect(LoadingDrive.shouldShow(isFirstTime: false, isTripActive: false, demoMode: "loading"))
    }

    @Test("Siempre se detiene justo en una parada", arguments: [0.0, 5, 14, 23.9, 24.1, 29.9, 30, 44, 71.3])
    func stopsAtShelter(position: Double) {
        let stop = LoadingDrive.arrival(from: position)
        let end = (position + stop.distance) / LoadingDrive.period
        #expect(abs(end - end.rounded()) < 1e-9)
        #expect(stop.distance >= LoadingDrive.minimumBraking)
        #expect(stop.duration <= 2.4)
    }

    @Test("Frena sin salto de velocidad y sin pasarse")
    func brakesSmoothly() {
        for position in stride(from: 0.0, to: 30, by: 0.5) {
            let stop = LoadingDrive.arrival(from: position)
            // Pendiente inicial de la curva × distancia ÷ duración = velocidad que llevaba.
            #expect(abs(stop.firstControlY * 3 * stop.distance / stop.duration - LoadingDrive.speed) < 1e-9)
            #expect(stop.firstControlY <= 1)
        }
    }

    @Test("La barra avanza siempre, pero no se llena antes de tiempo")
    func progress() {
        #expect(LoadingDrive.progress(at: 0) == 0)
        #expect(LoadingDrive.progress(at: 1) < LoadingDrive.progress(at: 2))
        #expect(LoadingDrive.progress(at: LoadingDrive.timeout) < 0.85)
    }
}
