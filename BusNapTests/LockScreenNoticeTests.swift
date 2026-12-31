//
//  LockScreenNoticeTests.swift
//  BusNapTests
//
//  La tarjeta de la pantalla de bloqueo: en camino, cuando suena la alarma y al
//  llegar. Qué dice en cada momento, que siempre avanza y que cabe.
//

import CoreLocation
import SwiftUI
import Testing
@testable import BusNap

@MainActor
struct LockScreenNoticeTests {
    private typealias State = TripActivityAttributes.ContentState

    private let origin = TransitFixture.coordinate(0, north: -30)
    /// 40 m al sur de E: directo en la R1.
    private let nearE = Destination(name: "E", latitude: 21.0 - 40 / 110_540, longitude: TransitFixture.lon(4))
    /// R1 de A a F, luego R2 de F a "Subida 2".
    private let far = Destination(name: "Subida 2", latitude: 21.012, longitude: TransitFixture.lon(5))

    private func onR1(_ meters: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lonA + meters / (111_320 * cos(21.0 * .pi / 180)))
    }

    /// La misma red, con la R1 cada 10 min a toda hora.
    private func scheduled() throws -> TransitNetwork {
        let daily: [String: Any] = ["d": "1111111", "s": 20260101, "e": 20271231, "x": [[Int]]()]
        return try TransitNetwork(data: TransitFixture.json(schedules: [0: [(0, Array(stride(from: 0, to: 26 * 60, by: 10)))]],
                                                            services: [daily]))
    }

    /// En la R1, con la alarma recién sonada.
    private func ringing(_ env: TestEnvironment, to destination: Destination, at meters: Double,
                         network: TransitNetwork = TransitFixture.network) async -> MapDashboardViewModel {
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5)),
                                          transitPlanner: TransitDirectory(network: network))
        viewModel.updateDestination(destination)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()
        env.location.simulateLocation(at: onR1(300), distanceToDestination: 2_000)
        env.location.simulateLocation(at: onR1(790), distanceToDestination: 1_500)
        env.location.simulateLocation(at: onR1(meters), distanceToDestination: 700)
        return viewModel
    }

    // MARK: En camino

    private func state(_ phase: State.Phase = .riding, _ change: (inout State) -> Void = { _ in }) -> State {
        var state = State(phase: phase, distanceText: "3.1 km", isGPSLost: false, progress: 0.3, alarmMark: 0.8)
        change(&state)
        return state
    }

    @Test("En camino, el título dice cuándo suena: en paradas, a qué hora o cuánto falta")
    func ridingTitle() throws {
        let six = try #require(Calendar.current.date(bySettingHour: 6, minute: 46, second: 0, of: .now))
        #expect(state { $0.alarmStops = 3; $0.alarmAt = six }.title == "Te despierto en 3 paradas")
        #expect(state { $0.alarmStops = 1 }.title == "Te despierto en 1 parada")
        #expect(state { $0.alarmStops = 0 }.title == "Ya casi te despierto")
        #expect(state { $0.alarmAt = six }.title == "Te despierto 6:46")
        #expect(state { $0.alarmAt = six; $0.isOnFoot = true }.title == "Te aviso 6:46")
        #expect(state().title == "Faltan 3.1 km")
        #expect(state { $0.distanceText = "…" }.title == "En camino", "Todavía no se sabe cuánto falta")
    }

    @Test("El camión solo sale cuando ya vas en él: antes, eres tú a pie o en la parada")
    func traveler() async {
        #expect(state().traveler == "bus.fill")
        #expect(state { $0.boarding = .walking }.traveler == "figure.walk")
        #expect(state { $0.boarding = .waiting }.traveler == "figure.stand")
        #expect(state { $0.isOnFoot = true }.traveler == "figure.walk")
    }

    @Test("Mientras llegas a tu parada no se dibuja el camión, y al subir sí")
    func boardingComesFromTheTrip() async throws {
        let env = TestEnvironment()
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5)),
                                          transitPlanner: TransitDirectory(network: TransitFixture.network))
        viewModel.updateDestination(nearE)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()
        env.location.simulateLocation(at: origin, distanceToDestination: 2_500)
        #expect(try #require(viewModel.activityState).boarding != nil)
        env.location.simulateLocation(at: onR1(300), distanceToDestination: 2_000)
        env.location.simulateLocation(at: onR1(790), distanceToDestination: 1_500)
        #expect(try #require(viewModel.activityState).traveler == "bus.fill")
    }

    @Test("Debajo del lugar va lo que sigue y, si se pierde el GPS, siempre lo dice")
    func ridingDetail() {
        #expect(state { $0.stopsText = "Bajas en 4 paradas" }.detail == "Bajas en 4 paradas")
        #expect(state { $0.alarmAt = .now }.detail == "3.1 km")
        #expect(state().detail == nil, "Ya lo dice el título")
        #expect(state { $0.stopsText = "Bajas en 4 paradas"; $0.isGPSLost = true }.detail == "Perdí el GPS")
        #expect(state(.alarm) { $0.stopsText = "Toma ahí la R907" }.detail == nil, "Al cambiar de camión va en grande")
    }

    @Test("El camión siempre avanza: en camino, al sonar y al llegar")
    func lineMovesForward() {
        let positions = [state { $0.progress = 0 }, state { $0.progress = 0.4 }, state { $0.progress = 0.8 },
                         state { $0.progress = 0.9 }, state(.alarm), state(.arrived)].map(TripLine.position)
        #expect(positions == positions.sorted())
        #expect(positions[2] == positions[3], "En camino no pasa de la campana")
        #expect(positions[3] < positions[4] && positions.last == 1)
    }

    // MARK: Al sonar

    @Test("Al sonar, el aviso lleva el camión en que vas")
    func alarmHasRoute() async throws {
        let state = try #require(await ringing(TestEnvironment(), to: nearE, at: 900).activityState)
        #expect(state.phase == .alarm)
        #expect(state.route?.name == "R1")
        #expect(state.stopsText == nil)
    }

    /// La alarma apaga el GPS: la hora no puede volver a empezar desde tu parada de subida.
    @Test("Al sonar, \"Llegas\" es lo que falta de este viaje, no de uno que empezara ahora")
    func alarmArrivalTime() async throws {
        let viewModel = await ringing(TestEnvironment(), to: nearE, at: 900, network: try scheduled())
        let fresh = try #require(viewModel.selectedJourney?.arrival(leavingAt: .now))
        let arriveAt = try #require(viewModel.activityState?.arriveAt)
        // De A a E son 8 min; faltaban 2 paradas, a 2 min cada una.
        #expect(fresh.timeIntervalSinceNow > 7 * 60)
        #expect((2 * 60...6 * 60).contains(arriveAt.timeIntervalSinceNow))
    }

    @Test("En el cambio de camión, la ruta es la que dejas y el texto dice cuál tomas")
    func transferAlarm() async throws {
        let viewModel = await ringing(TestEnvironment(), to: far, at: 1_300)
        let state = try #require(viewModel.activityState)
        #expect(state.phase == .alarm)
        #expect(state.route?.name == "R1")
        #expect(state.stopsText == viewModel.ringingTransfer?.instruction)
    }

    @Test("A pie nadie se baja de nada")
    func alarmTitle() {
        #expect(state(.alarm).title == "Bájate en la siguiente")
        #expect(state(.alarm) { $0.isOnFoot = true }.title == "Ya casi llegas")
        #expect(state(.alarm) { $0.wakeTitle = "Te bajas en 2 paradas" }.title == "Te bajas en 2 paradas")
    }

    // MARK: Al llegar

    @Test("Al llegar, el aviso lleva el boleto de este viaje")
    func arrivalHasTicket() async throws {
        let env = TestEnvironment()
        let viewModel = await ringing(env, to: nearE, at: 900)
        viewModel.completeArrival()
        let state = try #require(viewModel.activityState)
        #expect(state.phase == .arrived)
        #expect(state.ticket == env.tripLog.trips.last)
        #expect(state.ticket?.routes?.map(\.name) == ["R1"])
    }

    @Test("Un viaje que empezó con la versión anterior se sigue leyendo")
    func oldStateStillLoads() throws {
        let old = Data(#"{"phase":"arrived","distanceText":"0 m","isGPSLost":false,"progress":1,"alarmMark":0.8}"#.utf8)
        #expect(try JSONDecoder().decode(State.self, from: old).ticket == nil)
    }

    // MARK: Caben

    /// iOS corta lo que pase de 160 pt.
    @Test("Caben en la pantalla de bloqueo con cualquier tamaño de letra", arguments: DynamicTypeSize.allCases)
    func fits(typeSize: DynamicTypeSize) {
        let route = RouteTag(name: "R105", color: "B71C50", textColor: "FFFFFF")
        let long = "Walmart Paseo de Montejo"
        let states = [
            State(phase: .riding, distanceText: "3.1 km", arriveAt: .now, isGPSLost: false, progress: 0.3, alarmMark: 0.8, route: route,
                  stopsText: "Cambias a la R907 en 3 paradas", alarmStops: 12),
            State(phase: .alarm, distanceText: "", arriveAt: .now, isGPSLost: false, progress: 1, alarmMark: 0.8, route: route),
            State(phase: .alarm, distanceText: "", isGPSLost: false, progress: 1, alarmMark: 0.8, route: route,
                  stopsText: "Toma la R907 en Walmart Paseo de Montejo", wakeTitle: "Get off at the next stop"),
            State(phase: .alarm, distanceText: "", isGPSLost: false, progress: 1, alarmMark: 0.8),
            State(phase: .arrived, distanceText: "", isGPSLost: false, progress: 1, alarmMark: 0.8,
                  ticket: FinishedTrip(date: .now, minutes: 72, routes: [route, route])),
            State(phase: .arrived, distanceText: "", isGPSLost: false, progress: 1, alarmMark: 0.8),
        ]
        // Del iPhone mini al Pro Max.
        for width in [359.0, 371, 398, 408] {
            for (index, state) in states.enumerated() {
                let host = UIHostingController(rootView: LockScreenTrip(place: long, state: state).dynamicTypeSize(typeSize))
                let height = host.sizeThatFits(in: CGSize(width: width, height: .infinity)).height
                #expect(height > 60 && height <= 160, "\(typeSize), \(width) pt, aviso \(index): \(height)")
            }
        }
    }
}
