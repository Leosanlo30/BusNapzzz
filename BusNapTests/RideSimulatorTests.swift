//
//  RideSimulatorTests.swift
//  BusNapTests
//
//  "Simular viaje" (solo versiones de prueba): recorre una ruta real de Mérida
//  sin moverse, para ver en el teléfono la alarma, la Live Activity y la llegada.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct RideSimulatorTests {

    private let route = RideSimulator.meridaRoute
    private var stop: CLLocationCoordinate2D { route.last! }

    private func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    @Test("La ruta se reparte en pasos iguales, de la salida a la parada")
    func evenSteps() {
        let points = RideSimulator.positions(along: route, every: 100)

        #expect(distance(points.first!, route.first!) < 1)
        #expect(distance(points.last!, stop) < 1)
        // En las vueltas la línea recta entre dos puntos es más corta que el camino.
        let steps = zip(points, points.dropFirst()).map { distance($0, $1) }
        #expect(steps.allSatisfy { $0 <= 101 })
        #expect((30...32).contains(points.count))
    }

    @Test("Al iniciar el viaje, recorre la ruta y llega a la parada")
    func playsRouteOnStart() async {
        let base = MockLocationManager(initialState: .authorizedAlways)
        let simulator = RideSimulator(base: base, tick: .milliseconds(1))
        var received: [CLLocation] = []
        simulator.setLocationHandler { received.append($0) }

        simulator.arm(route: route, speed: 400)
        simulator.startTracking(to: stop)
        try? await Task.sleep(for: .milliseconds(400))

        #expect(received.count > 5)
        #expect(received.allSatisfy { $0.speed == 400 })
        #expect((simulator.distanceToDestination ?? .infinity) < 5)
        #expect(simulator.isSimulating == false)
    }

    @Test("Mientras simula, el GPS real no cuenta")
    func ignoresRealGPS() {
        let base = MockLocationManager(initialState: .authorizedAlways)
        let simulator = RideSimulator(base: base, tick: .seconds(60))
        var received = 0
        simulator.setLocationHandler { _ in received += 1 }

        simulator.arm(route: route, speed: 10)
        simulator.startTracking(to: stop)
        let afterFirst = received
        base.simulateLocation(distanceToDestination: 5)

        #expect(simulator.isSimulating)
        #expect(received == afterFirst)
        #expect((simulator.distanceToDestination ?? 0) > 2000)
    }

    @Test("Sin simular, pasa el GPS real tal cual")
    func forwardsRealGPS() {
        let base = MockLocationManager(initialState: .authorizedAlways)
        let simulator = RideSimulator(base: base)
        var received = 0
        simulator.setLocationHandler { _ in received += 1 }

        simulator.startTracking(to: stop)
        base.simulateLocation(distanceToDestination: 800)

        #expect(received == 1)
        #expect(simulator.distanceToDestination == 800)
    }

    @Test("Un viaje a otro lugar no usa la ruta simulada")
    func otherDestinationIsReal() {
        let base = MockLocationManager(initialState: .authorizedAlways)
        let simulator = RideSimulator(base: base, tick: .seconds(60))

        simulator.arm(route: route, speed: 10)
        simulator.startTracking(to: CLLocationCoordinate2D(latitude: 21.035, longitude: -89.654))

        #expect(simulator.isSimulating == false)
    }

    @Test("Terminar el viaje detiene la simulación")
    func stopTrackingStops() {
        let base = MockLocationManager(initialState: .authorizedAlways)
        let simulator = RideSimulator(base: base, tick: .seconds(60))

        simulator.arm(route: route, speed: 10)
        simulator.startTracking(to: stop)
        simulator.stopTracking()

        #expect(simulator.isSimulating == false)
        #expect(base.isTracking == false)
    }

    @Test("La alarma suena al entrar a la zona de 5 min, no hasta estar en la parada")
    func alarmAtAlarmZone() async {
        let env = TestEnvironment()
        let simulator = RideSimulator(base: env.location, tick: .milliseconds(20))
        let viewModel = env.makeViewModel(locationManager: simulator)

        viewModel.simulateRide(speed: 100)
        // Al sonar se apaga el GPS: cuenta la última distancia vista antes.
        var lastDistance: Double?
        var distanceAtAlarm: Double?
        for _ in 0..<300 where distanceAtAlarm == nil {
            if env.alarm.isPlaying || env.alarm.vibrateOnlyCount > 0 {
                distanceAtAlarm = lastDistance
            } else if let distance = simulator.distanceToDestination {
                lastDistance = distance
            }
            try? await Task.sleep(for: .milliseconds(5))
        }

        #expect(distanceAtAlarm != nil, "Debe sonar")
        let alarm = distanceAtAlarm ?? 0
        #expect(alarm > 1_000, "Suena lejos de la parada, como la geocerca real")
        // La lectura puede ir un paso (100 m) atrás de la que disparó la alarma.
        #expect(alarm <= viewModel.alarmRadius + 100)
    }

    @Test("Simular viaje: inicia el viaje a la parada y suena la alarma antes de llegar")
    func viewModelRideRingsAlarm() async {
        let env = TestEnvironment()
        let simulator = RideSimulator(base: env.location, tick: .milliseconds(1))
        let viewModel = env.makeViewModel(locationManager: simulator)

        viewModel.simulateRide(speed: 400)
        // El viaje se prepara en segundo plano y a esta velocidad termina enseguida.
        await waitUntil { viewModel.showsWakeScreen }
        #expect(viewModel.selectedDestination?.name == "Walmart Paseo de Montejo")

        #expect(env.alarm.isPlaying || env.alarm.vibrateOnlyCount > 0)
        #expect(viewModel.showsWakeScreen)
    }
}
