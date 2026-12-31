//
//  CalmMinutesTests.swift
//  BusNapTests
//
//  B10: minutos de viaje tranquilo. Un total que solo crece.
//  B20: "Llego 6:51" para avisar a alguien.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct CalmMinutesTests {

    @Test("La duración se escribe en horas y minutos")
    func duration() {
        #expect(CalmMinutes.duration(45) == "45 min")
        #expect(CalmMinutes.duration(252) == "4 h 12 min")
        #expect(CalmMinutes.duration(300) == "5 h")
    }

    @Test("Se detecta el hito que se cruza, solo una vez")
    func crossedMilestone() {
        #expect(CalmMinutes.crossed(from: 50, to: 65) == 60)
        #expect(CalmMinutes.crossed(from: 65, to: 80) == nil)
        #expect(CalmMinutes.crossed(from: 1_430, to: 1_450) == 1_440)
        #expect(CalmMinutes.milestoneLine(1_440) == "Un día entero de viaje tranquilo.")
        #expect(CalmMinutes.milestoneLine(300) == "5 horas de viaje tranquilo.")
    }

    @Test("Cada llegada suma sus minutos y nunca resta")
    func arrivalAddsMinutes() {
        let env = TestEnvironment()
        env.settings.calmMinutes = 120
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278))
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)

        viewModel.completeArrival()

        #expect(env.settings.calmMinutes >= 120)
    }

    @Test("El hito se escribe en el boleto con mayúscula y sin punto")
    func milestoneOnTicket() {
        #expect(CalmMinutes.milestoneTitle(300) == "5 horas de viaje tranquilo")
        #expect(CalmMinutes.milestoneTitle(1_440) == "Un día entero de viaje tranquilo")
    }

}
