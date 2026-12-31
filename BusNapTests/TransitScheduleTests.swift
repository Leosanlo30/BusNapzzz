//
//  TransitScheduleTests.swift
//  BusNapTests
//
//  Horarios programados: qué días valen, cada cuánto pasa, qué se dice y cómo
//  cambia la ruta que se sugiere cuando la espera cuenta.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

/// Hora de Mérida, sin importar dónde corran las pruebas.
private func merida(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 6) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Merida")!
    return calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}

/// Cada `gap` minutos entre dos horas del día.
private func every(_ gap: Int, from start: Int = 5 * 60, to end: Int = 22 * 60) -> [Int] {
    Array(stride(from: start, through: end, by: gap))
}

private let weekdays: [String: Any] = ["d": "1111100", "s": 20260101, "e": 20260630, "x": [[20260603, 2]]]
private let sundays: [String: Any] = ["d": "0000001", "s": 20260101, "e": 20271231, "x": [[20260603, 1]]]

/// R1 al este cada 30 min; R3, paralela y un poco más lejos, cada 6. El 2 de junio
/// de 2026 es martes.
private func network(r1: Int = 30, r3: Int = 6) throws -> TransitNetwork {
    try TransitNetwork(data: TransitFixture.json(
        schedules: [0: [(0, every(r1)), (1, every(60))], 2: [(0, every(r3))], 3: [(0, every(20))]],
        services: [weekdays, sundays]))
}

struct TransitScheduleTests {

    @Test("Un día de servicio se cuenta con la hora de Mérida")
    func serviceDay() {
        let day = ServiceDay(containing: merida(2, 23, 59))
        #expect(day.number == 20260602)
        #expect(day.weekday == 1)
        #expect(ServiceDay(containing: merida(2, 23, 59), adding: 1).number == 20260603)
    }

    @Test("El servicio respeta días, vigencia y excepciones")
    func services() throws {
        let network = try network()
        #expect(network.services(on: ServiceDay(containing: merida(2, 12))) == [0])
        // El miércoles 3 se quitó el servicio normal y se agregó el de domingo.
        #expect(network.services(on: ServiceDay(containing: merida(3, 12))) == [1])
        #expect(network.services(on: ServiceDay(containing: merida(6, 12))).isEmpty)
        #expect(network.services(on: ServiceDay(containing: merida(1, 12, month: 7))).isEmpty)
    }

    @Test("Los pasos por tu parada salen de la salida y el ritmo")
    func passes() throws {
        let network = try network()
        let table = try #require(Timetable(network, at: merida(2, 12, 1)))
        // De Parada B (2 min después de salir) a Parada E (8 min después).
        let times = table.stopTimes(route: 0, from: 1, to: 4)

        #expect(times.passes.first == .init(board: merida(2, 12, 2), alight: merida(2, 12, 8)))
        #expect(times.passes.last?.board == merida(2, 22, 2))
        // El miércoles solo hay salidas sueltas: no se promete hora.
        #expect(times.firstTomorrow == nil)
        #expect(times.headway(at: merida(2, 12, 1)) == 30)
        // De regreso no hay horarios de E a B: ese sentido no tiene salidas.
        #expect(table.stopTimes(route: 0, from: 4, to: 1).passes.isEmpty)
    }

    @Test("Vencida la temporada no se inventan horarios, aunque queden salidas sueltas")
    func expired() throws {
        let network = try network()
        // El domingo trae 18 salidas de más de 200: no es un día completo.
        #expect(Timetable(network, at: merida(7, 12)) == nil)
        #expect(Timetable(network, at: merida(1, 12, month: 7)) == nil)
        let journeys = RoutePlanner.journeys(from: TransitFixture.coordinate(0), to: TransitFixture.coordinate(4),
                                             in: network, at: merida(1, 12, month: 7))
        #expect(journeys.first?.first.times == nil)
        #expect(!journeys.isEmpty)
    }

    @Test("Dos camiones juntos y un hueco cuentan como espera larga")
    func irregularHeadway() {
        let minutes: [Double] = [1, 2, 21, 22, 41, 42]
        let headway = StopTimes.headway(minutes.map { $0 * 60 }, at: 0) ?? 0
        #expect((17...19).contains(headway / 60))
    }

    @Test("Antes del primer camión se espera lo que falta, no media frecuencia")
    func waitBeforeService() {
        let times = [300, 310, 320].map { Double($0 * 60) }
        #expect(StopTimes.wait(times, arriving: 240 * 60) == 3600)
        #expect(StopTimes.wait(times, arriving: 299 * 60) == 300)
        #expect(StopTimes.wait(times, arriving: 321 * 60) == nil)
    }

    @Test("Lo que se dice según la hora")
    func lines() {
        func times(_ boards: [Date], tomorrow: Date? = nil) -> StopTimes {
            StopTimes(passes: boards.map { .init(board: $0, alight: $0.addingTimeInterval(600)) }, firstTomorrow: tomorrow)
        }
        let day = every(9, from: 0, to: 600).map { merida(2, 12).addingTimeInterval(Double($0) * 60) }
        let clock = StopTimes.clock
        #expect(times(day).line(arriving: merida(2, 12, 1)) == "Cada 9 min · Horario \(clock(merida(2, 12, 9)))")

        let night = [0, 10, 20].map { merida(2, 21, $0) }
        #expect(times(night).line(arriving: merida(2, 20, 58)) == "Cada 10 min · Último \(clock(merida(2, 21, 20)))")
        #expect(times(night).line(arriving: merida(2, 21, 15)) == "Último \(clock(merida(2, 21, 20)))")
        #expect(times(night, tomorrow: merida(3, 5, 11)).line(arriving: merida(2, 21, 30))
                == "Hoy ya no pasa · Mañana \(clock(merida(3, 5, 11)))")
        #expect(times(night).line(arriving: merida(2, 21, 30)) == "Hoy ya no pasa")
        // Falta mucho para el primero: decir la frecuencia engañaría.
        #expect(times(day).line(arriving: merida(2, 10)) == "Horario \(clock(merida(2, 12)))")
    }

    // MARK: Qué ruta sugerir

    private let origin = TransitFixture.coordinate(0, north: 60)
    private let destination = TransitFixture.coordinate(4, north: 60)

    @Test("Con la espera contada, gana la que pasa seguido aunque se camine un poco más")
    func frequentRouteWins() throws {
        let network = try network()
        let without = RoutePlanner.journeys(from: origin, to: destination, in: network)
        #expect(without.map(\.routeNames) == ["R1", "R3"])

        let search = RoutePlanner.search(from: origin, to: destination, in: network, at: merida(2, 12))
        #expect(search.journeys.map(\.routeNames) == ["R3", "R1"])
        #expect(search.journeys[0].advantage(over: search.journeys, at: merida(2, 12)) == "Más rápida")
        #expect(search.journeys[1].advantage(over: search.journeys, at: merida(2, 12)) == "Caminas menos")
        #expect(!search.nearby.isEmpty)
    }

    @Test("Una ruta que hoy ya no pasa no se sugiere si hay otra; si no hay otra, se dice")
    func endedRoute() throws {
        let data = TransitFixture.json(schedules: [0: [(0, every(5, to: 23 * 60))], 2: [(0, every(5, to: 20 * 60))]],
                                       services: [weekdays])
        let network = try TransitNetwork(data: data)
        #expect(RoutePlanner.journeys(from: origin, to: destination, in: network, at: merida(1, 21)).map(\.routeNames) == ["R1"])
        let late = RoutePlanner.journeys(from: origin, to: destination, in: network, at: merida(1, 23, 40))
        #expect(late.count == 2)
        #expect(late[0].first.times?.line(arriving: merida(1, 23, 40)).hasPrefix("Hoy ya no pasa · Mañana") == true)
        #expect(late.allSatisfy { $0.isOver(leavingAt: merida(1, 23, 40)) }, "Sin camión no se dice a qué hora llegas")
        let noon = RoutePlanner.journeys(from: origin, to: destination, in: network, at: merida(1, 12))
        #expect(!noon.isEmpty && noon.allSatisfy { !$0.isOver(leavingAt: merida(1, 12)) })
    }

    @Test("La caminata real decide los minutos y qué camión alcanzas")
    func realWalk() throws {
        let journey = try #require(RoutePlanner.journeys(from: origin, to: destination, in: network(), at: merida(2, 12, 5))
            .first { $0.routeNames == "R1" })
        // 1,500 m con vueltas: 20 minutos, aunque en línea recta estés cerca.
        let bend = [(0.0, 0.0), (750.0, 0.0), (0.0, 0.0)].map {
            RouteCoordinate(latitude: 21 + $0.0 / 111_320, longitude: -89.62 + $0.1)
        }
        let measured = journey.measured(with: [bend, []])
        #expect(measured.first.walkMinutesToBoard == 20 || measured.first.walkMinutesToBoard == 21)
        #expect(measured.walkMinutes >= 20 && journey.walkMinutes < 5)
        let plan = measured.plan(leavingAt: merida(2, 12, 5))[0]
        #expect(abs(plan.reach.timeIntervalSince(merida(2, 12, 25))) < 5)
        #expect((plan.pass?.board ?? .distantPast) >= plan.reach, "No se enseña un camión que no alcanzas")
        #expect(journey.measured(with: []) == journey)
    }

    /// A pie todo el camino va punteado; en camión, solo hasta la parada.
    @Test func walkedStretchesAreDotted() {
        func step(_ id: Int, _ kind: JourneyStep.Kind) -> JourneyStep { .init(id: id, kind: kind, title: "") }
        let onFoot = [step(0, .walk), step(1, .alarm), step(2, .arrive)]
        #expect((0...1).allSatisfy { JourneyStep.isWalked(after: $0, in: onFoot) })
        let byBus = [step(0, .walk), step(1, .ride(.bus)), step(2, .alarm), step(3, .arrive)]
        #expect((0...2).map { JourneyStep.isWalked(after: $0, in: byBus) } == [true, false, false])
        let byCar = [step(0, .ride(.car)), step(1, .alarm), step(2, .arrive)]
        #expect(!(0...1).contains { JourneyStep.isWalked(after: $0, in: byCar) })
    }

    @Test("Los pasos llevan la hora solo donde se sabe")
    func timelineSteps() throws {
        let now = merida(2, 12, 5), alarm = merida(2, 13), arrival = merida(2, 13, 5)
        let network = try network()
        let direct = try #require(RoutePlanner.journeys(from: origin, to: destination, in: network, at: now).first)
        let steps = JourneyStep.steps(for: direct, leavingAt: now, alarm: alarm, arrival: arrival,
                                      verb: "Te despierto", lead: "2 paradas antes")
        #expect(steps.map(\.title) == ["Camina", "Toma la \(direct.first.route.name)", "Te despierto", "Bajas"])
        #expect(steps[0].time == nil, "A qué hora salir no se puede asegurar")
        #expect(steps.dropFirst().allSatisfy { $0.time != nil })
        #expect(steps.map(\.isScheduled) == [false, true, false, false])

        let far = CLLocationCoordinate2D(latitude: 21.0125, longitude: TransitFixture.lon(5))
        let transfer = try #require(RoutePlanner.journeys(from: origin, to: far, in: network, at: now).first)
        let long = JourneyStep.steps(for: transfer, leavingAt: now, alarm: alarm, arrival: arrival,
                                     verb: "Te despierto", lead: "2 paradas antes")
        #expect(long.map(\.title) == ["Camina", "Toma la R1", "Cambia a la R2", "Te despierto", "Bajas"])
        #expect(long[2].time == nil && long[3].time == nil, "Con cambio suena más de una vez")
        #expect(long[3].subtitle == "2 paradas antes de cada bajada")

        // Sin horarios no se inventa ninguna hora.
        let plain = JourneyStep.steps(for: RoutePlanner.journeys(from: origin, to: destination, in: network)[0],
                                      leavingAt: now, alarm: nil, arrival: nil, verb: "Te despierto", lead: "")
        #expect(plain[0].title == "Camina" && plain.allSatisfy { $0.time == nil })
    }

    @Test("La campana cae sobre la ruta, a los metros que faltan")
    func pointOnRoute() throws {
        let leg = try #require(RoutePlanner.journeys(from: origin, to: destination, in: network()).first).first
        let end = try #require(leg.ridePath.last).coordinate
        #expect(abs(Geometry.distance(leg.coordinate(metersLeft: 500), end) - 500) < 5)
        #expect(Geometry.distance(leg.coordinate(metersLeft: 0), end) < 1)
        #expect(Geometry.distance(leg.coordinate(metersLeft: 1e6), try #require(leg.ridePath.first).coordinate) < 1)
    }

    @Test("Con un cambio, el segundo camión es el que alcanzas al bajar del primero")
    func transferPlan() throws {
        let network = try network()
        let far = CLLocationCoordinate2D(latitude: 21.0125, longitude: TransitFixture.lon(5))
        let journey = try #require(RoutePlanner.journeys(from: origin, to: far, in: network, at: merida(2, 12, 5)).first)
        #expect(journey.routeNames == "R1 + R2")
        let plan = journey.plan(leavingAt: merida(2, 12, 5))
        #expect(plan[0].pass?.board == merida(2, 12, 30))
        // Llega a F 12:40 y la R2 sale de ahí a las 12:40.
        #expect(plan[1].reach == plan[0].pass?.alight.addingTimeInterval(journey.legs[1].walkToBoard * 1.3 / 75 * 60))
        #expect((plan[1].pass?.board ?? .distantPast) >= plan[1].reach)
    }

    @Test("Un viaje guardado antes de los horarios se sigue leyendo")
    func oldTripDecodes() throws {
        let journey = RoutePlanner.journeys(from: origin, to: destination, in: try network(), at: merida(2, 12))[0]
        let data = try JSONEncoder().encode(journey)
        #expect(try JSONDecoder().decode(Journey.self, from: data) == journey)

        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var legs = try #require(object["legs"] as? [[String: Any]])
        legs[0]["times"] = nil
        object["legs"] = legs
        let old = try JSONDecoder().decode(Journey.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.first.times == nil)
    }

    @Test("El paquete de la app trae horarios creíbles de Mérida")
    func bundled() throws {
        let url = try #require(Bundle.main.url(forResource: "rutas_merida", withExtension: "json"))
        let network = try TransitNetwork(data: Data(contentsOf: url))
        // El primer mediodía entre semana con el servicio completo, sea cual sea la temporada.
        let season = try #require(network.services.filter { $0.weekdays.prefix(5).allSatisfy(\.self) }.map(\.start).max())
        let first = DateComponents(year: season / 10_000, month: season / 100 % 100, day: season % 100, hour: 12)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Merida")!
        let start = try #require(calendar.date(from: first))
        let monday = try #require((0..<7).map { start.addingTimeInterval(Double($0) * 86_400) }.first {
            let day = ServiceDay(containing: $0)
            return day.weekday < 5 && network.hasTimetable(for: day)
        })
        let table = try #require(Timetable(network, at: monday))
        var gaps: [Int] = []
        for pattern in network.patterns where !pattern.departures.isEmpty {
            let times = table.stopTimes(route: pattern.route, from: pattern.stops[0], to: pattern.stops[pattern.stops.count - 1])
            #expect(times.passes.allSatisfy { $0.alight > $0.board })
            if let gap = times.headway(at: monday) { gaps.append(gap) }
        }
        gaps.sort()
        #expect(gaps.count > 150)
        #expect((10...30).contains(gaps[gaps.count / 2]))
    }
}

/// Un paso a la vez: camina, espera, duerme.
struct TripStepTests {
    private func leg() throws -> RouteOption {
        try #require(RoutePlanner.options(from: TransitFixture.coordinate(0, north: -300), to: TransitFixture.coordinate(5),
                                          in: TransitFixture.network).first)
    }
    private func onRoute(_ meters: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 21.0, longitude: TransitFixture.lonA + meters / (111_320 * cos(21.0 * .pi / 180)))
    }

    @Test("Lejos de la parada se camina; en ella se espera")
    func walkThenWait() throws {
        let leg = try leg()
        #expect(TripStep.current(leg, at: TransitFixture.coordinate(0, north: -300), speed: 1.2, aboard: false) == .walk(minutes: 6))
        #expect(TripStep.current(leg, at: onRoute(0), speed: 0, aboard: false) == .wait)
    }

    @Test("Caminar por la calle del camión no es ir en él; a velocidad de camión, sí")
    func walkingAlongTheRoute() throws {
        let leg = try leg()
        guard case .walk = TripStep.current(leg, at: onRoute(200), speed: 1.3, aboard: false) else {
            Issue.record("caminando por la ruta debe seguir siendo caminar"); return
        }
        #expect(TripStep.current(leg, at: onRoute(200), speed: 8, aboard: false) == .ride)
        #expect(TripStep.current(leg, at: onRoute(200), speed: -1, aboard: false) == .ride)
    }

    @Test("Un semáforo o un desvío no te bajan del camión; volver a la parada, sí")
    func staysAboard() throws {
        let leg = try leg()
        #expect(TripStep.current(leg, at: onRoute(900), speed: 0, aboard: true) == .ride)
        #expect(TripStep.current(leg, at: TransitFixture.coordinate(2, north: 400), speed: 6, aboard: true) == .ride)
        #expect(TripStep.current(leg, at: onRoute(10), speed: 0, aboard: true) == .wait)
        // La app se reabrió con el camión parado a 900 m: a pie no llegaste ahí.
        #expect(TripStep.current(leg, at: onRoute(900), speed: 0, aboard: false) == .ride)
    }

    @Test("Después de la alarma del cambio, primero hay que bajarse")
    func leaving() throws {
        let leg = try leg()
        #expect(TripStep.leaving(leg, at: onRoute(1_300)) == .getOff(stops: 2))
        #expect(TripStep.leaving(leg, at: onRoute(2_060)) == nil)
        #expect(TripStep.getOff(stops: 1).title(leg) == "Bájate en la siguiente")
    }

    @Test("La barra avanza con tu posición: camina, duerme y baja")
    func stages() throws {
        let leg = try leg()
        let wake: (RouteOption) -> CLLocationDistance = { $0.wakeDistance(stopsBefore: 2) }
        func stage(_ step: TripStep, _ coordinate: CLLocationCoordinate2D, leaving: RouteOption? = nil) -> TripStage {
            .current(step, on: leg, leaving: leaving, at: coordinate, wake: wake)
        }
        #expect(stage(.walk(minutes: 6), TransitFixture.coordinate(0, north: -300)) == TripStage(.walk, 0))
        #expect(abs(stage(.walk(minutes: 3), TransitFixture.coordinate(0, north: -150)).fraction - 0.5) <= 0.021)
        // Más lejos de donde empezó, no va para atrás.
        #expect(stage(.walk(minutes: 9), TransitFixture.coordinate(0, north: -500)).fraction == 0)
        #expect(stage(.wait, onRoute(0)) == TripStage(.wait, 0))

        let ride = (leg.rideAlongs.last ?? 0) - wake(leg)
        #expect(abs(stage(.ride, onRoute(ride / 2)).fraction - 0.5) <= 0.02)
        #expect(stage(.ride, onRoute(ride)).fraction == 1, "Llena justo donde suena")
        #expect(stage(.getOff(stops: 1), onRoute(ride + wake(leg) / 2), leaving: leg).kind == .getOff)
    }

    @Test("La espera se mide contra el horario")
    func waiting() {
        let start = merida(2, 12), board = merida(2, 12, 10)
        #expect(TripStage.waiting(since: start, until: board, at: merida(2, 12, 5)) == TripStage(.wait, 0.5))
        #expect(TripStage.waiting(since: start, until: board, at: merida(2, 12, 14)).fraction == 1)
        #expect(TripStage.waiting(since: start, until: start, at: start).fraction == 0)
    }

    @Test("Los textos dicen una sola cosa")
    func texts() throws {
        let leg = try leg()
        #expect(TripStep.walk(minutes: 3).title(leg) == "Camina a tu parada")
        #expect(TripStep.wait.title(leg) == "Espera la R1")
        #expect(TripStep.wait.detail(leg, place: "Casa", at: .now) == "En Parada A")
        #expect(TripStep.ride.title(leg) == "Ya puedes dormir")
        #expect(TripStep.ride.detail(leg, place: "Casa", at: .now) == "Bajas en Casa")
        #expect(TripStep.getOff(stops: 1).detail(leg, place: "Casa", at: .now) == "Luego toma la R1")
    }
}

struct FastestFirstTests {
    @Test("A pie nunca dice que ya puedes dormir")
    func onFootYouAreAwake() {
        #expect(TripStep.calmTitle(onFoot: true, isApproaching: false) == "Sigue caminando")
        #expect(TripStep.calmTitle(onFoot: false, isApproaching: false) == "Ya puedes dormir")
        #expect(TripStep.calmTitle(onFoot: true, isApproaching: true) == "Ya casi llegas")
    }

    @Test("Las rutas van de la que llega primero a la que llega al último, y la más rápida nunca falta")
    func order() throws {
        let now = merida(2, 12)
        func journey(_ id: String, arriving minutes: Double?) throws -> Journey {
            let leg = try #require(RoutePlanner.journeys(from: TransitFixture.coordinate(0), to: TransitFixture.coordinate(4),
                                                         in: TransitFixture.network).first).first
            let times = minutes.map { arrival in
                StopTimes(passes: [.init(board: now.addingTimeInterval(120), alight: now.addingTimeInterval(arrival * 60))],
                          firstTomorrow: nil)
            }
            return Journey(legs: [RouteOption(id: id, route: leg.route, headsign: leg.headsign, board: leg.board,
                                              alight: leg.alight, walkToBoard: 0, walkFromAlight: leg.walkFromAlight,
                                              stopCount: leg.stopCount, ridePath: leg.ridePath, rideStops: leg.rideStops,
                                              rideStopAlongs: leg.rideStopAlongs, rideAlongs: leg.rideAlongs, times: times)])
        }
        let all = try [journey("a", arriving: 40), journey("b", arriving: nil), journey("c", arriving: 30),
                       journey("d", arriving: 20)]
        #expect(RoutePlanner.fastestFirst(all, limit: 4, at: now).map(\.id) == ["d", "c", "a", "b"])
        #expect(RoutePlanner.fastestFirst(all, limit: 2, at: now).map(\.id) == ["d", "a"])
        #expect(RoutePlanner.fastestFirst(all, limit: 2, at: nil).map(\.id) == ["a", "b"])
    }
}

struct RouteRevealTests {
    @Test("La ruta termina de dibujarse antes de que la capa se desvanezca")
    func timing() {
        #expect(RouteReveal(at: 0).drawn == 0)
        #expect(RouteReveal(at: 0.35).others == 1)
        #expect(RouteReveal(at: 0.35).checked < 1)
        #expect(RouteReveal(at: 1).checked == 1)
        #expect(RouteReveal(at: RouteReveal.complete).others == 0)
        #expect(RouteReveal(at: RouteReveal.complete).stops == 0)
        #expect(RouteReveal(at: RouteReveal.complete).drawn == 1)
        #expect(RouteReveal(at: RouteReveal.complete).opacity == 1)
        #expect(RouteReveal(at: RouteReveal.duration).opacity == 0)
    }

    @Test("Con transbordo, el segundo tramo empieza cuando termina el primero")
    func fractions() {
        #expect(RouteReveal.fractions(of: [300, 100], drawn: 0.375) == [0.5, 0])
        #expect(RouteReveal.fractions(of: [300, 100], drawn: 0.875) == [1, 0.5])
        #expect(RouteReveal.fractions(of: [300, 100], drawn: 1) == [1, 1])
        #expect(RouteReveal.fractions(of: [0], drawn: 1) == [0])
    }
}
