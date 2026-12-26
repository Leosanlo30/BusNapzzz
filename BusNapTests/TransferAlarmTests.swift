//
//  TransferAlarmTests.swift
//  BusNapTests
//
//  Con la ruta del Va y Ven, la alarma suena 1 o 2 paradas antes de cada
//  bajada: antes de cambiar de camión y antes de tu parada. Al deslizar en el
//  cambio, el viaje sigue. Y el viaje guardado conserva su ruta si iOS cierra la app.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct TransferAlarmTests {

    /// 30 m al sur de la parada A.
    private let origin = TransitFixture.coordinate(0, north: -30)
    /// R1 de A a F (≈ 2,080 m), luego R2 de F a "Subida 2" (1,327 m).
    private let far = Destination(name: "Subida 2", latitude: 21.012, longitude: TransitFixture.lon(5))

    private var journey: Journey {
        RoutePlanner.journeys(from: origin, to: far.coordinate, in: TransitFixture.network)[0]
    }

    /// Sobre la R1, a `meters` de la parada A.
    private func onR1(_ meters: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lonA + meters / (111_320 * cos(21.0 * .pi / 180)))
    }

    private func startedEngine(_ env: TestEnvironment, stopsBefore: Int = 2) -> TripEngine {
        let engine = env.makeEngine()
        engine.startTrip(to: far, leadTime: .fiveMinutes, journey: journey, stopsBefore: stopsBefore)
        return engine
    }

    // MARK: Paradas por tramo

    @Test("Cuántas paradas faltan para bajarte; antes de subirte no cuenta")
    func stopsLeft() {
        let r1 = journey.first
        #expect(r1.stopsLeft(from: origin) == nil, "En la parada de subida, todavía no vas en el camión")
        #expect(r1.stopsLeft(from: onR1(420)) == 4)
        #expect(r1.stopsLeft(from: onR1(1_300)) == 2)
        #expect(r1.stopsLeft(from: CLLocationCoordinate2D(latitude: 21.01, longitude: TransitFixture.lon(2))) == nil)
    }

    @Test("La zona de aviso empieza al pasar la parada anterior a las que eliges")
    func wakeDistance() {
        let r1 = journey.first
        #expect(abs(r1.wakeDistance(stopsBefore: 1) - 416) < 5)
        #expect(abs(r1.wakeDistance(stopsBefore: 2) - 831) < 5)
    }

    // MARK: Motor

    @Test("Con transbordo, primero vigila la parada donde cambias de camión")
    func watchesTransferFirst() throws {
        let env = TestEnvironment()
        #expect(journey.hasTransfer)
        let engine = startedEngine(env)

        let trip = try #require(engine.activeTrip)
        #expect(env.geofence.monitoredIdentifier == trip.transferRegionIdentifier(0))
        // 2 paradas antes de F: desde que pasas D.
        #expect(abs((env.geofence.monitoredRadius ?? 0) - 831) < 5)
    }

    @Test("En la zona del cambio suena, y el viaje sigue guardado")
    func ringsAtTransfer() {
        let env = TestEnvironment()
        let engine = startedEngine(env)

        env.geofence.simulateEntry()

        #expect(engine.state == .alarmTriggered)
        #expect(env.alarm.playCount == 1)
        #expect(engine.ringingTransfer?.to.route.name == "R2")
        #expect(engine.alarmedTrip == nil)
        #expect(env.tripStore.trip != nil)
    }

    @Test("Al deslizar en el cambio, el viaje sigue y vigila tu destino")
    func continuesAfterTransfer() throws {
        let env = TestEnvironment()
        let engine = startedEngine(env)
        env.geofence.simulateEntry()

        engine.continueAfterTransfer()

        let trip = try #require(engine.activeTrip)
        #expect(engine.state == .monitoring)
        #expect(!env.alarm.isPlaying)
        #expect(engine.ringingTransfer == nil)
        #expect(trip.transfersDone == 1)
        #expect(env.tripStore.trip?.transfersDone == 1)
        #expect(env.geofence.monitoredIdentifier == trip.regionIdentifier)
        // La R2 solo tiene 2 paradas: con "2 antes" suena al pasar la primera, no al subir.
        #expect(abs((env.geofence.monitoredRadius ?? 0) - 664) < 5)
    }

    @Test("Después del cambio, la llegada a tu destino suena como siempre")
    func finalArrivalAfterTransfer() {
        let env = TestEnvironment()
        let engine = startedEngine(env)
        env.geofence.simulateEntry()
        engine.continueAfterTransfer()

        env.geofence.simulateEntry()

        #expect(engine.state == .alarmTriggered)
        #expect(engine.ringingTransfer == nil)
        #expect(engine.alarmedTrip?.destination == far)
        #expect(env.alarm.playCount == 2)
        #expect(env.tripStore.trip == nil)
    }

    @Test("Si el GPS llega a tu destino antes del cambio, suena la llegada: mejor de más que de menos")
    func destinationBeforeTransferStillWakes() {
        let env = TestEnvironment()
        let engine = startedEngine(env)

        engine.triggerArrival()

        #expect(engine.state == .alarmTriggered)
        #expect(engine.ringingTransfer == nil)
        #expect(engine.alarmedTrip?.destination == far)
    }

    @Test("Con una sola ruta también avisa por paradas")
    func directJourneyByStops() throws {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        let nearE = TransitFixture.coordinate(4, north: -40)
        let direct = RoutePlanner.journeys(from: origin, to: nearE, in: TransitFixture.network)[0]
        #expect(!direct.hasTransfer)

        engine.startTrip(to: Destination(name: "E", latitude: nearE.latitude, longitude: nearE.longitude),
                         leadTime: .fiveMinutes, journey: direct, stopsBefore: 2)

        #expect(env.geofence.monitoredIdentifier == engine.activeTrip?.regionIdentifier)
        // R1 de A a E: suena al pasar C, 2 paradas antes de E.
        #expect(abs((env.geofence.monitoredRadius ?? 0) - 831) < 5)
    }

    @Test("El viaje guardado conserva la ruta y los cambios hechos")
    func persistsJourney() throws {
        let defaults = try #require(UserDefaults(suiteName: "TransferAlarmTests.\(UUID().uuidString)"))
        let store = UserDefaultsActiveTripStore(defaults: defaults)
        var trip = ActiveTrip(id: UUID(), destination: far, leadTimeMinutes: 5, soundName: "alarm",
                              vibrate: true, startedAt: .now, journey: journey, stopsBefore: 1)
        trip.transfersDone = 1

        store.save(trip)

        #expect(store.load() == trip)
        #expect(store.load()?.journey?.legs.count == 2)
        #expect(store.load()?.stopsBefore == 1)
    }

    @Test("Qué hacer al bajarte: si la otra parada está lejos, caminar a ella")
    func transferInstruction() throws {
        let transfer = try #require(ActiveTrip(id: UUID(), destination: far, leadTimeMinutes: 5, soundName: "alarm",
                                               vibrate: true, startedAt: .now, journey: journey).pendingTransfer)
        #expect(transfer.instruction == "Toma ahí la R2")

        let next = transfer.to
        let walked = RouteOption(id: next.id, route: next.route, headsign: next.headsign, board: next.board,
                                 alight: next.alight, walkToBoard: 200, walkFromAlight: next.walkFromAlight,
                                 stopCount: next.stopCount, ridePath: next.ridePath, rideStops: next.rideStops,
                                 rideStopAlongs: next.rideStopAlongs, rideAlongs: next.rideAlongs)
        let walking = Transfer(index: 0, from: transfer.from, to: walked)
        #expect(walking.instruction == "Toma la R2 en Parada F")
    }

    // MARK: Pantalla del viaje

    private func activeViewModel(_ env: TestEnvironment) async -> MapDashboardViewModel {
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5)),
                                          transitPlanner: TransitDirectory(network: TransitFixture.network))
        viewModel.updateDestination(far)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()
        return viewModel
    }

    @Test("Antes de la configuración: el aviso se elige en paradas")
    func choosesStops() async {
        let env = TestEnvironment()
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(transitPlanner: TransitDirectory(network: TransitFixture.network))
        viewModel.updateDestination(far)
        await waitUntil { viewModel.selectedJourney != nil }

        #expect(viewModel.wakesByStops)
        #expect(viewModel.alarmLeadShort == "2 paradas antes")
        viewModel.updateStopsBefore(1)
        #expect(viewModel.alarmLeadShort == "1 parada antes")
        #expect(env.settings.stopsBefore == 1)

        viewModel.updateTravelMode(.automobile)
        #expect(!viewModel.wakesByStops)
    }

    @Test("En el camión, 2 paradas antes del cambio suena aunque la geocerca no avise")
    func viewModelRingsNearTransfer() async {
        let env = TestEnvironment()
        let viewModel = await activeViewModel(env)

        // En la parada de subida, y con 3 paradas por delante: todavía no.
        env.location.simulateLocation(at: origin, distanceToDestination: 2_500)
        env.location.simulateLocation(at: onR1(1_200), distanceToDestination: 2_100)
        #expect(!viewModel.showsWakeScreen)

        // Pasando D: faltan E y F.
        env.location.simulateLocation(at: onR1(1_300), distanceToDestination: 2_000)

        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.wakeTitle == "Te bajas en 2 paradas")
        #expect(viewModel.ringingTransfer?.to.route.name == "R2")
        #expect(viewModel.activityPlaceName == "Parada F")
        #expect(env.location.isTracking, "El GPS sigue: falta el segundo camión")
    }

    @Test("En minutos: suena ese tiempo antes de cada bajada, también en el cambio")
    func minutesBefore() async {
        let env = TestEnvironment()
        env.settings.wakeUnit = .minutes
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5)),
                                          transitPlanner: TransitDirectory(network: TransitFixture.network))
        viewModel.updateDestination(far)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.updateLeadTime(.threeMinutes)
        #expect(!viewModel.wakesByStops)
        #expect(viewModel.alarmLeadShort == "3 min antes")
        viewModel.activateTrip()

        // Cambiar el ajuste a medio viaje no mueve el aviso de este.
        env.settings.wakeUnit = .stops

        // La R1 mide 2,080 m y avanza 300 m por minuto: suena a 900 m de F.
        env.location.simulateLocation(at: onR1(1_100), distanceToDestination: 2_200)
        #expect(!viewModel.showsWakeScreen)
        #expect(viewModel.activityState?.alarmStops == nil)

        env.location.simulateLocation(at: onR1(1_230), distanceToDestination: 2_000)
        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.ringingTransfer?.to.route.name == "R2")
        #expect(viewModel.wakeTitle == "Te bajas en 3 min")
    }

    @Test("En minutos, un aviso más largo que el viaje no suena al subir")
    func minutesLongerThanRide() async {
        let env = TestEnvironment()
        env.settings.wakeUnit = .minutes
        env.location.lastKnownCoordinate = origin
        let viewModel = env.makeViewModel(routeEstimator: MockRouteEstimator(delay: .milliseconds(5)),
                                          transitPlanner: TransitDirectory(network: TransitFixture.network))
        viewModel.updateDestination(far)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.updateLeadTime(.safeCustom(minutes: 19))
        viewModel.activateTrip()

        env.location.simulateLocation(at: onR1(150), distanceToDestination: 3_000)
        #expect(!viewModel.showsWakeScreen)
        env.location.simulateLocation(at: onR1(430), distanceToDestination: 2_800)
        #expect(viewModel.showsWakeScreen)
    }

    @Test("A pie se avisa, no se despierta")
    func onFootWording() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        viewModel.updateDestination(far)
        #expect(viewModel.wakeVerb == "Te despierto")
        viewModel.updateTravelMode(.walking)
        #expect(viewModel.wakeVerb == "Te aviso")
        viewModel.activateTrip()
        #expect(viewModel.activityState?.wakeVerb == "Te aviso")
    }

    @Test("Con 1 parada antes, suena al pasar la penúltima")
    func oneStopBefore() async {
        let env = TestEnvironment()
        env.settings.stopsBefore = 1
        let viewModel = await activeViewModel(env)

        env.location.simulateLocation(at: onR1(1_300), distanceToDestination: 2_000)
        #expect(!viewModel.showsWakeScreen)

        env.location.simulateLocation(at: onR1(1_700), distanceToDestination: 1_700)
        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.wakeTitle == "Bájate en la siguiente")
    }

    @Test("Si el aviso del cambio no sonó y ya vas en el segundo camión, el viaje se pone al día")
    func catchesUpOnLaterLeg() async {
        let env = TestEnvironment()
        env.settings.stopsBefore = 1
        let viewModel = await activeViewModel(env)

        // En la R2, lejos de la R1: ya cambiaste de camión.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.003, longitude: TransitFixture.lon(5)),
                                      distanceToDestination: 1_000)
        #expect(!viewModel.showsWakeScreen)
        #expect(viewModel.transfersDone == 1)

        // Pasando "Subida 1": la siguiente es la tuya.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.007, longitude: TransitFixture.lon(5)),
                                      distanceToDestination: 550)
        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.ringingTransfer == nil)
    }

    @Test("Al ponerse al día, si ya toca bajarte, suena en esa misma lectura")
    func catchesUpAndRings() async {
        let env = TestEnvironment()
        let viewModel = await activeViewModel(env)

        // Ya en la R2 y pasando "Subida 1": la siguiente es la tuya.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.007, longitude: TransitFixture.lon(5)),
                                      distanceToDestination: 550)

        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.ringingTransfer == nil)
        #expect(viewModel.wakeTitle == "Bájate en la siguiente")
    }

    @Test("Deslizar en el cambio sigue el viaje, sin la pantalla de llegada")
    func slideAtTransferContinues() async {
        let env = TestEnvironment()
        let viewModel = await activeViewModel(env)
        env.location.simulateLocation(at: onR1(1_300), distanceToDestination: 2_000)

        viewModel.completeArrival()

        #expect(viewModel.isTripActive)
        #expect(viewModel.arrival == nil)
        #expect(!viewModel.showsWakeScreen)
        // Sigues en la R1: primero hay que bajarse.
        #expect(viewModel.tripInstruction(at: .now)?.title == "Bájate en 2 paradas")

        // Caminando, lejos de la R2: a qué camión subirte.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lon(5) + 0.002),
                                      distanceToDestination: 1_400)
        #expect(viewModel.tripInstruction(at: .now)?.title == "Camina a tu parada")
        #expect(viewModel.tripFigure(at: .now)?.value == "4")
        #expect(viewModel.tripInstruction(at: .now)?.detail == "Parada F")

        // En la parada de subida de la R2: todavía no.
        env.location.simulateLocation(at: TransitFixture.coordinate(5, north: 0), distanceToDestination: 1_330)
        #expect(!viewModel.showsWakeScreen)

        // Ya en la R2, que solo tiene 2 paradas: recién subes, todavía no.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.001, longitude: TransitFixture.lon(5)),
                                      distanceToDestination: 1_220)
        #expect(!viewModel.showsWakeScreen)

        // Pasando "Subida 1": suena la llegada.
        env.location.simulateLocation(at: CLLocationCoordinate2D(latitude: 21.007, longitude: TransitFixture.lon(5)),
                                      distanceToDestination: 550)
        #expect(viewModel.showsWakeScreen)
        #expect(viewModel.ringingTransfer == nil)
        #expect(viewModel.wakeTitle == "Bájate en la siguiente")
    }

    @Test("Al volver a abrir la app a medio viaje, la ruta sigue ahí")
    func restoresJourney() {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: far, leadTime: .fiveMinutes, journey: journey)

        let viewModel = env.makeViewModel(transitPlanner: TransitDirectory(network: TransitFixture.network))

        #expect(viewModel.isTripActive)
        #expect(viewModel.selectedJourney == journey)
        #expect(viewModel.routePath == journey.legs.flatMap(\.ridePath))
    }
}
