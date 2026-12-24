//
//  MissedStopTests.swift
//  BusNapTests
//
//  B18: si después de deslizar sigues en el camión y te alejas, suena otra vez.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct MissedStopTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)
    /// 15 km/h en m/s es ~4.2: un camión va más rápido, una persona a pie no.
    private let busSpeed = 8.0
    private let walkingSpeed = 1.4

    /// Suena la alarma y la persona desliza "ya desperté".
    private func slideAtStop(_ env: TestEnvironment, _ viewModel: MapDashboardViewModel) {
        viewModel.updateDestination(casa)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)
        viewModel.completeArrival()
        env.alarm.stopAlarm()
    }

    @Test("Si después de deslizar te alejas en el camión, suena 'Te pasaste'")
    func ringsWhenRidingAway() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        slideAtStop(env, viewModel)

        env.location.simulateLocation(distanceToDestination: 450, speed: busSpeed)

        #expect(viewModel.missedStop == casa)
        #expect(env.alarm.isPlaying)
        #expect(viewModel.showsWakeScreen)
        #expect(!viewModel.showSheet)
    }

    @Test("Caminar lejos de la parada no es pasarse")
    func walkingAwayIsFine() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        slideAtStop(env, viewModel)

        env.location.simulateLocation(distanceToDestination: 450, speed: walkingSpeed)

        #expect(viewModel.missedStop == nil)
        #expect(!env.alarm.isPlaying)
    }

    @Test("Ir rápido pero cerca de la parada tampoco")
    func fastButCloseIsFine() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        slideAtStop(env, viewModel)

        env.location.simulateLocation(distanceToDestination: 200, speed: busSpeed)

        #expect(viewModel.missedStop == nil)
    }

    @Test("Pasados los minutos de vigilancia, ya no suena")
    func stopsWatchingAfterWindow() async {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel(overshootWindow: .milliseconds(50))
        slideAtStop(env, viewModel)
        try? await Task.sleep(for: .milliseconds(150))

        env.location.simulateLocation(distanceToDestination: 450, speed: busSpeed)

        #expect(viewModel.missedStop == nil)
        #expect(!env.location.isTracking)
    }

    @Test("Deslizar 'Te pasaste' apaga la alarma y vuelve al mapa")
    func dismissingMissedStop() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        slideAtStop(env, viewModel)
        env.location.simulateLocation(distanceToDestination: 450, speed: busSpeed)

        viewModel.dismissMissedStop()

        #expect(viewModel.missedStop == nil)
        #expect(!env.alarm.isPlaying)
        #expect(viewModel.showSheet)
    }

    @Test("En modo silencioso, 'Te pasaste' vibra sin sonido")
    func silentMissedStopVibrates() {
        let env = TestEnvironment()
        env.settings.alarmMode = .silent
        let viewModel = env.makeViewModel()
        slideAtStop(env, viewModel)
        let before = env.alarm.vibrateOnlyCount

        env.location.simulateLocation(distanceToDestination: 450, speed: busSpeed)

        #expect(env.alarm.vibrateOnlyCount == before + 1)
    }

    @Test("Iniciar otro viaje deja de vigilar la parada anterior")
    func newTripStopsWatching() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        slideAtStop(env, viewModel)
        viewModel.finishArrival()

        let trabajo = Destination(name: "Trabajo", latitude: 20.985623, longitude: -89.616544)
        viewModel.updateDestination(trabajo)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 3_000, speed: busSpeed)

        #expect(viewModel.missedStop == nil)
    }
}
