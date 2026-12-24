//
//  StopRequestTests.swift
//  BusNapTests
//
//  B17: si la persona está usando el teléfono, primero llega "Pide tu parada"
//  sin alarma larga. Sin respuesta en 30 s, alarma completa según el modo.
//  Ante cualquier duda sobre la situación, alarma completa.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct StopRequestTests {

    private let destination = Destination(name: "Walmart", latitude: 21.0, longitude: -89.6)

    // MARK: - Situación

    @Test("Con la app abierta, la situación es app abierta")
    func classifyAppOpen() {
        #expect(AlarmSituation.classify(appIsActive: true, protectedDataAvailable: true, hasPasscode: true) == .appOpen)
    }

    @Test("Desbloqueado y en otra app, el teléfono está en uso")
    func classifyPhoneInUse() {
        #expect(AlarmSituation.classify(appIsActive: false, protectedDataAvailable: true, hasPasscode: true) == .phoneInUse)
    }

    @Test("Bloqueado, la situación es teléfono bloqueado")
    func classifyLocked() {
        #expect(AlarmSituation.classify(appIsActive: false, protectedDataAvailable: false, hasPasscode: true) == .phoneLocked)
    }

    @Test("Sin código no se puede saber si está bloqueado: se trata como bloqueado")
    func classifyWithoutPasscodeIsLocked() {
        #expect(AlarmSituation.classify(appIsActive: false, protectedDataAvailable: true, hasPasscode: false) == .phoneLocked)
    }

    // MARK: - Motor

    @Test("Con el teléfono en uso llega 'Pide tu parada', con un toque corto y sin alarma larga")
    func phoneInUseGetsStopRequest() async {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let engine = env.makeEngine()
        engine.startTrip(to: destination, leadTime: .fiveMinutes, alarmMode: .normal)

        engine.triggerArrival()
        await waitUntil { env.notifications.stopRequestCount > 0 }

        #expect(engine.state == .alarmTriggered)
        #expect(env.alarm.nudgeCount == 1)
        #expect(env.alarm.playCount == 0)
        #expect(env.alarm.vibrateOnlyCount == 0)
        #expect(env.notifications.stopRequestCount == 1)
        #expect(env.notifications.lastStopRequestPlaysSound == true)
        #expect(env.notifications.scheduledCount == 0)
    }

    @Test("En modo silencioso, 'Pide tu parada' llega sin sonido")
    func silentStopRequestHasNoSound() async {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let engine = env.makeEngine()
        engine.startTrip(to: destination, leadTime: .fiveMinutes, alarmMode: .silent)

        engine.triggerArrival()
        await waitUntil { env.notifications.stopRequestCount > 0 }

        #expect(env.notifications.lastStopRequestPlaysSound == false)
    }

    @Test("Sin respuesta a 'Pide tu parada', salta la alarma completa normal")
    func unansweredStopRequestRingsNormal() async {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let engine = env.makeEngine(stopRequestTimeout: .milliseconds(50))
        engine.startTrip(to: destination, leadTime: .fiveMinutes, soundName: "alarm2", alarmMode: .normal)

        engine.triggerArrival()
        await waitUntil { env.alarm.playCount > 0 }

        #expect(env.alarm.playCount == 1)
        #expect(env.alarm.lastSound == "alarm2")
        await waitUntil { env.notifications.scheduledCount > 0 }
        #expect(env.notifications.scheduledCount == 1)
    }

    @Test("Sin respuesta a 'Pide tu parada' en modo silencioso, vibra como la alarma silenciosa")
    func unansweredStopRequestFollowsSilentMode() async {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let engine = env.makeEngine(stopRequestTimeout: .milliseconds(50))
        engine.startTrip(to: destination, leadTime: .fiveMinutes,
                         alarmMode: .silent, escalatesSilentAlarm: false)

        engine.triggerArrival()
        await waitUntil { env.alarm.vibrateOnlyCount > 0 }

        #expect(env.alarm.vibrateOnlyCount == 1)
        #expect(env.alarm.playCount == 0)
    }

    @Test("Responder a tiempo evita la alarma completa")
    func answeringCancelsFullAlarm() async throws {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let engine = env.makeEngine(stopRequestTimeout: .milliseconds(50))
        engine.startTrip(to: destination, leadTime: .fiveMinutes)

        engine.triggerArrival()
        engine.cancelTrip()
        try await Task.sleep(for: .milliseconds(200))

        #expect(env.alarm.playCount == 0)
        #expect(env.alarm.vibrateOnlyCount == 0)
    }

    @Test("Con la app abierta, la alarma completa suena de inmediato")
    func appOpenRingsImmediately() {
        let env = TestEnvironment()
        env.situation.current = .appOpen
        let engine = env.makeEngine()
        engine.startTrip(to: destination, leadTime: .fiveMinutes)

        engine.triggerArrival()

        #expect(env.alarm.playCount == 1)
        #expect(env.alarm.nudgeCount == 0)
        #expect(env.notifications.stopRequestCount == 0)
    }

    // MARK: - ViewModel

    @Test("'Ya la pedí' termina el viaje y apaga la alarma")
    func confirmStopRequestedEndsTrip() async {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(destination)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)
        #expect(viewModel.tripUIState == .finished)

        viewModel.confirmStopRequested()

        #expect(viewModel.alarmStatus == .idle)
        #expect(env.alarm.isPlaying == false)
    }

    @Test("'Ya la pedí' sin alarma en curso no hace nada")
    func confirmStopRequestedWithoutAlarmIsIgnored() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(destination)
        viewModel.activateTrip()

        viewModel.confirmStopRequested()

        #expect(viewModel.isTripActive)
    }
}
