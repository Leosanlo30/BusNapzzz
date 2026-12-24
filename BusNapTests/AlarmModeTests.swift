//
//  AlarmModeTests.swift
//  BusNapTests
//
//  B16: alarma normal o silenciosa. La silenciosa solo vibra; si nadie
//  responde, termina sonando. Ante la duda, alarma completa.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct AlarmModeTests {

    private let destination = Destination(name: "Walmart", latitude: 21.0, longitude: -89.6)

    @Test("La alarma silenciosa vibra sin sonido y su aviso llega sin sonido")
    func silentAlarmOnlyVibrates() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: destination, leadTime: .fiveMinutes, soundName: "alarm2",
                         alarmMode: .silent, escalatesSilentAlarm: false)

        engine.triggerArrival()
        await waitUntil { env.notifications.scheduledCount > 0 }

        #expect(engine.state == .alarmTriggered)
        #expect(env.alarm.vibrateOnlyCount == 1)
        #expect(env.alarm.playCount == 0)
        #expect(env.notifications.lastSoundName == nil)
    }

    @Test("La alarma normal suena y su aviso lleva el tono elegido")
    func normalAlarmRings() async {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: destination, leadTime: .fiveMinutes, soundName: "alarm2", alarmMode: .normal)

        engine.triggerArrival()
        await waitUntil { env.notifications.scheduledCount > 0 }

        #expect(env.alarm.playCount == 1)
        #expect(env.alarm.vibrateOnlyCount == 0)
        #expect(env.notifications.lastSoundName == "alarm2")
    }

    @Test("Si nadie responde a la silenciosa, termina sonando con vibración")
    func silentAlarmEscalatesWithoutResponse() async {
        let env = TestEnvironment()
        let engine = env.makeEngine(silentEscalationDelay: .milliseconds(50))
        engine.startTrip(to: destination, leadTime: .fiveMinutes, soundName: "alarm2",
                         vibrate: false, alarmMode: .silent, escalatesSilentAlarm: true)

        engine.triggerArrival()
        await waitUntil { env.alarm.playCount > 0 }

        #expect(env.alarm.playCount == 1)
        #expect(env.alarm.lastSound == "alarm2")
        #expect(env.alarm.lastVibrate == true)
        await waitUntil { env.notifications.scheduledCount == 2 }
        #expect(env.notifications.scheduledCount == 2)
        #expect(env.notifications.lastSoundName == "alarm2")
    }

    @Test("Apagar la silenciosa a tiempo evita que después suene")
    func dismissingSilentAlarmCancelsEscalation() async throws {
        let env = TestEnvironment()
        let engine = env.makeEngine(silentEscalationDelay: .milliseconds(50))
        engine.startTrip(to: destination, leadTime: .fiveMinutes,
                         alarmMode: .silent, escalatesSilentAlarm: true)

        engine.triggerArrival()
        engine.cancelTrip()
        try await Task.sleep(for: .milliseconds(200))

        #expect(env.alarm.playCount == 0)
        #expect(engine.state == .idle)
    }

    @Test("Con la opción apagada, la silenciosa nunca suena")
    func silentAlarmWithoutEscalationNeverRings() async throws {
        let env = TestEnvironment()
        let engine = env.makeEngine(silentEscalationDelay: .milliseconds(50))
        engine.startTrip(to: destination, leadTime: .fiveMinutes,
                         alarmMode: .silent, escalatesSilentAlarm: false)

        engine.triggerArrival()
        try await Task.sleep(for: .milliseconds(200))

        #expect(env.alarm.playCount == 0)
        #expect(env.alarm.vibrateOnlyCount == 1)
    }

    @Test("Un viaje silencioso restaurado tras un relanzamiento sigue siendo silencioso")
    func restoredTripKeepsSilentMode() {
        let trip = ActiveTrip(id: UUID(), destination: destination, leadTimeMinutes: 5,
                              soundName: "alarm", vibrate: true, startedAt: .now.addingTimeInterval(-300),
                              alarmMode: .silent, escalatesSilentAlarm: false)
        let env = TestEnvironment(storedTrip: trip)
        let engine = env.makeEngine()

        env.geofence.simulateEntry(identifier: trip.regionIdentifier)

        #expect(engine.state == .alarmTriggered)
        #expect(env.alarm.vibrateOnlyCount == 1)
        #expect(env.alarm.playCount == 0)
    }

    @Test("Un viaje guardado por una versión anterior se lee como alarma normal")
    func legacyStoredTripDecodesAsNormal() throws {
        let legacy = """
        {"id":"\(UUID().uuidString)","destination":{"name":"Casa","latitude":21.0,"longitude":-89.6},
         "leadTimeMinutes":5,"soundName":"alarm","vibrate":true,"startedAt":0}
        """
        let trip = try JSONDecoder().decode(ActiveTrip.self, from: Data(legacy.utf8))

        #expect(trip.alarmMode == .normal)
        #expect(trip.escalatesSilentAlarm == true)
    }

    @Test("Ajustes: alarma normal y escalado activado por defecto; ambos se guardan")
    func settingsDefaultsAndPersistence() {
        let defaults = UserDefaults(suiteName: "BusNapTests.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults)
        #expect(settings.alarmMode == .normal)
        #expect(settings.escalatesSilentAlarm == true)

        settings.alarmMode = .silent
        settings.escalatesSilentAlarm = false
        let reloaded = AppSettings(defaults: defaults)

        #expect(reloaded.alarmMode == .silent)
        #expect(reloaded.escalatesSilentAlarm == false)
    }

    @Test("El modo elegido en Ajustes llega a la alarma del viaje")
    func viewModelPassesAlarmMode() {
        let env = TestEnvironment()
        env.settings.alarmMode = .silent
        let viewModel = env.makeViewModel()

        viewModel.updateDestination(destination)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)

        #expect(env.alarm.vibrateOnlyCount == 1)
        #expect(env.alarm.playCount == 0)
    }
}
