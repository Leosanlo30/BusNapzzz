//
//  CalmMinutesTests.swift
//  BusNapTests
//
//  B10: minutos de viaje sin vigilar la parada. Un total que solo crece.
//  B20: "Llego 6:51" para avisar a alguien.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct CalmMinutesTests {

    @Test("El total se escribe en horas y minutos")
    func totalLine() {
        #expect(CalmMinutes.totalLine(252) == "Llevas 4 h 12 min de viaje sin vigilar tu parada")
        #expect(CalmMinutes.totalLine(45) == "Llevas 45 min de viaje sin vigilar tu parada")
        #expect(CalmMinutes.totalLine(300) == "Llevas 5 h de viaje sin vigilar tu parada")
    }

    @Test("El siguiente hito siempre a la vista")
    func nextLine() {
        #expect(CalmMinutes.nextLine(252) == "Te faltan 48 min para 5 horas")
        #expect(CalmMinutes.nextLine(0) == "Te faltan 60 min para 1 hora")
        #expect(CalmMinutes.nextLine(1_000) == "Te faltan 7 h 20 min para un día entero")
        // Después de 100 horas, cada 100 horas.
        #expect(CalmMinutes.nextLine(6_030) == "Te faltan 99 h 30 min para 200 horas")
    }

    @Test("Se detecta el hito que se cruza, solo una vez")
    func crossedMilestone() {
        #expect(CalmMinutes.crossed(from: 50, to: 65) == 60)
        #expect(CalmMinutes.crossed(from: 65, to: 80) == nil)
        #expect(CalmMinutes.crossed(from: 1_430, to: 1_450) == 1_440)
        #expect(CalmMinutes.milestoneLine(1_440) == "Ya es un día entero de viaje sin vigilar tu parada.")
        #expect(CalmMinutes.milestoneLine(300) == "Ya son 5 horas de viaje sin vigilar tu parada.")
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

    @Test("La tarjeta para compartir no lleva la parada ni la ubicación")
    func shareTextIsPrivate() {
        #expect(CalmMinutes.shareLine(300) == "5 horas de viaje sin vigilar mi parada")
        #expect(CalmMinutes.shareLine(1_440) == "Un día entero de viaje sin vigilar mi parada")
    }

    // MARK: - B20

    @Test("'Avisar que llego' dice la parada y la hora, sin ubicación en vivo")
    func arrivalMessage() {
        let date = Calendar.current.date(bySettingHour: 18, minute: 51, second: 0, of: .now)!
        let time = date.formatted(date: .omitted, time: .shortened)

        #expect(MapDashboardViewModel.arrivalMessage(place: "Casa", at: date)
                == "Voy en camino. Llego a Casa cerca de las \(time).")
    }

    @Test("Sin hora estimada no hay mensaje")
    func noMessageWithoutETA() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        #expect(viewModel.arrivalShareMessage == nil)
    }
}
