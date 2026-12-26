//
//  LearnedRouteTests.swift
//  BusNapTests
//
//  "Enséñale tu ruta": en una ciudad sin datos, BusNap aprende viajando contigo.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct LearnedRouteTests {

    // Guadalajara: lejos de las rutas y del mapa incluidos.
    private let home = CLLocationCoordinate2D(latitude: 20.6700, longitude: -103.3500)
    /// 3 km al norte y 2 km al este.
    private var work: CLLocationCoordinate2D { offset(home, north: 3_000, east: 2_000) }
    private var destination: Destination { Destination(name: "Trabajo", latitude: work.latitude, longitude: work.longitude) }
    private let start = Date(timeIntervalSince1970: 1_798_000_000)

    private func offset(_ from: CLLocationCoordinate2D, north: Double, east: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: from.latitude + north / 111_320,
                               longitude: from.longitude + east / (111_320 * cos(from.latitude * .pi / 180)))
    }

    /// Un punto del camino a esos metros de la salida: primero al norte, luego al este.
    private func onRoute(_ meters: Double, aside: Double = 0) -> CLLocationCoordinate2D {
        meters <= 3_000 ? offset(home, north: meters, east: aside) : offset(home, north: 3_000 + aside, east: meters - 3_000)
    }

    /// Camina 200 m, espera el camión, viaja a `speed` con paradas y termina a pie.
    private func trace(halts: [Double] = [], from: Double = 0, to: Double = 5_000, speed: Double = 8,
                       noise: Double = 0) -> [TracePoint] {
        var time = start, points: [TracePoint] = []
        func add(_ coordinate: CLLocationCoordinate2D) {
            points.append(TracePoint(latitude: coordinate.latitude, longitude: coordinate.longitude, time: time))
        }
        for meters in stride(from: -200.0, to: 0, by: 10) where from == 0 {
            add(offset(home, north: 0, east: meters))
            time += 8
        }
        if from == 0 { time += 240 }
        for (index, meters) in stride(from: from, through: to, by: 10).enumerated() {
            add(onRoute(meters, aside: index.isMultiple(of: 2) ? noise : -noise))
            time += 10 / speed
            if halts.contains(where: { abs($0 - meters) < 5 }) { time += 25 }
        }
        for meters in stride(from: 10.0, through: 150, by: 10) where to == 5_000 {
            add(offset(work, north: meters, east: 0))
            time += 8
        }
        return points
    }

    private func route(rides: [[Double]], usesStops: Bool = false) throws -> LearnedRoute {
        let first = try #require(RouteLearner.lesson(from: trace(halts: rides[0]), to: work))
        var route = LearnedRoute(id: UUID(), name: "Ruta 12", color: .verde, destination: destination,
                                 path: first.path, rides: [first.ride], usesStops: usesStops)
        for halts in rides.dropFirst() {
            let lesson = try #require(RouteLearner.lesson(from: trace(halts: halts), to: work))
            route = try #require(RouteLearner.add(lesson, to: route))
        }
        return route
    }

    // MARK: Aprender

    @Test("Aprende el camino del camión, sin lo que caminaste ni lo que esperaste")
    func lesson() throws {
        let lesson = try #require(RouteLearner.lesson(from: trace(halts: [1_500], noise: 4), to: work))
        let first = try #require(lesson.path.first), last = try #require(lesson.path.last)
        #expect(Geometry.distance(first.coordinate, home) < 60)
        #expect(Geometry.distance(last.coordinate, work) < 60)
        #expect(abs((Geometry.alongs(lesson.path).last ?? 0) - 5_000) < 200)
        #expect(lesson.path.count < 20, "Se guarda el dibujo, no cada posición")
        // 5,000 m a 8 m/s y 25 s parado; los 4 min de espera no cuentan.
        #expect(abs(lesson.ride.seconds - 650) < 60)
        #expect(lesson.ride.halts.contains { Geometry.distance($0.coordinate, onRoute(1_500)) < 40 })
    }

    @Test("No aprende de una caminata, de un viaje cortísimo ni con un hueco de GPS")
    func notEnough() {
        let walk = trace().prefix(20)
        #expect(RouteLearner.lesson(from: Array(walk), to: work) == nil)
        #expect(RouteLearner.lesson(from: trace(speed: 1.2), to: work) == nil)
        #expect(RouteLearner.lesson(from: trace(from: 4_600), to: work) == nil)
        let broken = trace().filter { !(home.latitude + 600 / 111_320...home.latitude + 2_600 / 111_320).contains($0.latitude) }
        #expect(RouteLearner.lesson(from: broken, to: work) == nil)
        #expect(RouteLearner.lesson(from: [], to: work) == nil)
    }

    @Test("Un salto del GPS no ensucia la ruta")
    func jump() throws {
        var points = trace()
        let middle = points[200]
        let far = offset(middle.coordinate, north: 0, east: 9_000)
        points.insert(TracePoint(latitude: far.latitude, longitude: far.longitude, time: middle.time + 0.5), at: 201)
        let lesson = try #require(RouteLearner.lesson(from: points, to: work))
        #expect(abs((Geometry.alongs(lesson.path).last ?? 0) - 5_000) < 200)
    }

    @Test("Cuenta paradas hasta el cuarto viaje, y no el semáforo que tocó una vez")
    func stops() throws {
        let usual = [1_000.0, 2_200, 4_000]
        #expect(try route(rides: [usual, usual, usual]).stopAlongs.isEmpty)
        let learned = try route(rides: [usual, usual + [3_400], [1_000, 2_200], usual])
        #expect(learned.stopAlongs.count == 3)
        for (found, real) in zip(learned.stopAlongs, usual) { #expect(abs(found - real) < 60) }
    }

    @Test("Reconoce el mismo camión, el de regreso y uno que va por otra calle")
    func matching() throws {
        let path = try #require(RouteLearner.lesson(from: trace(), to: work)).path
        #expect(RouteLearner.match(path, with: path) == .same)
        #expect(RouteLearner.match(path.reversed(), with: path) == .other)
        let half = Geometry.slice(path, alongs: Geometry.alongs(path), from: 2_000, to: 4_990)
        #expect(RouteLearner.match(half, with: path) == .part)
        #expect(RouteLearner.match(path, with: half) == .longer)
        let detour = [home, offset(home, north: 0, east: 2_000), work].map { RouteCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
        #expect(RouteLearner.match(detour, with: path) == .other)
    }

    // MARK: Usarla

    @Test("Sin paradas conocidas avisa por minutos, al ritmo que se aprendió")
    func byMinutes() throws {
        let route = try route(rides: [[]])
        let journey = try #require(route.journey(from: home, to: work)), leg = journey.first
        #expect(!journey.countsStops)
        // 8 m/s son 480 m por minuto.
        #expect(abs(leg.metersPerMinute - 480) < 30)
        #expect(abs(leg.wakeDistance(minutesBefore: 5) - 2_400) < 150)
        #expect(abs((leg.timeLeft(from: onRoute(2_600)) ?? 0) - 300) < 30)
        #expect(route.journey(from: work, to: home) == nil, "De regreso es otra ruta")
        #expect(route.journey(from: offset(home, north: 0, east: -3_000), to: work) == nil)
    }

    @Test("Si lo último va más rápido, el aviso se adelanta en vez de atrasarse")
    func fastEnding() {
        let ride = LearnedRoute.Ride(date: start, meters: 5_000, seconds: 1_200, endPace: 600, halts: [], gap: 10)
        let route = LearnedRoute(id: UUID(), name: "", color: .verde, destination: destination, path: [], rides: [ride])
        #expect(route.metersPerMinute == 600)
    }

    @Test("Ya en el camión, el viaje empieza donde estás")
    func alreadyAboard() throws {
        let route = try route(rides: [[]])
        let leg = try #require(route.journey(from: onRoute(2_000), to: work)).first
        #expect(leg.walkToBoard < 60)
        #expect(abs((leg.rideAlongs.last ?? 0) - 3_000) < 100)
    }

    @Test("Los viajes guardados antes de esta versión se siguen leyendo")
    func decodesOldLeg() throws {
        let leg = try #require(try route(rides: [[]]).journey(from: home, to: work)).first
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(leg)) as? [String: Any])
        json["learned"] = nil
        let old = try JSONDecoder().decode(RouteOption.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.learned == nil)
    }

    // MARK: El viaje completo

    /// Un viaje de verdad, posición por posición, hasta que suena.
    private func travel(_ environment: TestEnvironment, _ viewModel: MapDashboardViewModel, halts: [Double] = [],
                        after begin: Date) async {
        environment.location.lastKnownCoordinate = home
        viewModel.updateDestination(destination)
        await waitUntil { viewModel.hasSearchedJourneys }
        viewModel.activateTrip()
        for point in trace(halts: halts) {
            let place = CLLocation(latitude: point.latitude, longitude: point.longitude)
            environment.location.distanceToDestination = place.distance(from: CLLocation(latitude: work.latitude, longitude: work.longitude))
            environment.location.simulateLocation(CLLocation(
                coordinate: point.coordinate, altitude: 0, horizontalAccuracy: 8, verticalAccuracy: 8, course: 0,
                speed: 8, timestamp: begin + point.time.timeIntervalSince(start)))
            if viewModel.tripUIState == .finished { viewModel.completeArrival() }
        }
    }

    @Test("Cuatro viajes: la aprende, la usa para avisar y al final cuenta paradas")
    func fourTrips() async throws {
        let environment = TestEnvironment(), viewModel = environment.makeViewModel()
        viewModel.settings.travelMode = .transit
        let halts = [1_000.0, 2_200, 4_000]

        await travel(environment, viewModel, halts: halts, after: start)
        let route = try #require(viewModel.learning.routes.first)
        #expect(viewModel.learning.question == .name(route.id))
        #expect(!viewModel.isTripActive && viewModel.arrival != nil)
        viewModel.learning.rename(route.id, to: " Ruta 12 ", color: .azul)
        viewModel.learning.answered()

        for day in 1...3 {
            await travel(environment, viewModel, halts: halts, after: start + Double(day) * 86_400)
            #expect(viewModel.learning.routes.count == 1, "Es el mismo camión")
        }
        let learned = try #require(viewModel.learning.routes.first)
        #expect(learned.name == "Ruta 12" && learned.color == .azul)
        #expect(learned.rides.count == 4 && learned.stopAlongs.count == 3)
        #expect(viewModel.learning.question == .stops(route.id))
        viewModel.useLearnedStops(route.id, true)
        viewModel.learning.answered()

        // El quinto viaje ya cuenta paradas y no vuelve a grabar.
        environment.location.lastKnownCoordinate = home
        viewModel.updateDestination(destination)
        await waitUntil { viewModel.selectedJourney != nil }
        #expect(viewModel.selectedJourney?.learned?.route == route.id)
        #expect(viewModel.wakesByStops)
        viewModel.activateTrip()
        #expect(!viewModel.learning.isRecording && !environment.location.recordsRoute)
        #expect(environment.learnedRoutes.routes == viewModel.learning.routes)
    }

    @Test("El segundo viaje suena a los minutos elegidos, según lo que tardó el primero")
    func secondTripWakes() async throws {
        let environment = TestEnvironment(), viewModel = environment.makeViewModel()
        viewModel.settings.travelMode = .transit
        await travel(environment, viewModel, after: start)
        viewModel.learning.answered()
        viewModel.finishArrival()

        environment.location.lastKnownCoordinate = home
        viewModel.updateDestination(destination)
        await waitUntil { viewModel.selectedJourney != nil }
        viewModel.activateTrip()
        #expect(viewModel.learning.isRecording && environment.location.recordsRoute)
        #expect(!viewModel.isStopCountExact && viewModel.stopsAhead == nil, "No presume paradas que no conoce")
        #expect(viewModel.tripInstruction(at: .now)?.title == "Espera tu camión")
        #expect(viewModel.tripInstruction(at: .now)?.detail == "Donde te subiste")
        var rang: Double?
        for meters in stride(from: 0.0, through: 5_000, by: 10) where rang == nil {
            let point = onRoute(meters)
            environment.location.distanceToDestination = Geometry.distance(point, work)
            environment.location.simulateLocation(CLLocation(coordinate: point, altitude: 0, horizontalAccuracy: 8,
                                                             verticalAccuracy: 8, course: 0, speed: 8, timestamp: .now))
            if viewModel.tripUIState == .finished { rang = meters }
        }
        // 5 min a 480 m por minuto: a los 2,600 m.
        #expect(abs(try #require(rang) - 2_600) < 200)
        #expect(viewModel.wakeTitle == "Te bajas en 5 min")
    }

    @Test("Si terminas antes, si va a pie o si lo apagas, no guarda nada")
    func doesNotLearn() async {
        let environment = TestEnvironment(), viewModel = environment.makeViewModel()
        viewModel.settings.travelMode = .transit
        viewModel.updateDestination(destination)
        viewModel.activateTrip()
        #expect(viewModel.learning.isRecording)
        viewModel.cancelTrip()
        #expect(!viewModel.learning.isRecording && !environment.location.recordsRoute)

        viewModel.settings.learnsRoutes = false
        viewModel.updateDestination(destination)
        viewModel.activateTrip()
        #expect(!viewModel.learning.isRecording)
        viewModel.cancelTrip()

        viewModel.settings.learnsRoutes = true
        viewModel.settings.travelMode = .walking
        viewModel.updateDestination(destination)
        viewModel.activateTrip()
        #expect(!viewModel.learning.isRecording)
        #expect(environment.learnedRoutes.routes.isEmpty && environment.learnedRoutes.trace == nil)
    }

    @Test("Si iOS cierra la app a medio viaje, sigue aprendiendo donde iba")
    func resumes() throws {
        let store = InMemoryLearnedRoutes(), points = trace()
        let first = RouteLearning(store: store)
        first.begin(to: destination)
        func feed(_ learning: RouteLearning, _ points: some Sequence<TracePoint>) {
            for point in points {
                learning.add(CLLocation(coordinate: point.coordinate, altitude: 0, horizontalAccuracy: 8,
                                        verticalAccuracy: 8, timestamp: point.time))
            }
        }
        feed(first, points.prefix(280))
        let second = RouteLearning(store: store)
        second.resume(to: destination)
        #expect(second.isRecording)
        feed(second, points.dropFirst(280))
        second.arrived()
        second.finish()
        #expect(second.routes.count == 1 && store.trace == nil)
        #expect(abs(second.routes[0].length - 5_000) < 200)
    }

    @Test("Si la cierra después de la alarma, se rescata al volver a abrir")
    func salvages() async {
        let environment = TestEnvironment()
        environment.learnedRoutes.trace = TraceInProgress(destination: destination, points: trace())
        #expect(environment.makeViewModel().learning.routes.count == 1)
        #expect(environment.learnedRoutes.trace == nil)

        // Ya aprendido y la app se cierra: al volver no se cuenta otra vez ni reaparece lo borrado.
        let again = environment.makeViewModel().learning
        #expect(again.routes.count == 1 && again.routes[0].rides.count == 1)
        let learning = RouteLearning(store: environment.learnedRoutes)
        learning.delete(learning.routes[0].id)
        learning.begin(to: destination)
        let points = trace()
        for (index, point) in points.enumerated() {
            if index == points.count - 80 { learning.arrived() }
            learning.add(CLLocation(coordinate: point.coordinate, altitude: 0, horizontalAccuracy: 8,
                                    verticalAccuracy: 8, timestamp: point.time))
        }
        #expect(learning.routes.count == 1 && environment.learnedRoutes.trace == nil)

        // A medio camino no: no se sabe por dónde seguía.
        environment.learnedRoutes.routes = []
        environment.learnedRoutes.trace = TraceInProgress(destination: destination, points: trace(to: 2_500))
        #expect(environment.makeViewModel().learning.routes.isEmpty)
    }

    @Test("Lo aprendido se guarda en el teléfono y se borra completo")
    func storage() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FileLearnedRouteStore(folder: folder)
        let route = try route(rides: [[1_000]])
        store.saveRoutes([route])
        #expect(store.loadRoutes() == [route])
        let learning = RouteLearning(store: store)
        learning.delete(route.id)
        #expect(store.loadRoutes().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test("Los letreros se leen: tinta sobre cada color", arguments: LearnedColor.allCases)
    func contrast(color: LearnedColor) {
        func luminance(_ hex: String) -> Double {
            let value = Int(hex, radix: 16) ?? 0
            let parts = [16, 8, 0].map { shift -> Double in
                let c = Double((value >> shift) & 0xFF) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        #expect((luminance(color.hex) + 0.05) / (luminance(LearnedColor.ink) + 0.05) >= 4.5)
    }
}
