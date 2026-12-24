//
//  SafetyNetTests.swift
//  BusNapTests
//
//  B19: algo suena aunque falle el GPS, y la app dice cuando lo pierde.
//

import Foundation
import SwiftUI
import Testing
@testable import BusNap

@MainActor
struct SafetyNetTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)

    // MARK: - Aviso de respaldo

    @Test("El respaldo suena a la llegada estimada más un 50 %, nunca antes de 10 min")
    func backupDelay() {
        #expect(TripEngine.safetyNetDelay(forExpectedTravelTime: 900) == 1_350)
        #expect(TripEngine.safetyNetDelay(forExpectedTravelTime: 300) == 600)
    }

    @Test("Con un viaje activo, el respaldo se programa con el tono de la alarma")
    func armsBackupWithAlarmSound() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: casa, leadTime: .fiveMinutes, soundName: "alarm")

        engine.armSafetyNet(expectedTravelTime: 900)
        await waitUntil { env.notifications.backupPending }

        #expect(env.notifications.lastBackupDelay == 1_350)
        #expect(env.notifications.lastBackupSoundName == "alarm")
    }

    @Test("En modo silencioso, el respaldo tampoco suena: vibra como la alarma")
    func silentBackupHasNoSound() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: casa, leadTime: .fiveMinutes, alarmMode: .silent)

        engine.armSafetyNet(expectedTravelTime: 900)
        await waitUntil { env.notifications.backupPending }

        #expect(env.notifications.lastBackupSoundName == nil)
    }

    @Test("Sin viaje activo no se programa ningún respaldo")
    func noBackupWithoutTrip() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()

        engine.armSafetyNet(expectedTravelTime: 900)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(!env.notifications.backupPending)
    }

    @Test("Si la alarma suena, el respaldo se cancela")
    func alarmCancelsBackup() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: casa, leadTime: .fiveMinutes)
        engine.armSafetyNet(expectedTravelTime: 900)
        await waitUntil { env.notifications.backupPending }

        engine.triggerArrival()

        #expect(!env.notifications.backupPending)
    }

    @Test("Si el viaje se cancela, el respaldo también")
    func cancellingTripCancelsBackup() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: casa, leadTime: .fiveMinutes)
        engine.armSafetyNet(expectedTravelTime: 900)
        await waitUntil { env.notifications.backupPending }

        engine.cancelTrip()

        #expect(!env.notifications.backupPending)
    }

    @Test("Al iniciar un viaje con la llegada ya estimada, la app programa el respaldo")
    func startingTripArmsBackup() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(casa)
        await waitUntil { viewModel.simulatedETA != nil }

        viewModel.activateTrip()
        await waitUntil { env.notifications.backupPending }

        #expect(env.notifications.lastBackupDelay == 1_350)
    }

    // MARK: - GPS perdido

    @Test("Si en el plazo no llega ninguna ubicación, la app dice que perdió el GPS")
    func noLocationMeansGPSLost() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(60))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()

        await waitUntil { viewModel.isGPSLost }

        #expect(viewModel.isGPSLost)
        #expect(viewModel.trackingStatus == .lost)
    }

    @Test("Una ubicación a tiempo evita el aviso: sin falsas alarmas")
    func locationInTimeAvoidsWarning() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(60))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()

        env.location.simulateLocation(distanceToDestination: 3_000)
        try? await Task.sleep(for: .milliseconds(150))

        #expect(!viewModel.isGPSLost)
    }

    @Test("Al volver la ubicación, el aviso desaparece")
    func locationClearsWarning() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(60))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()
        await waitUntil { viewModel.isGPSLost }

        env.location.simulateLocation(distanceToDestination: 3_000)

        #expect(!viewModel.isGPSLost)
        #expect(viewModel.trackingStatus == .following)
    }

    @Test("Si iOS reporta un error de ubicación y no se recupera, también se avisa")
    func failureWithoutRecoveryMeansGPSLost() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(60))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 3_000)

        env.location.simulateFailure()
        await waitUntil { viewModel.isGPSLost }

        #expect(viewModel.isGPSLost)
    }

    @Test("Con la app en segundo plano, el aviso llega como notificación sin sonido")
    func lostInBackgroundSendsQuietNotice() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(60))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()
        viewModel.handleScenePhase(.background)

        await waitUntil { env.notifications.gpsLostNoticeCount > 0 }

        #expect(env.notifications.gpsLostNoticeCount == 1)
    }

    @Test("Al terminar el viaje ya no se vigila el GPS")
    func endingTripStopsWatching() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(gpsLostTimeout: .milliseconds(60))
        viewModel.updateDestination(casa)
        viewModel.activateTrip()

        viewModel.cancelTrip()
        try? await Task.sleep(for: .milliseconds(150))

        #expect(!viewModel.isGPSLost)
    }
}
