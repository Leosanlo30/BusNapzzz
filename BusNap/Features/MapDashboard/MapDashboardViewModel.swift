//
//  MapDashboardViewModel.swift
//  BusNap
//
//  Created by Leonardo Ariel San Martin Lopez  on 08/07/26.
//

import OSLog
import Foundation
import SwiftUI
import Observation
import CoreLocation
import MapKit

// MARK: - MapDashboardViewModel

/// ViewModel central de la pantalla del mapa.
///
/// Coordina la búsqueda de lugares, los favoritos y recientes, el ciclo de vida
/// del viaje (delegado en ``TripEngine``) y el GPS adaptativo.
@MainActor
@Observable
final class MapDashboardViewModel {

    // MARK: - UI State

    /// Whether the trip timer is in a paused state (pausa la actualización del ETA).
    var isPaused: Bool = false

    /// La hoja solo existe al elegir y preparar; el viaje y la llegada ocupan toda la pantalla.
    var isPlanning: Bool {
        arrival == nil && missedStop == nil && (tripUIState == .initial || tripUIState == .configuring)
    }

    /// Llegada recién confirmada al deslizar (B1). Mientras existe, no se vuelve al mapa.
    private(set) var arrival: Arrival?

    /// B19: pasó el plazo sin ninguna ubicación útil.
    private(set) var isGPSLost = false
    @ObservationIgnored private var gpsWatchdog: Task<Void, Never>?
    @ObservationIgnored private let gpsLostTimeout: Duration
    /// Plazo sin ubicación para avisar. Solo cuenta desde el inicio del viaje o
    /// desde un error de iOS: el filtro de distancia ya deja pasar minutos sin
    /// lecturas cuando el camión está parado, y eso no es perder el GPS.
    nonisolated static let gpsLostTimeout: Duration = .seconds(120)

    /// Hora del aviso de respaldo, para decirla en pantalla.
    var safetyNetDate: Date? { tripEngine.safetyNetDate }

    /// Alarma sonando o llegada en pantalla: el amanecer.
    var showsWakeScreen: Bool {
        tripUIState == .finished || arrival != nil || missedStop != nil
    }

    /// La alarma suena para bajarte a cambiar de camión, no en tu destino.
    var ringingTransfer: Transfer? { tripEngine.ringingTransfer }
    /// Camiones de los que ya te bajaste para cambiar.
    var transfersDone: Int { tripEngine.activeTrip?.transfersDone ?? 0 }

    // MARK: Aviso por paradas (ruta del Va y Ven)

    /// La ruta del viaje en curso o, al configurarlo, la elegida.
    private var wakeJourney: Journey? {
        if let journey = tripEngine.activeTrip?.journey ?? tripEngine.alarmedTrip?.journey { return journey }
        return settings.travelMode == .transit ? selectedJourney : nil
    }

    /// Con ruta del Va y Ven se avisa antes de cada bajada.
    var wakesOnRoute: Bool { wakeJourney != nil }
    /// Y se cuenta en paradas, salvo que en Ajustes se eligieran minutos.
    var wakesByStops: Bool { wakesOnRoute && !wakesByMinutes }

    /// Un viaje en curso conserva lo que tenía al empezar.
    private var wakesByMinutes: Bool {
        (tripEngine.activeTrip ?? tripEngine.alarmedTrip)?.wakesByMinutes ?? plansByMinutes
    }

    /// Una ruta recién aprendida no sabe dónde para el camión: va por minutos.
    private var plansByMinutes: Bool {
        settings.wakeUnit == .minutes || selectedJourney?.countsStops == false
    }

    /// A pie vas despierto: "Te aviso" en vez de "Te despierto".
    var isOnFoot: Bool {
        (tripEngine.activeTrip ?? tripEngine.alarmedTrip)?.isOnFoot ?? (settings.travelMode == .walking)
    }
    var wakeVerb: String { TripActivityAttributes.ContentState.wakeVerb(onFoot: isOnFoot) }

    /// "2 paradas antes" o "5 min antes", cuando aún no hay hora estimada.
    var alarmLeadShort: String {
        guard wakesByStops else { return String(localized: "\(leadTime.minutes) min antes") }
        return settings.stopsBefore == 1 ? String(localized: "1 parada antes") : String(localized: "\(settings.stopsBefore) paradas antes")
    }

    func updateStopsBefore(_ count: Int) {
        settings.stopsBefore = min(max(count, 1), 2)
    }

    /// Paradas que faltaban cuando sonó la alarma, si va por paradas.
    private(set) var wakeStopsLeft: Int?
    /// Lo mismo, con el aviso en minutos.
    private(set) var wakeMinutesLeft: Int?

    /// Posiciones recientes en movimiento, lejos de los camiones del plan.
    @ObservationIgnored private var offPlanTrack: [CLLocationCoordinate2D] = []
    @ObservationIgnored private var replanTask: Task<Void, Never>?
    @ObservationIgnored private var lastReplan: Date = .distantPast

    /// "Bájate en la siguiente" o "Te bajas en 2 paradas".
    var wakeTitle: String {
        if let minutes = wakeMinutesLeft, tripEngine.alarmedTrip?.journey?.countsStops == false {
            return String(localized: "Te bajas en \(minutes) min")
        }
        guard let left = wakeStopsLeft, left >= 2 else { return String(localized: "Bájate en la siguiente") }
        if let minutes = wakeMinutesLeft { return String(localized: "Te bajas en \(minutes) min") }
        return String(localized: "Te bajas en \(left) paradas")
    }

    // MARK: Te pasaste (B18)

    /// Parada que la persona pasó de largo después de deslizar.
    private(set) var missedStop: Destination?
    @ObservationIgnored private var overshootTrip: ActiveTrip?
    /// Lo más cerca que se ha estado de la parada desde que sonó.
    @ObservationIgnored private var overshootClosest: CLLocationDistance = .infinity
    @ObservationIgnored private var overshootTimer: Task<Void, Never>?
    @ObservationIgnored private let overshootWindow: Duration
    /// Minutos que se sigue mirando después de llegar a la parada.
    nonisolated static let overshootWindow: Duration = .seconds(180)
    /// Alejarse esto de la parada, más rápido que un camión en marcha (15 km/h), es pasarse.
    nonisolated static let overshootDistance: CLLocationDistance = 300
    nonisolated static let busSpeed: CLLocationSpeed = 15 / 3.6

    /// Viaje recién terminado que aún se puede deshacer.
    private(set) var undoableTrip: Destination?
    @ObservationIgnored private var undoTask: Task<Void, Never>?
    /// Segundos para deshacer "Terminar".
    static let undoWindow: Double = 6

    /// The text currently entered in the search bar.
    var searchText: String = "" {
        didSet {
            guard searchText != oldValue else { return }
            searchResults = []
            placeSearch.updateQuery(searchText, region: mapVisibleRegion)
            updateStopMatches()
        }
    }

    /// Paradas locales que coinciden con la búsqueda. Funcionan sin conexión.
    private(set) var stopMatches: [BusStop] = []

    /// Resultados de la última búsqueda completa (al pulsar "Buscar").
    var searchResults: [PlaceResult] = []

    /// Whether a full search or suggestion resolution is in flight.
    var isSearching: Bool = false

    // MARK: - Proximity

    /// Whether the user is within 500 m of the destination.
    var isApproachingStop: Bool = false

    /// The current distance from the user to the destination, in meters.
    var distanceToStop: CLLocationDistance? = nil

    /// Última posición conocida durante el viaje.
    private(set) var userCoordinate: CLLocationCoordinate2D?

    /// Distancia al destino en la primera lectura del viaje.
    private(set) var tripStartDistance: CLLocationDistance?

    /// Avance del viaje, de 0 a 1.
    var tripProgress: Double {
        guard let start = tripStartDistance, start > 0, let distance = distanceToStop else { return 0 }
        return min(max(1 - distance / start, 0), 1)
    }

    /// Punto del avance en el que suena la alarma.
    var alarmProgressMark: Double {
        guard let start = tripStartDistance ?? routeDistance, start > 0 else { return 0.5 }
        return min(max(1 - alarmRadius / start, 0), 1)
    }

    // MARK: - Map

    /// The last known visible region of the map.
    var mapVisibleRegion: MKCoordinateRegion? = nil

    /// Geometría de la ruta estimada hacia el destino.
    var routePath: [RouteCoordinate] = []

    // MARK: - Trip & Destination

    var tripUIState: TripUIState {
        TripUIState.from(engineState: tripEngine.state, isPaused: isPaused)
    }

    var alarmStatus: TripState { tripEngine.state }

    var selectedDestination: Destination? { tripEngine.currentDestination }

    var isTripActive: Bool { tripEngine.isMonitoring }

    /// The estimated travel time from the current location to the destination, in seconds.
    var simulatedETA: TimeInterval? = nil

    /// Distancia de la ruta estimada, en metros.
    var routeDistance: CLLocationDistance? = nil

    /// `true` si el tiempo estimado es aproximado (sin datos de transporte público en la zona).
    var isETAApproximate: Bool = false

    /// Momento en que se calculó `simulatedETA`, para mostrar la hora de llegada.
    var etaUpdatedAt: Date? = nil

    /// The user's configured lead time for the arrival alarm.
    var leadTime: AlertLeadTime = .fiveMinutes

    var isLoadingETA: Bool = false

    /// A user-facing error message, or `nil`.
    var errorMessage: String? = nil

    /// Si el error se resuelve abriendo la app Ajustes (permisos).
    var errorNeedsSettings: Bool = false

    var isOffline: Bool = false

    /// The user-editable display name for the current destination.
    var destinationName: String = ""

    var savedFavorites: [Destination] = []

    /// Últimos destinos a los que el usuario inició un viaje.
    var recentDestinations: [Destination] = []

    var notificationPermission: NotificationPermission = .notDetermined

    /// Preferencias del usuario (alarma y mapa).
    let settings: AppSettings

    /// Radio de la zona de alarma para el tiempo de aviso actual.
    var alarmRadius: CLLocationDistance {
        if let journey = wakeJourney {
            return wakesByMinutes ? journey.last.wakeDistance(minutesBefore: leadTime.minutes)
                                  : journey.last.wakeDistance(stopsBefore: settings.stopsBefore)
        }
        return TripEngine.alarmRadius(forLeadTimeMinutes: leadTime.minutes, mode: settings.travelMode)
    }

    /// Hora aproximada de la alarma.
    var estimatedAlarm: Date? {
        // Por paradas no hay una hora fija: depende de cuándo pase el camión.
        guard !wakesByStops else { return nil }
        if wakesOnRoute {
            // La siguiente bajada: con cambio de camión, primero suena el cambio.
            let leg = isTripActive ? tripEngine.activeTrip?.currentLeg : selectedJourney?.first
            let alight = isTripActive ? nextAlight : selectedJourney?.plan(leavingAt: .now).first?.pass?.alight
            guard let leg, let alight else { return nil }
            return alight.addingTimeInterval(-Double(leg.wakeMinutes(leadTime.minutes)) * 60)
        }
        return estimatedArrival?.addingTimeInterval(-leadTime.inSeconds)
    }

    /// Hora estimada de llegada. Con horarios programados, ya cuenta la espera.
    var estimatedArrival: Date? {
        if let scheduledArrival { return scheduledArrival }
        // De una ruta aprendida no se sabe a qué hora pasa: hay hora cuando ya vas en ella.
        if settings.travelMode == .transit, selectedJourney?.learned != nil { return nil }
        // Si el camión ya no pasa, una hora de llegada sería mentira.
        if settings.travelMode == .transit, !isTripActive, selectedJourney?.isOver(leavingAt: .now) == true { return nil }
        guard let eta = simulatedETA, let updatedAt = etaUpdatedAt else { return nil }
        return updatedAt.addingTimeInterval(eta)
    }

    private var scheduledArrival: Date? {
        guard settings.travelMode == .transit else { return nil }
        return isTripActive ? tripArrival : selectedJourney?.arrival(leavingAt: .now)
    }

    // MARK: Un paso a la vez

    /// Qué te toca hacer ahora; `nil` si el viaje no sigue una ruta del Va y Ven.
    private(set) var tripStep: TripStep?
    /// Llegada según el horario y lo que ya avanzaste.
    private var tripArrival: Date?
    /// La hora a la que llegabas cuando sonó. Con la alarma se apaga el GPS, y desde
    /// ahí `estimatedArrival` es la de un viaje que empezara en ese momento.
    private var ringingArrival: Date?
    /// Cuándo te bajas del camión que toca, en el cambio o en tu parada.
    private var nextAlight: Date?
    /// En qué tramo vas y cuánto llevas; `nil` si el viaje no sigue una ruta del Va y Ven.
    private(set) var tripStage: TripStage?
    /// Metros para que suene, ya cerca; `nil` si todavía falta.
    private(set) var metersToWake: CLLocationDistance?
    /// Qué parte del mapa va detrás del viaje.
    private(set) var tripFocus = TripFocus.route
    /// Desde cuándo esperas en la parada.
    private var waitingSince: Date?
    /// El camión que toca no es el último.
    var changesBus: Bool { stepLeg.map { $0.index + 1 < $0.journey.legs.count } ?? false }
    /// El tramo del camión en que ya vas.
    @ObservationIgnored private var aboardLeg: Int?
    /// El tramo para el que ya te bajaste del camión anterior.
    @ObservationIgnored private var changedForLeg: Int?

    /// El tramo que toca: el del camión en que vas o el que sigue.
    private var stepLeg: (leg: RouteOption, index: Int, journey: Journey)? {
        guard isTripActive, let trip = tripEngine.activeTrip, let journey = trip.journey else { return nil }
        let index = min(trip.transfersDone, journey.legs.count - 1)
        return (journey.legs[index], index, journey)
    }

    /// "Espera la R105" y lo que ayuda a hacerlo.
    func tripInstruction(at date: Date) -> (title: String, detail: String)? {
        guard let step = tripStep, let current = stepLeg else { return nil }
        let place = selectedDestination?.name ?? String(localized: "tu parada")
        guard step == .wait, let board = waitingPass(at: date)?.board else {
            return (step.title(current.leg), step.detail(current.leg, place: place, at: date))
        }
        return (step.title(current.leg), step.detail(current.leg, place: place, at: min(date, board)))
    }

    /// El camión que esperas. Unos minutos tarde sigue siendo el mismo, no el que sigue.
    private func waitingPass(at date: Date) -> StopTimes.Pass? {
        guard tripStep == .wait, let since = waitingSince else { return nil }
        return stepLeg?.leg.times?.next(after: max(since, date.addingTimeInterval(-Self.lateBus)))
    }
    private static let lateBus: TimeInterval = 5 * 60

    /// El tramo, con lo que llevas esperando a esa hora.
    func tripStage(at date: Date) -> TripStage? {
        guard tripStage?.kind == .wait, let since = waitingSince, let pass = waitingPass(at: date) else { return tripStage }
        return .waiting(since: since, until: pass.board, at: date)
    }

    /// La cifra de lo que haces ahora: "4" y "min a pie". `nil` si no hay una mejor
    /// que las paradas o la distancia que faltan.
    func tripFigure(at date: Date) -> (value: String, unit: String)? {
        switch tripStep {
        case .walk(let minutes)?: return ("\(minutes)", String(localized: "min a pie"))
        case .wait?:
            guard let board = waitingPass(at: date)?.board else { return nil }
            let minutes = Int((board.timeIntervalSince(date) / 60).rounded(.up))
            if minutes <= 0 { return (String(localized: "Ya"), String(localized: "debería llegar")) }
            if minutes > 60 {
                return (board.clockTime(), String(localized: "según el horario"))
            }
            return ("\(minutes)", String(localized: "min, según el horario"))
        case .getOff(let stops)?: return ("\(stops)", Self.stopsUnit(stops, changes: false))
        case .ride?:
            guard let metersToWake else { return nil }
            let parts = settings.formattedDistance(metersToWake).split(whereSeparator: \.isWhitespace)
            return (parts.first.map(String.init) ?? "", String(localized: "\(parts.dropFirst().joined(separator: " ")) para despertarte"))
        case nil: return nil
        }
    }

    /// "paradas para bajar" o, si sigue otro camión, "paradas para cambiar".
    static func stopsUnit(_ count: Int, changes: Bool) -> String {
        if changes { return count == 1 ? String(localized: "parada para cambiar") : String(localized: "paradas para cambiar") }
        return count == 1 ? String(localized: "parada para bajar") : String(localized: "paradas para bajar")
    }

    /// Metros antes de la bajada en que suena en ese camión.
    private func wakeDistance(_ leg: RouteOption) -> CLLocationDistance {
        guard let trip = tripEngine.activeTrip else { return 0 }
        return trip.wakesByMinutes ? leg.wakeDistance(minutesBefore: trip.leadTimeMinutes)
                                   : leg.wakeDistance(stopsBefore: trip.stopsBefore)
    }

    /// Desde aquí se cuenta en metros y el mapa se acerca.
    private static let nearWake: CLLocationDistance = 1_000

    private func updateStage(_ step: TripStep, leg: RouteOption, leaving previous: RouteOption?,
                             at coordinate: CLLocationCoordinate2D) {
        let stage = TripStage.current(step, on: leg, leaving: previous, at: coordinate, wake: wakeDistance)
        if stage != tripStage { tripStage = stage }
        if step != .wait { if waitingSince != nil { waitingSince = nil } } else if waitingSince == nil { waitingSince = .now }

        var meters: CLLocationDistance?
        if step == .ride {
            let left = leg.distanceLeft(from: coordinate) - wakeDistance(leg)
            // En un recorrido corto no todo es "ya casi".
            let ride = (leg.rideAlongs.last ?? 0) - wakeDistance(leg)
            if left <= min(Self.nearWake, ride * 0.4) {
                let size: CLLocationDistance = left > 200 ? 50 : 10
                meters = max(10, (left / size).rounded() * size)
            }
        }
        if meters != metersToWake { metersToWake = meters }

        let here = RouteCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        func point(_ stop: BusStop) -> RouteCoordinate { .init(latitude: stop.latitude, longitude: stop.longitude) }
        let focus: TripFocus = switch step {
        case .walk: .board(from: here, to: point(leg.board), route: leg.route)
        case .ride where meters != nil: .alight(from: here, to: point(leg.alight))
        default: .route
        }
        // Cada encuadre es otra imagen del mapa: solo al cambiar de tramo, no a cada paso.
        if focus.target != tripFocus.target { tripFocus = focus }
    }

    private func updateStep(at coordinate: CLLocationCoordinate2D, speed: CLLocationSpeed) {
        guard let current = stepLeg else { return clearStep() }
        let previous = current.index > 0 && changedForLeg != current.index ? current.journey.legs[current.index - 1] : nil
        let leaving = previous.flatMap { TripStep.leaving($0, at: coordinate) }
        if leaving == nil { changedForLeg = current.index }
        let streets = streetsLeft(current, from: coordinate)
        let step = leaving ?? TripStep.current(current.leg, at: coordinate, speed: speed, aboard: aboardLeg == current.index,
                                                     streets: streets)
        aboardLeg = step == .ride ? current.index : nil
        if step != tripStep { tripStep = step }
        updateStage(step, leg: current.leg, leaving: leaving == nil ? nil : previous, at: coordinate)
        updateTripWalks(step, from: coordinate)

        let rest = Array(current.journey.legs[(current.index + 1)...])
        let arrival: Date?
        let alight: Date?
        if step == .ride {
            alight = current.leg.timeLeft(from: coordinate).map { Date.now.addingTimeInterval($0) }
            arrival = rest.isEmpty ? alight : alight.flatMap { Journey(legs: rest).arrival(leavingAt: $0) }
        } else {
            let toBoard = Geometry.distance(coordinate, current.leg.board.coordinate)
            let journey = Journey(legs: [current.leg.walking(toBoard: toBoard, streets: streets)] + rest)
            alight = journey.plan(leavingAt: .now).first?.pass?.alight
            arrival = journey.arrival(leavingAt: .now)
        }
        if abs((alight ?? .distantPast).timeIntervalSince(nextAlight ?? .distantPast)) >= 45 { nextAlight = alight }
        // Por segundos no vale la pena volver a dibujar.
        if abs((arrival ?? .distantPast).timeIntervalSince(tripArrival ?? .distantPast)) >= 45 { tripArrival = arrival }
    }

    private func clearStep() {
        clearTripWalks()
        aboardLeg = nil
        changedForLeg = nil
        if tripStep != nil { tripStep = nil }
        if tripStage != nil { tripStage = nil }
        if metersToWake != nil { metersToWake = nil }
        if tripFocus != .route { tripFocus = .route }
        if waitingSince != nil { waitingSince = nil }
        if tripArrival != nil { tripArrival = nil }
        if nextAlight != nil { nextAlight = nil }
    }

    // MARK: Paradas que faltan (B11)

    /// Posición (0…1) en lo que falta de ruta de cada parada por delante.
    /// `nil` si no se puede contar con confianza: se oculta.
    private(set) var stopsAhead: [Double]?
    /// El conteo sale de la ruta del Va y Ven elegida, no de la de coche de MapKit.
    private(set) var isStopCountExact = false
    /// En qué camión vas, si la ruta tiene transbordo.
    private(set) var currentLegIndex: Int?

    // MARK: Qué ruta tomar (GTFS de la ATY)

    /// Formas de llegar en camión desde donde estás, la mejor primero.
    private(set) var journeys: [Journey] = []
    private(set) var selectedJourney: Journey?
    /// Ya se buscó ruta para este destino (aunque no haya ninguna).
    private(set) var hasSearchedJourneys = false
    private(set) var isSearchingJourneys = false
    /// La búsqueda aún no empieza: falta saber dónde estás.
    private(set) var isLocating = false

    /// Lo que se está haciendo mientras no hay viaje que enseñar; `nil` si ya hay.
    var searchStatus: String? {
        if isSearchingJourneys {
            return isLocating ? String(localized: "Buscando tu ubicación…") : String(localized: "Buscando tu camión…")
        }
        // Con camión ya elegido no se espera el cálculo en coche.
        return isLoadingETA && (settings.travelMode != .transit || selectedJourney == nil) ? String(localized: "Calculando ruta…") : nil
    }
    /// Lo que se revisó para sugerir la ruta; al llegar, el mapa lo enseña.
    private(set) var routeSearch: RouteSearch?
    @ObservationIgnored private var journeysTask: Task<Void, Never>?

    /// Las caminatas del viaje en curso, desde donde ibas al calcularlas.
    private var tripWalks: [[RouteCoordinate]] = []
    /// De qué viaje son: si cambias de camión a medio camino, se calculan otra vez.
    @ObservationIgnored private var tripWalksJourney: String?
    @ObservationIgnored private var tripWalksTask: Task<Void, Never>?

    /// Por dónde caminas, para dibujarlo punteado. En el viaje, solo lo que falta.
    var walkPaths: [[RouteCoordinate]] {
        guard isTripActive else {
            guard settings.travelMode == .transit, let journey = selectedJourney else { return [] }
            return (routeSearch?.walks[journey.id] ?? []).filter { !$0.isEmpty }
        }
        guard let current = stepLeg else { return [] }
        var first = current.index
        if case .walk = tripStep {} else { first += 1 }
        return tripWalks.dropFirst(first).filter { !$0.isEmpty }
    }

    /// Al salir, el mismo camino que se vio en la hoja; si te sales de él, otro desde donde estás.
    private func updateTripWalks(_ step: TripStep, from here: CLLocationCoordinate2D) {
        guard let current = stepLeg, let destination = selectedDestination, tripWalksTask == nil else { return }
        let isWalking = if case .walk = step { true } else { false }
        if tripWalksJourney != current.journey.id {
            tripWalksJourney = current.journey.id
            tripWalks = routeSearch?.walks[current.journey.id] ?? []
        }
        if tripWalks.count == current.journey.legs.count + 1 {
            guard isWalking else { return }
            let path = tripWalks[current.index]
            guard path.isEmpty || Geometry.nearest(to: here, on: path, alongs: Geometry.alongs(path)).distance > WalkRouter.offPath,
                  Geometry.distance(here, current.leg.board.coordinate) > WalkRouter.offPath else { return }
        }
        let planner = transitPlanner, journey = current.journey, index = current.index
        // Lo que ya se caminó no se vuelve a calcular: el viaje empieza en este camión.
        let rest = Journey(legs: Array(journey.legs[index...]))
        tripWalksTask = Task { [weak self] in
            let walks = await planner.walks(of: rest, from: here, to: destination.coordinate)
            guard !Task.isCancelled, let self else { return }
            tripWalksTask = nil
            tripWalks = Array(repeating: [], count: index) + walks
        }
    }

    /// Metros por las calles que faltan a la parada de subida del camión que toca.
    private func streetsLeft(_ current: (leg: RouteOption, index: Int, journey: Journey),
                             from here: CLLocationCoordinate2D) -> CLLocationDistance? {
        let walks = tripWalksJourney == current.journey.id ? tripWalks : routeSearch?.walks[current.journey.id] ?? []
        return walks.indices.contains(current.index) ? WalkRouter.left(on: walks[current.index], from: here) : nil
    }

    private func clearTripWalks() {
        tripWalksTask?.cancel()
        tripWalksTask = nil
        tripWalksJourney = nil
        if !tripWalks.isEmpty { tripWalks = [] }
    }

    /// Elige una ruta: su trazo pasa a ser el del viaje y el conteo es exacto.
    func chooseJourney(_ journey: Journey) {
        selectedJourney = journey
        routePath = journey.legs.flatMap(\.ridePath)
        clearRouteStops()
    }

    private func loadJourneys(for destination: Destination) {
        clearJourneys()
        guard settings.travelMode == .transit else { return }
        let planner = transitPlanner, duringTrip = isTripActive
        isSearchingJourneys = true
        isLocating = locationManager.lastKnownCoordinate == nil
        journeysTask = Task { [weak self] in
            guard let origin = await self?.firstCoordinate() else {
                if !Task.isCancelled { self?.isSearchingJourneys = false }
                return
            }
            if !Task.isCancelled { self?.isLocating = false }
            var search = await planner.search(from: origin, to: destination.coordinate)
            // Las tuyas van primero: ese camión ya lo tomaste.
            var taught: [Journey] = []
            for journey in self?.learning.journeys(from: origin, to: destination.coordinate) ?? [] {
                let walks = await planner.walks(of: journey, from: origin, to: destination.coordinate)
                search.walks[journey.id] = walks
                taught.append(journey.measured(with: walks))
            }
            search.journeys = taught + search.journeys
            guard !Task.isCancelled, let self else { return }
            // El viaje empezó sin esperar la ruta: su alarma ya va por minutos.
            guard duringTrip || !isTripActive else { isSearchingJourneys = false; return }
            show(search)
        }
    }

    /// Dónde estás. Recién dado el permiso, la primera ubicación tarda unos segundos.
    private func firstCoordinate() async -> CLLocationCoordinate2D? {
        for _ in 0..<60 {
            if let here = locationManager.lastKnownCoordinate { return here }
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return nil }
        }
        return nil
    }

    private func show(_ search: RouteSearch) {
        isSearchingJourneys = false
        hasSearchedJourneys = true
        routeSearch = search
        journeys = search.journeys
        if let best = search.journeys.first { chooseJourney(best) }
    }

    /// Dónde suena, para dibujarlo en el mapa: antes de cada bajada o, sin ruta del
    /// Va y Ven, al entrar a la zona de alarma.
    var wakePoints: [RouteCoordinate] {
        if settings.travelMode == .transit, let journey = selectedJourney {
            return journey.legs.map { leg in
                let point = leg.coordinate(metersLeft: wakesByMinutes ? leg.wakeDistance(minutesBefore: leadTime.minutes)
                                                                      : leg.wakeDistance(stopsBefore: settings.stopsBefore))
                return RouteCoordinate(latitude: point.latitude, longitude: point.longitude)
            }
        }
        guard let destination = selectedDestination else { return [] }
        let first = routePath.firstIndex { Geometry.distance($0.coordinate, destination.coordinate) <= alarmRadius }
        guard let first, first > 0 else { return [] }
        return [routePath[first]]
    }

    /// Por qué conviene la ruta elegida: "Más rápida". `nil` si da igual.
    func advantage(at date: Date) -> String? {
        selectedJourney?.advantage(over: journeys, at: date)
    }

    private func clearJourneys() {
        journeysTask?.cancel()
        journeysTask = nil
        journeys = []
        selectedJourney = nil
        hasSearchedJourneys = false
        isSearchingJourneys = false
        routeSearch = nil
    }
    /// Paradas alrededor de la ruta actual; se piden una vez por ruta.
    @ObservationIgnored private var routeStops: [BusStop] = []
    @ObservationIgnored private var routeStopsTask: Task<Void, Never>?

    /// "≈ 3 paradas" con la ruta de coche de MapKit. Con la del Va y Ven no hace
    /// falta: el paso ya dice en cuántas paradas suena.
    var stopsAheadLine: String? {
        guard !isStopCountExact, let count = stopsAhead?.count, count > 0 else { return nil }
        return count == 1 ? String(localized: "≈ 1 parada") : String(localized: "≈ \(count) paradas")
    }

    private func loadRouteStops() {
        routeStopsTask?.cancel()
        routeStops = []
        stopsAhead = nil
        guard settings.travelMode == .transit, routePath.count >= 2, selectedJourney == nil else { return }
        // El rectángulo de la ruta, con ~50 m de margen.
        let margin = 0.0005
        let latitudes = routePath.map(\.latitude), longitudes = routePath.map(\.longitude)
        guard let minLat = latitudes.min(), let maxLat = latitudes.max(),
              let minLon = longitudes.min(), let maxLon = longitudes.max() else { return }
        let directory = stopDirectory
        routeStopsTask = Task { [weak self] in
            let stops = await directory.stops(inLatitudes: (minLat - margin)...(maxLat + margin),
                                              longitudes: (minLon - margin)...(maxLon + margin))
            guard !Task.isCancelled, let self else { return }
            routeStops = stops
            if let userCoordinate { updateStopsAhead(from: userCoordinate) }
        }
    }

    private func clearRouteStops() {
        routeStopsTask?.cancel()
        routeStops = []
        stopsAhead = nil
    }

    private func updateStopsAhead(from coordinate: CLLocationCoordinate2D) {
        if isTripActive, settings.travelMode == .transit, let journey = selectedJourney {
            // Aún no sabe dónde para tu camión: se cuenta en distancia.
            guard journey.countsStops else {
                isStopCountExact = false
                currentLegIndex = 0
                if stopsAhead != nil { stopsAhead = nil }
                return
            }
            // El tramo en el que vas: el primero que todavía tiene paradas por delante,
            // sin contar los camiones de los que ya te bajaste.
            let done = tripEngine.activeTrip?.transfersDone ?? 0
            let current = journey.legs.indices.dropFirst(done).lazy
                .compactMap { index in journey.legs[index].stopsAhead(from: coordinate).map { (index, $0) } }
                .first { !$0.1.isEmpty }
            isStopCountExact = current != nil
            currentLegIndex = current?.0
            stopsAhead = current?.1
            return
        }
        isStopCountExact = false
        currentLegIndex = nil
        guard isTripActive, settings.travelMode == .transit, !routeStops.isEmpty else {
            if stopsAhead != nil { stopsAhead = nil }
            return
        }
        let ahead = StopCounter.stopsAhead(routeStops, path: routePath, from: coordinate)
        stopsAhead = ahead.isEmpty ? nil : ahead
    }

    // MARK: Live Activity y widget (B8, B21)

    /// Lo que muestra la Live Activity ahora, o `nil` si no hay viaje.
    var activityState: TripActivityAttributes.ContentState? {
        let phase: TripActivityAttributes.ContentState.Phase
        if arrival != nil {
            phase = .arrived
        } else if showsWakeScreen {
            phase = .alarm
        } else if isTripActive {
            phase = .riding
        } else {
            return nil
        }
        let distance = distanceToStop ?? routeDistance
        // En pasos de 2 %: menos actualizaciones, la misma tira.
        func step(_ value: Double) -> Double { (value * 50).rounded() / 50 }
        let transfer = phase == .alarm ? ringingTransfer : nil
        return .init(phase: phase,
                     distanceText: distance.map(settings.formattedDistance) ?? "…",
                     alarmAt: estimatedAlarm.map(Self.minute),
                     arriveAt: (phase == .alarm ? ringingArrival : estimatedArrival).map(Self.minute),
                     isGPSLost: isGPSLost,
                     progress: phase == .riding ? step(tripProgress) : 1,
                     alarmMark: step(alarmProgressMark),
                     route: phase == .riding ? rideRoute : phase == .alarm ? ringingRoute : nil,
                     stopsText: transfer?.instruction ?? (phase == .riding ? rideStopsText : nil),
                     alarmStops: phase == .riding ? stopsUntilAlarm : nil,
                     wakeTitle: phase == .alarm && wakeStopsLeft != nil ? wakeTitle : nil,
                     isOnFoot: isOnFoot,
                     boarding: phase == .riding ? boarding : nil,
                     ticket: arrival?.ticket?.trip)
    }

    /// Todavía no te subes: caminas a tu parada o esperas en ella.
    private var boarding: TripActivityAttributes.ContentState.Boarding? {
        switch tripStep {
        case .walk?: .walking
        case .wait?: .waiting
        default: nil
        }
    }

    /// El camión del que te bajas cuando suena.
    private var ringingRoute: RouteTag? {
        (ringingTransfer?.from ?? tripEngine.alarmedTrip?.journey?.last).map { RouteTag($0.route) }
    }

    /// Con ruta del Va y Ven: el camión del tramo en que vas, o el que sigue.
    private var rideLeg: (leg: RouteOption, index: Int, journey: Journey)? {
        guard isTripActive, let journey = tripEngine.activeTrip?.journey ?? selectedJourney else { return nil }
        let index = currentLegIndex ?? min(transfersDone, journey.legs.count - 1)
        return (journey.legs[index], index, journey)
    }

    private var rideRoute: RouteTag? {
        rideLeg.map { RouteTag($0.leg.route) }
    }

    /// "Bajas en 4 paradas", "Cambias a la R2 en 5 paradas" o qué hacer antes de subir.
    private var rideStopsText: String? {
        guard let ride = rideLeg else { return nil }
        switch (tripStep, stepLeg) {
        case (.walk(let minutes)?, let current?):
            let board = current.leg.learned == nil ? current.leg.board.displayName : String(localized: "tu parada")
            return String(localized: "Camina \(minutes) min a \(board)")
        case (.wait?, let current?):
            let called = current.leg.route.called
            return current.leg.times?.headway(at: .now).map { String(localized: "Espera \(called) · cada \($0) min") }
                ?? String(localized: "Espera \(called)")
        case (.getOff?, let current?):
            return String(localized: "\(tripStep?.title(current.leg) ?? "") y toma \(current.leg.route.called)")
        default: break
        }
        guard isStopCountExact, let count = stopsAhead?.count, count > 0 else { return nil }
        guard ride.index + 1 < ride.journey.legs.count else {
            return count == 1 ? String(localized: "Bajas en 1 parada") : String(localized: "Bajas en \(count) paradas")
        }
        let next = ride.journey.legs[ride.index + 1].route.name
        return String(localized: "Cambias a la \(next) en \(TripActivityAttributes.ContentState.alarmStopsText(count))")
    }

    /// Paradas que faltan para que suene en el tramo en que vas.
    private var stopsUntilAlarm: Int? {
        guard !wakesByMinutes, let ride = rideLeg, isStopCountExact, let count = stopsAhead?.count, count > 0 else { return nil }
        let before = ride.leg.wakeStops(tripEngine.activeTrip?.stopsBefore ?? settings.stopsBefore)
        return max(count - before, 0)
    }

    var activityPlaceName: String {
        arrival?.placeName ?? ringingTransfer?.from.alight.displayName ?? missedStop?.name
            ?? selectedDestination?.name ?? String(localized: "tu parada")
    }

    /// Los viajes guardados, como los ve el widget.
    var sharedFavorites: [SharedFavorite] {
        savedFavorites.map { SharedFavorite($0, summary: planSummary(for: $0)) }
    }

    /// El viaje en curso, como lo ve el widget.
    var sharedTrip: SharedTripState? {
        guard isTripActive else { return nil }
        return SharedTripState(destinationName: selectedDestination?.name ?? String(localized: "tu parada"),
                               alarmAt: estimatedAlarm.map(Self.minute),
                               arriveAt: estimatedArrival.map(Self.minute),
                               route: rideRoute,
                               alarmStops: stopsUntilAlarm,
                               isOnFoot: isOnFoot)
    }

    private nonisolated static func minute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    // MARK: - Search Suggestions

    /// Sugerencias combinando favoritos, resultados de búsqueda y autocompletado.
    var searchSuggestions: [SearchSuggestion] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }

        if let point = CoordinateParser.parse(query) {
            return [.point(Destination(name: String(localized: "Punto exacto"), latitude: point.latitude, longitude: point.longitude))]
        }

        let favoriteMatches = savedFavorites
            .filter { $0.name?.localizedStandardContains(query) ?? false }
            .prefix(3)
            .map(SearchSuggestion.favorite)

        let remote: [SearchSuggestion] = searchResults.isEmpty
            ? placeSearch.suggestions.map(SearchSuggestion.completion)
            : searchResults.prefix(10).map(SearchSuggestion.place)

        let stops = stopMatches.map(SearchSuggestion.stop)
        // "R903" no es una dirección: Apple Maps devolvería códigos postales de otros países.
        let mentionsRoute = query.contains(/(?i)\bR\d{1,3}\b/)
        if mentionsRoute, !stops.isEmpty { return favoriteMatches + stops }
        return favoriteMatches + stops + remote
    }

    // MARK: - Dependencies

    @ObservationIgnored private let routeEstimator: RouteEstimating
    @ObservationIgnored private let preferencesStore: UserPreferencesStoring
    @ObservationIgnored private let arrivalFeedback: ArrivalFeedbackStoring
    @ObservationIgnored private let tripHistory: TripHistoryStoring
    @ObservationIgnored private let tripLog: TripLogStoring
    @ObservationIgnored private let networkMonitor: NetworkMonitoring
    @ObservationIgnored private let locationManager: LocationManaging
    @ObservationIgnored private let tripEngine: TripEngine
    @ObservationIgnored private let placeSearch: PlaceSearching
    @ObservationIgnored private let stopDirectory: StopSearching
    @ObservationIgnored private let transitPlanner: TransitPlanning
    /// "Enséñale tu ruta".
    let learning: RouteLearning

    @ObservationIgnored private var stopSearchTask: Task<Void, Never>?
    @ObservationIgnored private var etaTask: Task<Void, Never>?
    @ObservationIgnored private var lastETARequestTime: Date = .distantPast
    @ObservationIgnored private var isAppInBackground: Bool = false
    /// El usuario pulsó "Iniciar viaje" y esperamos a que conceda el permiso.
    @ObservationIgnored private var pendingActivation: Bool = false

    /// Distancia a la que el GPS dispara la alarma si la geocerca no lo hizo antes.
    private let arrivalThreshold: CLLocationDistance = 100
    private let etaRefreshInterval: TimeInterval = 60
    private let maxRecents = 8
    /// Un toque a esta distancia o menos de una parada se ajusta a ella.
    private let stopSnapDistance: CLLocationDistance = 35

    // MARK: - Initialization

    init(
        routeEstimator: RouteEstimating? = nil,
        preferencesStore: UserPreferencesStoring? = nil,
        networkMonitor: NetworkMonitoring? = nil,
        locationManager: LocationManaging? = nil,
        tripEngine: TripEngine? = nil,
        placeSearch: PlaceSearching? = nil,
        stopDirectory: StopSearching? = nil,
        settings: AppSettings? = nil,
        arrivalFeedback: ArrivalFeedbackStoring? = nil,
        tripHistory: TripHistoryStoring? = nil,
        tripLog: TripLogStoring? = nil,
        gpsLostTimeout: Duration = MapDashboardViewModel.gpsLostTimeout,
        overshootWindow: Duration = MapDashboardViewModel.overshootWindow,
        transitPlanner: TransitPlanning? = nil,
        learnedRoutes: LearnedRouteStoring? = nil
    ) {
        learning = RouteLearning(store: learnedRoutes ?? FileLearnedRouteStore())
        self.overshootWindow = overshootWindow
        self.arrivalFeedback = arrivalFeedback ?? UserDefaultsArrivalFeedbackStore()
        self.tripHistory = tripHistory ?? UserDefaultsTripHistory()
        self.tripLog = tripLog ?? UserDefaultsTripLog()
        self.gpsLostTimeout = gpsLostTimeout
        self.routeEstimator = routeEstimator ?? MapKitRouteEstimator()
        self.preferencesStore = preferencesStore ?? UserDefaultsPreferencesStore()
        self.networkMonitor = networkMonitor ?? NetworkMonitor()
        #if DEBUG
        // "Simular viaje" (Configuración) se pone delante del GPS real.
        self.locationManager = locationManager ?? RideSimulator(base: AdaptiveLocationManager())
        #else
        self.locationManager = locationManager ?? AdaptiveLocationManager()
        #endif
        self.tripEngine = tripEngine ?? TripEngine()
        self.placeSearch = placeSearch ?? PlaceSearchService()
        self.stopDirectory = stopDirectory ?? StopDirectory()
        self.transitPlanner = transitPlanner ?? TransitDirectory()
        self.settings = settings ?? AppSettings()

        leadTime = self.preferencesStore.loadLeadTime()
        savedFavorites = self.preferencesStore.loadFavorites()
        recentDestinations = self.preferencesStore.loadRecents().reduce(into: []) { kept, recent in
            if !kept.contains(where: { $0.looksSame(as: recent) }) { kept.append(recent) }
        }
        finishedTrips = self.tripLog.load()

        self.networkMonitor.setStatusHandler { [weak self] offline in
            Task { @MainActor [weak self] in self?.isOffline = offline }
        }
        self.networkMonitor.start()

        self.locationManager.setLocationHandler { [weak self] location in
            self?.processLocationUpdate(location)
        }
        self.locationManager.setAuthorizationHandler { [weak self] state in
            self?.handleAuthorizationChange(state)
        }
        self.locationManager.setFailureHandler { [weak self] in
            self?.handleLocationFailure()
        }
        self.tripEngine.onAlarmTriggered = { [weak self] in
            self?.handleAlarmTriggered()
        }

        if !self.tripEngine.isMonitoring { learning.salvage() }
        // iOS pudo relanzar la app con un viaje en curso: reanudamos el GPS.
        if self.tripEngine.isMonitoring, let destination = self.tripEngine.currentDestination {
            destinationName = destination.name ?? ""
            learning.resume(to: destination)
            self.locationManager.recordsRoute = learning.isRecording
            self.locationManager.startTracking(to: destination.coordinate)
            if let journey = self.tripEngine.activeTrip?.journey {
                journeys = [journey]
                hasSearchedJourneys = true
                chooseJourney(journey)
            }
        }
    }

    // MARK: - Lifecycle

    /// Llamar al mostrar la pantalla. Pide permiso de ubicación "Al usar" para
    /// mostrar el punto azul; "Siempre" se pide al iniciar el primer viaje.
    func onAppear() {
        if permissionState == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        refreshNotificationPermission()
    }

    // MARK: - Search

    /// Búsqueda completa con el texto actual (al pulsar "Buscar" en el teclado).
    func performLocalSearch() async {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        isSearching = true
        defer { isSearching = false }
        do {
            let results = try await placeSearch.search(query, region: mapVisibleRegion)
            // Si el usuario siguió escribiendo, estos resultados ya no aplican.
            guard query == searchText.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            searchResults = results
        } catch {
            Log.search.error("Búsqueda falló: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func updateStopMatches() {
        stopSearchTask?.cancel()
        let query = searchText
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            stopMatches = []
            return
        }
        let center = mapVisibleRegion?.center
        stopSearchTask = Task {
            let matches = await stopDirectory.stops(matching: query, near: center?.latitude, center?.longitude, limit: 5)
            // Una búsqueda más reciente ya reemplazó a esta.
            guard !Task.isCancelled, query == searchText else { return }
            stopMatches = matches
        }
    }

    func clearSearch() {
        searchText = ""
        searchResults = []
    }

    func selectSuggestion(_ suggestion: SearchSuggestion) async {
        switch suggestion {
        case .place(let place):
            selectPlace(place)
        case .favorite(let destination), .point(let destination):
            clearSearch()
            updateDestination(destination)
        case .stop(let stop):
            clearSearch()
            updateDestination(Destination(stop: stop))
        case .completion(let completion):
            isSearching = true
            defer { isSearching = false }
            do {
                if let place = try await placeSearch.resolve(completion) {
                    selectPlace(place)
                }
            } catch {
                errorMessage = String(localized: "No pude abrir ese lugar. Revisa tu conexión.")
                errorNeedsSettings = false
            }
        }
    }

    /// Selecciona un PlaceResult y crea un destino con sus coordenadas.
    func selectPlace(_ place: PlaceResult) {
        clearSearch()
        updateDestination(Destination(name: place.name, latitude: place.latitude, longitude: place.longitude))
    }

    // MARK: - Map Interaction

    /// Tocar el mapa coloca un destino; durante un viaje se ignora para no
    /// cancelarlo por accidente.
    func handleMapTap(at coordinate: CLLocationCoordinate2D) {
        guard !isTripActive, tripUIState != .finished else { return }
        let placeholder = String(localized: "Punto seleccionado")
        let destination = Destination(name: placeholder, latitude: coordinate.latitude, longitude: coordinate.longitude)
        updateDestination(destination)

        // Si hay una parada justo ahí, se usa su posición exacta. Si no, se busca
        // el nombre del lugar, sin pisar lo que el usuario ya haya escrito.
        Task {
            if let stop = await stopDirectory.nearestStop(toLatitude: coordinate.latitude,
                                                          longitude: coordinate.longitude,
                                                          within: stopSnapDistance) {
                guard !isTripActive, selectedDestination == destination, destinationName == placeholder else { return }
                updateDestination(Destination(stop: stop))
                return
            }
            guard let name = await placeSearch.name(for: coordinate),
                  selectedDestination == destination,
                  destinationName == placeholder else { return }
            destinationName = name
            tripEngine.updateDestinationName(name)
        }
    }

    func updateVisibleRegion(_ region: MKCoordinateRegion) {
        mapVisibleRegion = region
    }

    // MARK: - Destination

    func updateDestination(_ destination: Destination) {
        let wasTracking = isTripActive
        etaTask?.cancel()
        withAnimation(.busnapSpring) {
            tripEngine.updateDestination(destination)
            // El aviso aprendido para este lugar (B2) o, si no hay, el de siempre.
            leadTime = arrivalFeedback.record(for: destination).leadTimeMinutes
                .map(AlertLeadTime.from(minutes:)) ?? preferencesStore.loadLeadTime()
            destinationName = destination.name ?? ""
            simulatedETA = nil
            routeDistance = nil
            routePath = []
            clearRouteStops()
            errorMessage = nil
            fetchETA(for: destination)
            loadJourneys(for: destination)
        }
        if wasTracking { stopTracking() }
        savePreparedFavorite()
    }

    /// Persiste el nombre editado y actualiza el favorito si ya existe (upsert).
    func confirmDestinationName() {
        let trimmed = destinationName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? String(localized: "Punto seleccionado") : trimmed
        tripEngine.updateDestinationName(name)

        guard let dest = tripEngine.currentDestination,
              let index = savedFavorites.firstIndex(where: { $0.isSamePlace(as: dest) }) else { return }
        savedFavorites[index].name = name
        preferencesStore.saveFavorites(savedFavorites)
    }

    func clearDestination() {
        resetTrip()
        withAnimation(.busnapSpring) {
            destinationName = ""
            searchText = ""
        }
    }

    func selectFavorite(_ dest: Destination) {
        updateDestination(dest)
    }

    // MARK: - Reseña (B7)

    /// La vista pide la reseña del sistema cuando esto se vuelve `true`.
    private(set) var wantsReview = false

    /// Al cerrar la tercera llegada "Justo a tiempo": el pico de una experiencia
    /// buena y completa. Nunca desde un botón, nunca tras "Muy tarde".
    private func noteOnTimeArrival() {
        settings.onTimeArrivals += 1
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        if settings.onTimeArrivals >= 3, settings.reviewRequestedVersion != version {
            wantsReview = true
        }
    }

    /// La vista ya mostró el aviso: no se repite en esta versión.
    func reviewRequested() {
        wantsReview = false
        settings.reviewRequestedVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    // MARK: - Un toque (B5)

    /// Viaje iniciado con "Iniciar": se ofrece deshacer unos segundos.
    private(set) var quickStartNotice: String?

    /// "Iniciar" en una fila de "Mis viajes": arranca con lo que la app recuerda
    /// de ese lugar, sin pasar por la configuración.
    func quickStart(_ favorite: Destination) {
        updateDestination(favorite)
        activateTrip()
        if isTripActive { quickStartNotice = favorite.name ?? String(localized: "tu viaje") }
    }

    /// "Deshacer": por un toque accidental, de pie en un camión.
    func undoQuickStart() {
        guard quickStartNotice != nil else { return }
        quickStartNotice = nil
        cancelTrip()
    }

    func dismissQuickStartNotice() {
        quickStartNotice = nil
    }

    /// Lo que pasará al tocar "Iniciar", debajo del nombre del favorito.
    func planSummary(for favorite: Destination) -> String {
        let minutes = arrivalFeedback.record(for: favorite).leadTimeMinutes ?? preferencesStore.loadLeadTime().minutes
        return settings.alarmMode == .silent ? String(localized: "Te aviso \(minutes) min antes, sin sonido")
                                             : String(localized: "Te aviso \(minutes) min antes")
    }

    /// El favorito al que más se viaja, si es habitual (3 viajes en 2 semanas).
    var habitualFavorite: Destination? {
        savedFavorites
            .map { ($0, HabitualTripPolicy.recentCount(tripHistory.starts(for: $0))) }
            .filter { $0.1 >= HabitualTripPolicy.minimumTrips }
            .max { $0.1 < $1.1 }?
            .0
    }

    /// B12: un atajo (Siri, Atajos, Spotlight) inicia un viaje guardado.
    func startFavorite(id: String) {
        guard let favorite = savedFavorites.first(where: { PlaceFeedback.key(for: $0) == id }) else { return }
        quickStart(favorite)
    }

    /// B13: el favorito al que se suele ir a esta hora (±45 min, 3 veces en 2 semanas).
    func timelyFavorite(now: Date = .now) -> Destination? {
        savedFavorites.first { HabitualTripPolicy.isUsualTime(tripHistory.starts(for: $0), now: now) }
    }

    // MARK: - Tus viajes de siempre (B9)

    struct FavoriteSlot: Equatable, Identifiable {
        let label: String
        let icon: String
        let favorite: Destination?
        var id: String { favorite.map { "\($0.latitude),\($0.longitude)" } ?? icon }
    }

    nonisolated static let suggestedFavorites = [(String(localized: "Casa"), "house.fill"),
                                                 (String(localized: "Trabajo"), "briefcase.fill"),
                                                 (String(localized: "Escuela"), "graduationcap.fill")]

    /// Tres espacios: primero los favoritos guardados, después las sugerencias libres.
    var favoriteSlots: [FavoriteSlot] {
        let saved = savedFavorites.prefix(3).map {
            FavoriteSlot(label: $0.name ?? String(localized: "Favorito"), icon: $0.icon ?? "star.fill", favorite: $0)
        }
        let free = Self.suggestedFavorites
            .filter { label, icon in !savedFavorites.contains { $0.icon == icon || $0.name == label } }
            .map { FavoriteSlot(label: $0.0, icon: $0.1, favorite: nil) }
        return Array((saved + free).prefix(3))
    }

    /// La fila se ve con 1 o 2 favoritos, hasta completarla o esconderla.
    var showsFavoriteSetup: Bool {
        !settings.favoriteSetupDone && (favoriteSetupCompleted || (1..<3).contains(savedFavorites.count))
    }

    /// Recién se guardó el tercero: la fila dice "Listo" antes de irse.
    private(set) var favoriteSetupCompleted = false
    /// Espacio libre que se tocó: el buscador pregunta por él.
    private(set) var pendingFavoriteSlot: FavoriteSlot?

    /// Tocar un espacio libre: el siguiente lugar elegido se guarda con esa etiqueta.
    func prepareFavorite(_ slot: FavoriteSlot) {
        guard slot.favorite == nil else { return }
        pendingFavoriteSlot = slot
    }

    func cancelPreparedFavorite() {
        pendingFavoriteSlot = nil
    }

    /// La fila se va para siempre: completada o escondida.
    func finishFavoriteSetup() {
        favoriteSetupCompleted = false
        settings.favoriteSetupDone = true
    }

    private func savePreparedFavorite() {
        guard let slot = pendingFavoriteSlot else { return }
        pendingFavoriteSlot = nil
        destinationName = slot.label
        tripEngine.updateDestinationName(slot.label)
        saveFavorite(icon: slot.icon)
    }

    // MARK: - Favorites & Recents

    /// Viajes guardados como máximo: "Mis viajes" es una lista corta, no un archivo.
    nonisolated static let maxFavorites = 5

    /// Se puede guardar si hay lugar o si este destino ya está guardado (cambiarlo).
    var canSaveFavorite: Bool {
        isCurrentDestinationFavorite() || savedFavorites.count < Self.maxFavorites
    }

    /// Guarda el destino actual como favorito con el ícono dado (upsert por ubicación).
    func saveFavorite(icon: String) {
        guard canSaveFavorite, var saved = tripEngine.currentDestination else { return }
        saved.icon = icon
        saved.color = savedFavorites.first { $0.isSamePlace(as: saved) }?.color
        if let index = savedFavorites.firstIndex(where: { $0.isSamePlace(as: saved) }) {
            savedFavorites[index] = saved
        } else {
            savedFavorites.append(saved)
            // B9: el tercero completa la fila; se celebra una sola vez.
            if savedFavorites.count == 3, !settings.favoriteSetupDone { favoriteSetupCompleted = true }
        }
        preferencesStore.saveFavorites(savedFavorites)
    }

    func setColor(_ color: TripColor, for favorite: Destination) {
        guard let index = savedFavorites.firstIndex(where: { $0.isSamePlace(as: favorite) }) else { return }
        savedFavorites[index].color = color.rawValue
        preferencesStore.saveFavorites(savedFavorites)
    }

    func removeFavorite() {
        guard let dest = tripEngine.currentDestination else { return }
        removeFavorite(dest)
    }

    func removeFavorite(_ favorite: Destination) {
        savedFavorites.removeAll { $0.isSamePlace(as: favorite) }
        preferencesStore.saveFavorites(savedFavorites)
    }

    /// Distancia del GPS que dispara la alarma. En un viaje real la dispara antes
    /// la geocerca de iOS y esto es el respaldo a 100 m; al simular, iOS no ve
    /// el movimiento y la zona de alarma hace de geocerca.
    private var arrivalDistance: CLLocationDistance {
        // La ruta simulada empieza a 2.7 km: con avisos largos sonaría al salir.
        // Con un cambio de camión pendiente, primero suena el cambio.
        // Con ruta del Va y Ven ya suena por paradas.
        guard simulatedUserCoordinate != nil, tripEngine.activeTrip?.journey == nil else { return arrivalThreshold }
        return min(alarmRadius, 1_650)
    }

    /// "Simular viaje": dónde va el viaje de prueba, para dibujarlo en el mapa vivo.
    var simulatedUserCoordinate: CLLocationCoordinate2D? {
        #if DEBUG
        (locationManager as? RideSimulator)?.holdsRoute == true ? userCoordinate : nil
        #else
        nil
        #endif
    }

    #if DEBUG
    // MARK: - Simular viaje (solo versiones de prueba)

    /// Hay simulador de viaje: solo en versiones de prueba.
    var canSimulateRide: Bool { locationManager is RideSimulator }

    /// Inicia un viaje a Walmart Paseo de Montejo y recorre la ruta real sin moverse.
    func simulateRide(speed: CLLocationSpeed = RideSimulator.rideSpeed) {
        guard let simulator = locationManager as? RideSimulator, !isTripActive else { return }
        Task { [weak self] in
            await self?.prepareSimulatedRide(simulator, speed: speed)
            self?.activateTrip()
        }
    }

    /// El viaje de prueba listo para iniciar, sin iniciarlo: para ver qué ruta sugiere.
    func previewSimulatedRide(speed: CLLocationSpeed = RideSimulator.rideSpeed) async {
        guard let simulator = locationManager as? RideSimulator, !isTripActive else { return }
        await prepareSimulatedRide(simulator, speed: speed)
    }

    /// Al iniciar el viaje que elijas, lo recorre desde donde estás: a pie y en el camión.
    func rideSelected(speed: CLLocationSpeed) async {
        guard let simulator = locationManager as? RideSimulator else { return }
        while selectedJourney == nil { try? await Task.sleep(for: .milliseconds(300)) }
        guard let journey = selectedJourney else { return }
        let walks = routeSearch?.walks[journey.id] ?? []
        let path = (walks.first ?? []) + journey.legs.flatMap(\.ridePath) + (walks.last ?? [])
        simulator.arm(route: path.map(\.coordinate), speed: speed)
    }

    /// En camión, el recorrido de prueba es el de la ruta del Va y Ven sugerida,
    /// de la parada de subida a la de bajada; si no hay ruta, el de siempre.
    private func prepareSimulatedRide(_ simulator: RideSimulator, speed: CLLocationSpeed) async {
        var route = RideSimulator.meridaRoute
        var destination = RideSimulator.meridaStop
        var search = settings.travelMode == .transit
            ? await transitPlanner.search(from: route[0], to: destination.coordinate) : RouteSearch()
        if let best = search.journeys.first {
            route = best.legs.flatMap(\.ridePath).map(\.coordinate)
            destination = Destination(stop: best.last.alight)
            // El destino pasa a ser la parada: de ahí ya no se camina.
            for id in search.walks.keys { search.walks[id]?[best.legs.count] = [] }
        }
        simulator.arm(route: route, speed: speed)
        updateDestination(destination)
        if !search.journeys.isEmpty {
            // La misma ruta que recorre la simulación, aunque desde la parada de subida salgan otras.
            clearJourneys()
            show(search)
        }
    }
    #endif

    // MARK: - Widget (B21)

    /// Ya hay un widget de BusNap en la pantalla de inicio o de bloqueo.
    var hasTripsWidget = false
    /// Viajes a lugares guardados antes de sugerir el widget: ya es un hábito.
    static let widgetTipTrips = 3

    /// Cómo poner el widget, una sola vez y cuando ya sirve de algo.
    var showsWidgetTip: Bool {
        guard !settings.widgetTipDone, !hasTripsWidget, !showsFavoriteSetup, !savedFavorites.isEmpty else { return false }
        let trips = savedFavorites.reduce(0) { $0 + tripHistory.starts(for: $1).count }
        return trips >= Self.widgetTipTrips
    }

    func dismissWidgetTip() {
        settings.widgetTipDone = true
    }

    // MARK: - Borrar desde "Mis viajes"

    /// "Editar" en "Mis viajes": como las alarmas del Reloj.
    var isEditingFavorites = false

    /// El viaje recién borrado y su lugar en la lista, por si fue sin querer.
    @ObservationIgnored private var deletedFavorite: (favorite: Destination, index: Int)?
    /// Nombre del viaje recién borrado: mientras exista, se ofrece "Deshacer".
    private(set) var deletedFavoriteName: String?

    func deleteFavorite(_ favorite: Destination) {
        guard let index = savedFavorites.firstIndex(where: { $0.isSamePlace(as: favorite) }) else { return }
        deletedFavorite = (savedFavorites[index], index)
        deletedFavoriteName = favorite.name ?? String(localized: "Viaje guardado")
        removeFavorite(favorite)
    }

    func undoDeleteFavorite() {
        guard let deleted = deletedFavorite else { return }
        dismissDeletedFavorite()
        guard !savedFavorites.contains(where: { $0.isSamePlace(as: deleted.favorite) }) else { return }
        savedFavorites.insert(deleted.favorite, at: min(deleted.index, savedFavorites.count))
        preferencesStore.saveFavorites(savedFavorites)
    }

    func dismissDeletedFavorite() {
        deletedFavorite = nil
        deletedFavoriteName = nil
    }

    func isCurrentDestinationFavorite() -> Bool {
        guard let dest = tripEngine.currentDestination else { return false }
        return savedFavorites.contains { $0.isSamePlace(as: dest) }
    }

    func loadFavorites() {
        savedFavorites = preferencesStore.loadFavorites()
    }

    private func saveRecents() {
        #if DEBUG
        // `-demo week` enseña recientes de ejemplo: los tuyos no se tocan.
        if !demoVisits.isEmpty { return }
        #endif
        preferencesStore.saveRecents(recentDestinations)
    }

    func removeRecent(_ recent: Destination) {
        recentDestinations.removeAll { $0.looksSame(as: recent) }
        saveRecents()
    }

    /// La lista que se acaba de borrar: mientras exista, se ofrece "Deshacer".
    private(set) var clearedRecents: [Destination]?

    /// "Borrar" en Recientes. Se quedan los de "Vas seguido", que es otra lista.
    func clearRecents(keeping kept: [Destination] = []) {
        clearedRecents = recentDestinations
        recentDestinations.removeAll { recent in !kept.contains(recent) }
        saveRecents()
    }

    func undoClearRecents() {
        guard let cleared = clearedRecents else { return }
        clearedRecents = nil
        // Lo que se haya usado mientras tanto va primero.
        let newer = recentDestinations.filter { recent in !cleared.contains { $0.looksSame(as: recent) } }
        recentDestinations = Array((newer + cleared).prefix(maxRecents))
        saveRecents()
    }

    func dismissClearedRecents() { clearedRecents = nil }

    private func addRecent(_ destination: Destination) {
        var recents = recentDestinations.filter { !$0.looksSame(as: destination) }
        recents.insert(destination, at: 0)
        recentDestinations = Array(recents.prefix(maxRecents))
        saveRecents()
    }

    // MARK: - Recientes con contexto

    /// La parada más cercana a cada reciente, para decir dónde queda.
    private var recentStops: [String: BusStop] = [:]

    /// Los que no están en "Mis lugares".
    var recentPlaces: [RecentPlace] {
        recentDestinations
            .filter { recent in !savedFavorites.contains { $0.looksSame(as: recent) } }
            .map { RecentPlace($0, stop: recentStops[PlaceFeedback.key(for: $0)], visits: visits(to: $0)) }
    }

    func loadRecentStops() async {
        for recent in recentDestinations {
            let key = PlaceFeedback.key(for: recent)
            guard recentStops[key] == nil else { continue }
            let stop = await stopDirectory.nearestStop(toLatitude: recent.latitude, longitude: recent.longitude,
                                                       within: RecentPlace.searchRadius)
            guard !Task.isCancelled else { return }
            if let stop { recentStops[key] = stop }
        }
    }

    private func visits(to destination: Destination) -> Int {
        #if DEBUG
        if let demo = demoVisits[destination.name ?? ""] { return demo }
        #endif
        return arrivalFeedback.record(for: destination).trips
    }

    var canAddFavorite: Bool { savedFavorites.count < Self.maxFavorites }

    /// El reciente que se acaba de guardar con la estrella: mientras exista, se ofrece "Deshacer".
    private(set) var starredRecent: Destination?

    /// La estrella de "Vas seguido": un toque y ya es de "Mis lugares".
    func starRecent(_ recent: Destination) {
        guard canAddFavorite, !savedFavorites.contains(where: { $0.isSamePlace(as: recent) }) else { return }
        var saved = recent
        saved.icon = "star.fill"
        savedFavorites.append(saved)
        preferencesStore.saveFavorites(savedFavorites)
        starredRecent = saved
    }

    func undoStarRecent() {
        guard let starred = starredRecent else { return }
        starredRecent = nil
        removeFavorite(starred)
    }

    func dismissStarredRecent() { starredRecent = nil }

    // MARK: - Tu semana

    /// Los viajes que llegaron a su alarma, de esta semana y la pasada.
    private(set) var finishedTrips: [FinishedTrip] = []

    var week: TripWeek? { TripWeek(finishedTrips) }

    @discardableResult
    private func logTrip(_ trip: ActiveTrip, minutes: Int) -> FinishedTrip {
        let finished = FinishedTrip(date: .now, minutes: minutes,
                                    routes: trip.journey?.legs.map { RouteTag($0.route) },
                                    onFoot: trip.isOnFoot ? true : nil)
        finishedTrips.append(finished)
        tripLog.save(finishedTrips)
        return finished
    }

    /// El camión siguió de largo: ese viaje no se cuenta como tranquilo.
    private func markLastTripMissed() {
        guard let last = finishedTrips.indices.last else { return }
        finishedTrips[last].missed = true
        tripLog.save(finishedTrips)
    }

    #if DEBUG
    @ObservationIgnored private var demoVisits: [String: Int] = [:]

    /// Solo para `-demo week`: en memoria, sin tocar lo guardado.
    func demoWeek(_ trips: [FinishedTrip], recents: [Destination], visits: [String: Int]) {
        demoVisits = visits
        recentDestinations = recents
        finishedTrips = trips
    }
    #endif

    // MARK: - Trip Lifecycle

    /// Inicia el viaje si hay permiso de ubicación "Siempre"; si no, lo pide
    /// y el viaje arranca solo cuando el usuario lo concede.
    func activateTrip() {
        guard tripEngine.currentDestination != nil else { return }

        switch permissionState {
        case .notDetermined:
            pendingActivation = true
            locationManager.requestAlwaysAuthorization()
            return

        case .denied, .restricted:
            showError(String(localized: "Activa la ubicación para usar la alarma."), needsSettings: true)
            return

        case .authorizedWhenInUse:
            pendingActivation = true
            locationManager.requestAlwaysAuthorization()
            showError(String(localized: "Pon la ubicación en \"Siempre\"."), needsSettings: true)
            return

        case .authorizedAlways:
            startTrip()
        }
    }

    private func startTrip() {
        guard let destination = tripEngine.currentDestination else { return }
        pendingActivation = false
        stopOvershootWatch()
        // Con un toque no se espera la búsqueda, pero tu ruta ya está en el teléfono.
        if settings.travelMode == .transit, selectedJourney == nil, let here = locationManager.lastKnownCoordinate,
           let taught = learning.journeys(from: here, to: destination.coordinate).first {
            chooseJourney(taught)
        }

        withAnimation(.busnapSpring) {
            tripEngine.startTrip(
                to: destination,
                leadTime: leadTime,
                soundName: settings.ringtoneName,
                // La silenciosa siempre vibra: es su única forma de avisar.
                vibrate: settings.vibrationEnabled || settings.alarmMode == .silent,
                mode: settings.travelMode,
                alarmMode: settings.alarmMode,
                escalatesSilentAlarm: settings.escalatesSilentAlarm,
                journey: settings.travelMode == .transit ? selectedJourney : nil,
                stopsBefore: settings.stopsBefore,
                wakesByMinutes: plansByMinutes
            )
            isPaused = false
            errorMessage = nil
        }
        if learnsThisTrip { learning.begin(to: destination) }
        locationManager.recordsRoute = learning.isRecording
        locationManager.startTracking(to: destination.coordinate)
        if let here = locationManager.lastKnownCoordinate { updateStep(at: here, speed: 0) }
        tripHistory.recordStart(.now, for: destination)
        watchGPS()
        if let eta = simulatedETA { tripEngine.armSafetyNet(expectedTravelTime: eta) }
        addRecent(destination)

        #if DEBUG
        // Capturas automáticas: sin el diálogo del sistema encima.
        if DemoLaunch.mode != nil { return }
        #endif
        Task {
            notificationPermission = await tripEngine.requestNotificationPermissionIfNeeded()
        }
    }

    // MARK: Enséñale tu ruta

    /// En camión, si la ruta no se conoce o aún le faltan viajes para saber sus paradas.
    private var learnsThisTrip: Bool {
        guard settings.learnsRoutes, settings.travelMode == .transit else { return false }
        guard let journey = selectedJourney else { return true }
        return journey.learned.flatMap { learning.route($0.route)?.isLearning } ?? false
    }

    /// La ruta que enseñaste y va elegida, mientras aprende sus paradas.
    var learningRoute: LearnedRoute? {
        selectedJourney?.learned.flatMap { learning.route($0.route) }.flatMap { $0.isLearning ? $0 : nil }
    }

    /// "Casa a Trabajo", con los nombres de tus lugares.
    func learnedTitle(_ route: LearnedRoute) -> String {
        func place(near point: CLLocationCoordinate2D?) -> String? {
            guard let point else { return nil }
            return savedFavorites.first { Geometry.distance($0.coordinate, point) <= RoutePlanner.maxWalk }?.name
        }
        let end = place(near: route.path.last?.coordinate) ?? route.destination.name ?? String(localized: "tu parada")
        guard let start = place(near: route.path.first?.coordinate), start != end else { return String(localized: "A \(end)") }
        return String(localized: "\(start) a \(end)")
    }

    func useLearnedStops(_ id: UUID, _ uses: Bool) {
        learning.useStops(id, uses)
        if uses { settings.wakeUnit = .stops }
    }

    /// Lo del viaje que acaba de sonar. Si cambiaste a un camión del Va y Ven, ya se conoce.
    private func learnArrival(_ trip: ActiveTrip) {
        if let journey = trip.journey, journey.learned == nil { learning.cancel() } else { learning.arrived() }
    }

    func pauseTrip() {
        withAnimation(.busnapSpring) {
            isPaused = true
        }
    }

    func resumeTrip() {
        withAnimation(.busnapSpring) {
            isPaused = false
        }
        if let destination = selectedDestination {
            lastETARequestTime = Date()
            fetchETA(for: destination)
        }
    }

    func cancelTrip() {
        resetTrip()
    }

    /// Botón "Detener alarma": apaga sonido y vibración y vuelve al inicio.
    func dismissFinished() {
        cancelTrip()
    }

    #if DEBUG
    /// Solo para `-demo arrival`: llega sin moverse.
    func demoTriggerArrival() {
        tripEngine.triggerArrival()
    }

    /// Solo para `-demo arrival`: como si el viaje hubiera durado eso y llegaras a esa hora.
    func demoTraveled(_ minutes: Int, at date: Date) {
        guard let current = arrival else { return }
        arrival = Arrival(destination: current.destination, minutesTraveled: minutes,
                          leadTimeMinutes: current.leadTimeMinutes, asksFeedback: current.asksFeedback,
                          ticket: current.ticket.map {
                              TripTicket(trip: FinishedTrip(date: date, minutes: minutes, routes: $0.trip.routes,
                                                            onFoot: $0.trip.onFoot), board: $0.board, alight: $0.alight)
                          },
                          isSilent: current.isSilent)
    }

    /// Solo para `-demo milestone`: la llegada cruza un hito.
    func demoMilestone(_ minutes: Int) {
        arrival?.milestone = minutes
        arrival?.ticket?.milestone = minutes
    }

    /// Solo para `-demo missed`: como si el camión siguiera de largo.
    func demoMissStop() {
        guard let trip = overshootTrip else { return }
        stopOvershootWatch()
        arrival = nil
        missedStop = trip.destination
        tripEngine.ringMissedStop(trip)
    }

    /// Solo para `-demo gpslost`: como si venciera el plazo sin ubicación.
    func demoLoseGPS() {
        gpsWatchdog?.cancel()
        gpsWatchdog = nil
        isGPSLost = true
    }
    #endif

    // MARK: - Llegada (B1, B2)

    /// "Desliza: ya desperté". Apaga la alarma y muestra la llegada antes de
    /// volver al mapa: el final del viaje es el momento que más se recuerda.
    func completeArrival() {
        if ringingTransfer != nil {
            continueAfterTransfer()
            return
        }
        guard tripUIState == .finished, let trip = tripEngine.alarmedTrip else {
            dismissFinished()
            return
        }
        var record = arrivalFeedback.record(for: trip.destination)
        record.trips += 1
        arrivalFeedback.save(record, for: trip.destination)
        let minutes = max(0, Int(Date.now.timeIntervalSince(trip.startedAt) / 60))
        let calmBefore = settings.calmMinutes
        settings.calmMinutes += minutes
        let milestone = CalmMinutes.crossed(from: calmBefore, to: settings.calmMinutes)
        let finished = logTrip(trip, minutes: minutes)
        learnArrival(trip)

        // Primero la llegada y después el reinicio: `cancelTrip()` publica sus
        // cambios por separado y, en el orden inverso, la pantalla del amanecer
        // desaparecía un cuadro y volvía sin animación.
        arrival = Arrival(destination: trip.destination,
                          minutesTraveled: minutes,
                          leadTimeMinutes: trip.leadTimeMinutes,
                          asksFeedback: ArrivalFeedbackPolicy.shouldAsk(record),
                          milestone: milestone,
                          ticket: TripTicket(finished, journey: trip.journey, milestone: milestone),
                          isSilent: trip.alarmMode == .silent)
        cancelTrip()
        // El final del viaje suena, salvo que el usuario eligió no hacer ruido.
        if arrival?.isSilent == false { tripEngine.playArrivalChime() }
        watchForOvershoot(trip)
    }

    /// Lo pide la impresora con el primer tirón: si el boleto no sale, no suena.
    func playTicketPrint() {
        guard let arrival, !arrival.isSilent else { return }
        tripEngine.playTicketPrint()
    }

    // MARK: - Te pasaste (B18)

    /// Después de deslizar, unos minutos más de GPS por si la persona sigue en el camión.
    private func watchForOvershoot(_ trip: ActiveTrip) {
        overshootTrip = trip
        locationManager.startTracking(to: trip.destination.coordinate)
        overshootTimer?.cancel()
        // La alarma suena antes de llegar: si aún falta camino, se suma el tiempo de aviso.
        let isOnTheWay = overshootClosest > Self.overshootDistance
        let window = overshootWindow + (isOnTheWay ? .seconds(trip.leadTimeMinutes * 60) : .zero)
        overshootTimer = Task { [weak self] in
            try? await Task.sleep(for: window)
            guard !Task.isCancelled else { return }
            self?.stopOvershootWatch()
        }
    }

    private func stopOvershootWatch() {
        overshootTimer?.cancel()
        overshootTimer = nil
        guard overshootTrip != nil else { return }
        overshootTrip = nil
        learning.finish()
        locationManager.recordsRoute = false
        if !isTripActive { locationManager.stopTracking() }
    }

    /// `true` si la ubicación era de la vigilancia y ya se atendió.
    private func checkOvershoot(_ location: CLLocation) -> Bool {
        guard let trip = overshootTrip, !isTripActive else { return false }
        guard let distance = locationManager.distanceToDestination else { return true }
        overshootClosest = min(overshootClosest, distance)
        // Estar lejos no basta: quien apaga la alarma a 1 km todavía va llegando.
        if distance > overshootClosest + Self.overshootDistance, location.speed > Self.busSpeed {
            stopOvershootWatch()
            arrival = nil
            missedStop = trip.destination
            markLastTripMissed()
            tripEngine.ringMissedStop(trip)
        }
        return true
    }

    /// "Desliza: ya desperté" en la alarma de "Te pasaste".
    func dismissMissedStop() {
        guard missedStop != nil else { return }
        tripEngine.stopMissedStop()
        withAnimation(.busnapSpring) {
            missedStop = nil
        }
    }

    /// "¿Te desperté a tiempo?": ajusta el aviso de ese lugar para la próxima vez.
    func answerArrival(_ answer: WakeFeedback) {
        guard var current = arrival, current.asksFeedback, current.feedback == nil else { return }
        let learned = ArrivalFeedbackPolicy.learnedLeadTime(current: current.leadTimeMinutes, answer: answer)
        var record = arrivalFeedback.record(for: current.destination)
        record.ignoredInARow = 0
        record.leadTimeMinutes = learned
        arrivalFeedback.save(record, for: current.destination)

        current.feedback = answer
        current.learnedLeadTimeMinutes = learned
        arrival = current
    }

    /// "Listo", o la llegada se cierra sola. Una pregunta sin responder cuenta
    /// como ignorada: a la segunda seguida, la app deja de preguntar.
    func finishArrival() {
        guard let current = arrival else { return }
        if current.feedback == .onTime { noteOnTimeArrival() }
        if current.asksFeedback && current.feedback == nil {
            var record = arrivalFeedback.record(for: current.destination)
            record.ignoredInARow += 1
            arrivalFeedback.save(record, for: current.destination)
        }
        withAnimation(.busnapSpring) {
            arrival = nil
        }
    }

    /// "Ya la pedí", desde el aviso "Pide tu parada" (B17): la persona está
    /// despierta y se va a bajar. Se apaga todo, igual que al deslizar.
    func confirmStopRequested() {
        guard tripUIState == .finished else { return }
        if ringingTransfer != nil {
            continueAfterTransfer()
        } else {
            if let trip = tripEngine.alarmedTrip {
                logTrip(trip, minutes: max(0, Int(Date.now.timeIntervalSince(trip.startedAt) / 60)))
                learnArrival(trip)
                dismissFinished()
                // Falta lo último de la ruta: se anota igual que al deslizar.
                if learning.isRecording { watchForOvershoot(trip) }
                return
            }
            dismissFinished()
        }
    }

    /// Te bajaste para cambiar de camión: el viaje sigue hasta tu destino.
    private func continueAfterTransfer() {
        wakeStopsLeft = nil
        wakeMinutesLeft = nil
        withAnimation(.busnapSpring) {
            tripEngine.continueAfterTransfer()
        }
        if let userCoordinate {
            updateStopsAhead(from: userCoordinate)
            updateStep(at: userCoordinate, speed: 0)
        }
    }

    /// "Terminar" durante el viaje: termina y deja unos segundos para deshacer,
    /// por si fue un toque accidental (un frenón, el teléfono en la bolsa).
    func endTripWithUndo() {
        guard let destination = selectedDestination else { return }
        cancelTrip()
        withAnimation(.busnapSpring) { undoableTrip = destination }
        undoTask?.cancel()
        undoTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.undoWindow))
            guard !Task.isCancelled else { return }
            withAnimation(.busnapSpring) { self?.undoableTrip = nil }
        }
    }

    /// Restaura el viaje que se acaba de terminar.
    func undoEndTrip() {
        guard let destination = undoableTrip else { return }
        undoTask?.cancel()
        withAnimation(.busnapSpring) { undoableTrip = nil }
        updateDestination(destination)
        activateTrip()
    }

    // MARK: - Configuration

    /// Cambia la forma de viajar y recalcula la ruta del destino actual.
    func updateTravelMode(_ mode: TravelMode) {
        guard mode != settings.travelMode else { return }
        settings.travelMode = mode
        guard let destination = selectedDestination else { return }
        simulatedETA = nil
        routeDistance = nil
        routePath = []
        clearRouteStops()
        fetchETA(for: destination)
        loadJourneys(for: destination)
    }

    func updateLeadTime(_ newTime: AlertLeadTime) {
        leadTime = newTime
        preferencesStore.saveLeadTime(newTime)
        // Si este lugar tenía un aviso aprendido, la elección a mano lo reemplaza.
        if let destination = selectedDestination {
            var record = arrivalFeedback.record(for: destination)
            if record.leadTimeMinutes != nil {
                record.leadTimeMinutes = newTime.minutes
                arrivalFeedback.save(record, for: destination)
            }
        }
    }

    // MARK: - Scene Phase

    /// Modo ahorro en segundo plano y refresco al volver a primer plano.
    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .background:
            isAppInBackground = true
            locationManager.enableEcoMode()
            if isGPSLost { tripEngine.noticeGPSLost() }

        case .active:
            isAppInBackground = false
            locationManager.disableEcoMode()
            refreshNotificationPermission()

            if isTripActive, let destination = selectedDestination, !isPaused {
                lastETARequestTime = Date()
                fetchETA(for: destination)
            }

        default:
            break
        }
    }

    // MARK: - Private

    private func showError(_ message: String, needsSettings: Bool) {
        errorMessage = message
        errorNeedsSettings = needsSettings
    }

    private func refreshNotificationPermission() {
        Task {
            notificationPermission = await tripEngine.notificationPermissionStatus()
        }
    }

    // MARK: - GPS perdido (B19)

    /// Cuenta el plazo; si no llega ninguna ubicación, la app lo dice.
    private func watchGPS() {
        gpsWatchdog?.cancel()
        let timeout = gpsLostTimeout
        gpsWatchdog = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled, let self, self.isTripActive else { return }
            self.gpsWatchdog = nil
            self.isGPSLost = true
            if self.isAppInBackground { self.tripEngine.noticeGPSLost() }
        }
    }

    private func handleLocationFailure() {
        guard isTripActive, gpsWatchdog == nil, !isGPSLost else { return }
        watchGPS()
    }

    private func gpsRecovered() {
        gpsWatchdog?.cancel()
        gpsWatchdog = nil
        guard isGPSLost else { return }
        isGPSLost = false
        tripEngine.clearGPSLostNotice()
    }

    private func stopTracking() {
        gpsWatchdog?.cancel()
        gpsWatchdog = nil
        if isGPSLost { isGPSLost = false }
        locationManager.stopTracking()
        isApproachingStop = false
        clearStep()
        distanceToStop = nil
        tripStartDistance = nil
        userCoordinate = nil
    }

    /// Estado común de cancelar el viaje o quitar el destino.
    private func resetTrip() {
        quickStartNotice = nil
        ringingArrival = nil
        wakeStopsLeft = nil
        wakeMinutesLeft = nil
        replanTask?.cancel()
        replanTask = nil
        offPlanTrack.removeAll()
        lastReplan = .distantPast
        etaTask?.cancel()
        etaTask = nil
        pendingActivation = false
        withAnimation(.busnapSpring) {
            tripEngine.cancelTrip()
            simulatedETA = nil
            routeDistance = nil
            etaUpdatedAt = nil
            routePath = []
            clearRouteStops()
            clearJourneys()
            isLoadingETA = false
            errorMessage = nil
            isPaused = false
        }
        lastETARequestTime = .distantPast
        stopTracking()
        learning.cancel()
        locationManager.recordsRoute = learning.isRecording
    }

    private func handleAuthorizationChange(_ state: LocationPermissionState) {
        guard pendingActivation else { return }
        switch state {
        case .authorizedAlways:
            errorMessage = nil
            startTrip()
        case .denied, .restricted:
            pendingActivation = false
            showError(String(localized: "Activa la ubicación para usar la alarma."), needsSettings: true)
        case .authorizedWhenInUse:
            showError(String(localized: "Pon la ubicación en \"Siempre\"."), needsSettings: true)
        case .notDetermined:
            break
        }
    }

    private func handleAlarmTriggered() {
        quickStartNotice = nil
        ringingArrival = wakeJourney == nil ? estimatedArrival : tripArrival
        if wakeStopsLeft == nil, let trip = ringingTransfer != nil ? tripEngine.activeTrip : tripEngine.alarmedTrip,
           trip.journey != nil {
            wakeStopsLeft = trip.currentLeg?.wakeStops(trip.stopsBefore) ?? trip.stopsBefore
            if trip.wakesByMinutes, let leg = trip.currentLeg {
                let distance = leg.wakeDistance(minutesBefore: trip.leadTimeMinutes)
                wakeStopsLeft = leg.stopsWithin(distance)
                wakeMinutesLeft = leg.wakeMinutes(trip.leadTimeMinutes)
            }
        }
        // En el cambio de camión el GPS sigue: falta el siguiente tramo.
        if ringingTransfer != nil {
            return
        }
        etaTask?.cancel()
        // `stopTracking()` borra la distancia, y al deslizar hace falta.
        overshootClosest = distanceToStop ?? .infinity
        stopTracking()
    }

    /// Estima la ruta hacia el destino. Una petición nueva cancela la anterior,
    /// así nunca se muestra el ETA de un destino previo.
    private func fetchETA(for destination: Destination, from currentLocation: CLLocation? = nil) {
        etaTask?.cancel()
        if simulatedETA == nil { isLoadingETA = true }
        let mode = settings.travelMode

        etaTask = Task {
            defer { if !Task.isCancelled { isLoadingETA = false } }
            do {
                let estimate = try await routeEstimator.estimateRoute(to: destination, from: currentLocation, mode: mode)
                try Task.checkCancellation()
                simulatedETA = estimate.expectedTravelTime
                if isTripActive { tripEngine.armSafetyNet(expectedTravelTime: estimate.expectedTravelTime) }
                routeDistance = estimate.distance
                isETAApproximate = estimate.isApproximate
                etaUpdatedAt = .now
                if !estimate.path.isEmpty, estimate.path != routePath, selectedJourney == nil {
                    routePath = estimate.path
                    loadRouteStops()
                }
                if errorMessage != nil, !errorNeedsSettings { errorMessage = nil }
            } catch is CancellationError {
                // Reemplazada por una petición más reciente.
            } catch {
                guard !Task.isCancelled else { return }
                showError(error.localizedDescription, needsSettings: false)
            }
        }
    }

    /// Lejos de los camiones del plan y a velocidad de camión: busca en cuál vas
    /// y, si también te acerca, el aviso sigue a ese.
    private func watchForOtherBus(_ trip: ActiveTrip, at location: CLLocation) {
        guard let journey = trip.journey else { return }
        let onPlan = journey.legs.dropFirst(trip.transfersDone).contains { $0.isNear(location.coordinate) }
        if onPlan { offPlanTrack.removeAll() }
        guard !onPlan, location.speed >= RoutePlanner.ridingSpeed else { return }
        offPlanTrack = Array((offPlanTrack + [location.coordinate]).suffix(5))
        guard offPlanTrack.count >= 3, replanTask == nil, Date.now.timeIntervalSince(lastReplan) > 20 else { return }
        lastReplan = .now
        let track = offPlanTrack, planner = transitPlanner, alternatives = journeys
        let destination = trip.destination.coordinate, done = trip.transfersDone
        replanTask = Task { [weak self] in
            let found = await planner.replan(journey, after: done, alternatives: alternatives,
                                             track: track, destination: destination)
            guard let self else { return }
            replanTask = nil
            guard !Task.isCancelled, isTripActive, let found, tripEngine.activeTrip?.journey == journey else { return }
            tripEngine.replaceJourney(found.journey, atLeg: found.leg)
            offPlanTrack.removeAll()
            if !journeys.contains(found.journey) { journeys.insert(found.journey, at: 0) }
            hasSearchedJourneys = true
            chooseJourney(found.journey)
        }
    }

    /// Con ruta del Va y Ven: vas en el camión y faltan las paradas elegidas o
    /// menos para bajarte. Por si el GPS saltó la cuenta, también a 100 m de la parada.
    private func wakesAtStop(_ trip: ActiveTrip, at coordinate: CLLocationCoordinate2D) -> Bool {
        guard let journey = trip.journey, var leg = trip.currentLeg else { return false }
        // Lejos del camión que toca y ya en uno posterior: el cambio no sonó, pero lo hiciste.
        if !leg.isNear(coordinate),
           let later = journey.legs.indices.dropFirst(trip.transfersDone + 1)
               .first(where: { journey.legs[$0].stopsLeft(from: coordinate) != nil }) {
            tripEngine.advance(toLeg: later)
            leg = journey.legs[later]
        }
        if let left = leg.stopsLeft(from: coordinate) {
            let meters = leg.distanceLeft(from: coordinate)
            let isTime = trip.wakesByMinutes
                ? meters <= leg.wakeDistance(minutesBefore: trip.leadTimeMinutes)
                : left <= leg.wakeStops(trip.stopsBefore)
            if isTime {
                wakeStopsLeft = left
                wakeMinutesLeft = trip.wakesByMinutes ? max(1, Int((meters / leg.metersPerMinute).rounded())) : nil
                return true
            }
        }
        let stop = leg.alight
        let near = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            .distance(from: CLLocation(latitude: stop.latitude, longitude: stop.longitude)) < arrivalThreshold
        if near { wakeStopsLeft = 1 }
        return near
    }

    /// Publica la distancia solo si cambia lo que se ve: cada asignación a una
    /// propiedad observada vuelve a evaluar la hoja del viaje.
    private func publishDistance(_ distance: CLLocationDistance?, at coordinate: CLLocationCoordinate2D) {
        let rounded = distance.map { ($0 / 10).rounded() * 10 }
        if rounded != distanceToStop {
            distanceToStop = rounded
            userCoordinate = coordinate
            if tripStartDistance == nil, isTripActive { tripStartDistance = rounded }
            updateStopsAhead(from: coordinate)
        }
        let approaching = distance.map { $0 < 500 } ?? false
        if approaching != isApproachingStop { isApproachingStop = approaching }
    }

    /// Actualiza la proximidad, dispara la llegada a 100 m y refresca el ETA cada 60 s.
    private func processLocationUpdate(_ location: CLLocation) {
        learning.add(location)
        if checkOvershoot(location) { return }
        gpsRecovered()
        let distance = locationManager.distanceToDestination
        publishDistance(distance, at: location.coordinate)

        guard isTripActive else { return }

        if let trip = tripEngine.activeTrip { watchForOtherBus(trip, at: location) }
        if let trip = tripEngine.activeTrip, wakesAtStop(trip, at: location.coordinate) {
            // Después de ponerse al día: el viaje pudo pasar ya al último camión.
            if tripEngine.activeTrip?.pendingTransfer != nil {
                tripEngine.triggerTransfer()
            } else {
                tripEngine.triggerArrival()
            }
            return
        }

        if let distance, distance < arrivalDistance {
            tripEngine.triggerArrival()
            return
        }

        updateStep(at: location.coordinate, speed: location.speed)

        guard !isPaused, !isAppInBackground, let destination = selectedDestination else { return }

        let now = Date()
        if now.timeIntervalSince(lastETARequestTime) >= etaRefreshInterval {
            lastETARequestTime = now
            fetchETA(for: destination, from: location)
        }
    }
}

// MARK: - Permission State

extension MapDashboardViewModel {

    var permissionState: LocationPermissionState {
        locationManager.permissionState
    }
}

// MARK: - SearchSuggestion

/// Elemento de sugerencia presentado en la lista del sheet inferior.
enum SearchSuggestion: Identifiable {

    /// Sugerencia de autocompletado mientras se escribe.
    case completion(PlaceSuggestion)

    /// Un lugar real obtenido de MKLocalSearch.
    case place(PlaceResult)

    /// Un destino favorito guardado por el usuario.
    case favorite(Destination)

    /// Una parada de autobús del directorio local.
    case stop(BusStop)

    /// Coordenadas pegadas en el buscador.
    case point(Destination)

    var id: String {
        switch self {
        case .completion(let suggestion): return "cmp_\(suggestion.id)"
        case .place(let place): return place.id
        case .favorite(let dest): return "fav_\(dest.latitude)_\(dest.longitude)"
        case .stop(let stop): return "stop_\(stop.id)"
        case .point(let dest): return "point_\(dest.latitude)_\(dest.longitude)"
        }
    }
}
