//
//  RouteLearning.swift
//  BusNap
//
//  "Enséñale tu ruta": anota por dónde pasa el camión mientras duermes y guarda
//  lo aprendido. No decide cuándo suena la alarma.
//

import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
final class RouteLearning {

    /// Lo que se pregunta al terminar un viaje.
    enum Question: Equatable, Identifiable {
        case name(UUID)
        case stops(UUID)

        var id: String {
            switch self {
            case .name(let id): "name-\(id)"
            case .stops(let id): "stops-\(id)"
            }
        }
    }

    private(set) var routes: [LearnedRoute]
    private(set) var isRecording = false
    private(set) var question: Question?
    /// Lo que lleva dibujado en este viaje; avanza cada 100 m para no redibujar de más.
    private(set) var trail: [RouteCoordinate] = []

    @ObservationIgnored private let store: LearnedRouteStoring
    @ObservationIgnored private var trace: TraceInProgress?
    @ObservationIgnored private var unsaved = 0
    /// Ya sonó: suena antes de llegar, así que falta lo último, hasta tu parada.
    @ObservationIgnored private var isArriving = false
    /// Lo que se guardó al llegar, para completarlo cuando te bajes.
    @ObservationIgnored private var lesson: (route: UUID, before: LearnedRoute?)?
    /// Tan cerca de tu parada ya se puede guardar.
    private static let atStop: CLLocationDistance = 150

    init(store: LearnedRouteStoring) {
        self.store = store
        routes = store.loadRoutes()
    }

    // MARK: - Durante el viaje

    func begin(to destination: Destination) {
        finish()
        trace = TraceInProgress(destination: destination)
        isRecording = true
    }

    /// iOS relanzó la app a medio viaje: sigue donde iba.
    func resume(to destination: Destination) {
        guard let saved = store.loadTrace(), saved.destination.isSamePlace(as: destination) else {
            store.saveTrace(nil)
            return
        }
        trace = saved
        trail = RouteLearner.simplify(saved.points.map(\.place))
        isRecording = true
    }

    func add(_ location: CLLocation) {
        guard isRecording, location.horizontalAccuracy >= 0, location.horizontalAccuracy <= RouteLearner.maxError else { return }
        let point = TracePoint(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                               time: location.timestamp)
        trace?.points.append(point)
        if trail.last.map({ Geometry.distance($0.coordinate, point.coordinate) >= 100 }) ?? true { trail.append(point.place) }
        unsaved += 1
        // Ya aprendido, no se guarda más: al reabrir se contaría dos veces el mismo viaje.
        if unsaved >= 40, lesson == nil { unsaved = 0; store.saveTrace(trace) }
        if isArriving, lesson == nil, let trace,
           Geometry.distance(point.coordinate, trace.destination.coordinate) <= Self.atStop { learn() }
    }

    /// Sonó y respondiste: sigue anotando hasta tu parada.
    func arrived() {
        guard isRecording else { return }
        isArriving = true
        store.saveTrace(trace)
    }

    /// iOS cerró la app después de la alarma: se rescata lo que alcanzó a anotar.
    func salvage() {
        guard let saved = store.loadTrace() else { return }
        trace = saved
        learn()
        stop()
    }

    private func learn() {
        guard let trace else { return }
        guard let new = RouteLearner.lesson(from: trace.points, to: trace.destination.coordinate) else { return }
        if let index = routes.firstIndex(where: { RouteLearner.match(new.path, with: $0.path) != .other }) {
            let before = routes[index]
            guard let after = RouteLearner.add(new, to: before) else { return }
            lesson = (before.id, before)
            routes[index] = after
            if !after.askedStops, !after.stopAlongs.isEmpty { question = .stops(after.id) }
        } else {
            let route = LearnedRoute(id: UUID(), name: LearnedRoute.unnamed, color: nextColor, destination: trace.destination,
                                     path: new.path, rides: [new.ride])
            lesson = (route.id, nil)
            routes.append(route)
            question = .name(route.id)
        }
        store.saveRoutes(routes)
        store.saveTrace(nil)
    }

    /// Ya te bajaste: se guarda completo.
    func finish() {
        defer { stop() }
        guard let lesson else {
            if isArriving { learn() }
            return
        }
        guard let trace, let index = routes.firstIndex(where: { $0.id == lesson.route }),
              let new = RouteLearner.lesson(from: trace.points, to: trace.destination.coordinate) else { return }
        if let before = lesson.before {
            // El nombre y el color pudieron cambiar mientras tanto.
            guard let after = RouteLearner.add(new, to: before) else { return }
            routes[index].path = after.path
            routes[index].rides = after.rides
        } else {
            routes[index].path = new.path
            routes[index].rides = [new.ride]
        }
        store.saveRoutes(routes)
    }

    /// Terminaste el viaje antes de llegar: no se aprende.
    func cancel() {
        guard !isArriving else { return }
        stop()
    }

    private func stop() {
        isRecording = false
        isArriving = false
        lesson = nil
        trace = nil
        unsaved = 0
        if !trail.isEmpty { trail = [] }
        store.saveTrace(nil)
    }

    // MARK: - Lo aprendido

    /// Tus rutas que sirven para este viaje, la más usada primero.
    func journeys(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) -> [Journey] {
        routes.sorted { $0.rides.count > $1.rides.count }.compactMap { $0.journey(from: origin, to: destination) }
    }

    func route(_ id: UUID) -> LearnedRoute? { routes.first { $0.id == id } }

    func rename(_ id: UUID, to name: String, color: LearnedColor) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        update(id) {
            if !name.isEmpty { $0.name = String(name.prefix(20)) }
            $0.color = color
        }
    }

    func useStops(_ id: UUID, _ uses: Bool) {
        update(id) {
            $0.usesStops = uses
            $0.askedStops = true
        }
    }

    func delete(_ id: UUID) {
        routes.removeAll { $0.id == id }
        if question == .name(id) || question == .stops(id) { question = nil }
        store.saveRoutes(routes)
    }

    func answered() { question = nil }

    private func update(_ id: UUID, _ change: (inout LearnedRoute) -> Void) {
        guard let index = routes.firstIndex(where: { $0.id == id }) else { return }
        change(&routes[index])
        store.saveRoutes(routes)
    }

    /// Un color que no se repita, mientras alcancen.
    private var nextColor: LearnedColor {
        LearnedColor.allCases.first { color in !routes.contains { $0.color == color } } ?? .verde
    }

    #if DEBUG
    /// Solo para capturas: en memoria, sin tocar lo guardado.
    func demo(_ routes: [LearnedRoute], question: Question? = nil) {
        self.routes = routes
        self.question = question
    }
    #endif
}
