//
//  TripStep.swift
//  BusNap
//
//  Qué te toca hacer ahora en el viaje, una cosa a la vez: camina, espera,
//  duerme. Solo cambia lo que se dice; la alarma está activa desde el inicio.
//

import CoreLocation
import Foundation

nonisolated enum TripStep: Equatable, Sendable {
    case walk(minutes: Int)
    case wait
    case ride
    /// Ya sonó para cambiar, pero sigues en el camión anterior.
    case getOff(stops: Int)

    /// Más cerca que esto ya estás en la parada.
    static let atStop: CLLocationDistance = 75

    /// Lo que falta para bajarte del camión anterior; `nil` si ya te bajaste.
    static func leaving(_ previous: RouteOption, at coordinate: CLLocationCoordinate2D) -> TripStep? {
        guard Geometry.distance(coordinate, previous.alight.coordinate) > atStop,
              let left = previous.stopsLeft(from: coordinate), left > 0 else { return nil }
        return .getOff(stops: left)
    }

    /// `aboard`: ya se sabía que vas en este camión. Un alto o un desvío no te
    /// bajan de él; volver a la parada donde lo tomabas, sí. `streets`: lo que falta
    /// por las calles, si se sabe.
    static func current(_ leg: RouteOption, at coordinate: CLLocationCoordinate2D,
                        speed: CLLocationSpeed, aboard: Bool, streets: CLLocationDistance? = nil) -> TripStep {
        let toBoard = Geometry.distance(coordinate, leg.board.coordinate)
        if leg.stopsLeft(from: coordinate) != nil {
            // Sin velocidad manda la posición. Y tan lejos de la parada, no fue a pie.
            let moves = speed < 0 || speed >= RoutePlanner.ridingSpeed
            if aboard || moves || toBoard > RoutePlanner.maxWalk { return .ride }
        }
        if toBoard <= atStop { return .wait }
        return aboard ? .ride : .walk(minutes: leg.walking(toBoard: toBoard, streets: streets).walkMinutesToBoard)
    }

    /// Sin una ruta que seguir por pasos. A pie vas despierto: nunca se dice "duerme".
    static func calmTitle(onFoot: Bool, isApproaching: Bool) -> String {
        if isApproaching { return String(localized: "Ya casi llegas") }
        return onFoot ? String(localized: "Sigue caminando") : String(localized: "Ya puedes dormir")
    }

    /// "Camina a tu parada", "Espera la R105", "Ya puedes dormir".
    func title(_ leg: RouteOption) -> String {
        switch self {
        case .walk: String(localized: "Camina a tu parada")
        case .wait: String(localized: "Espera \(leg.route.called)")
        case .ride: String(localized: "Ya puedes dormir")
        case .getOff(1): String(localized: "Bájate en la siguiente")
        case .getOff(let stops): String(localized: "Bájate en \(stops) paradas")
        }
    }

    /// Dónde o cuándo, en un renglón.
    func detail(_ leg: RouteOption, place: String, at date: Date) -> String {
        switch self {
        case .walk(let minutes):
            let pass = leg.times?.next(after: date.addingTimeInterval(Double(minutes) * 60))
            return leg.board.displayName + (pass.map { " · " + String(localized: "Horario \(StopTimes.clock($0.board))") } ?? "")
        case .wait:
            if let line = leg.times?.line(arriving: date) { return line }
            // Clave propia: "En 2 paradas" y "En La Chaya Maya" no se traducen igual.
            return leg.learned == nil ? String(localized: "en.lugar", defaultValue: "En \(leg.board.displayName)") : leg.board.displayName
        case .ride: return String(localized: "Bajas en \(place)")
        case .getOff: return String(localized: "Luego toma \(leg.route.called)")
        }
    }
}

extension RouteOption {
    /// Lo que falta del recorrido según el ritmo programado o el que se aprendió; `nil` sin ninguno.
    nonisolated func timeLeft(from coordinate: CLLocationCoordinate2D) -> TimeInterval? {
        if let learned { return distanceLeft(from: coordinate) / max(learned.metersPerMinute, 1) * 60 }
        guard let pass = times?.passes.first, let length = rideAlongs.last, length > 0 else { return nil }
        let along = Geometry.nearest(to: coordinate, on: ridePath, alongs: rideAlongs).along
        return pass.alight.timeIntervalSince(pass.board) * (length - along) / length
    }
}
