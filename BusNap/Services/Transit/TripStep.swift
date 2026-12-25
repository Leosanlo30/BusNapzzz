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
    /// bajan de él; volver a la parada donde lo tomabas, sí.
    static func current(_ leg: RouteOption, at coordinate: CLLocationCoordinate2D,
                        speed: CLLocationSpeed, aboard: Bool) -> TripStep {
        let toBoard = Geometry.distance(coordinate, leg.board.coordinate)
        if leg.stopsLeft(from: coordinate) != nil {
            // Sin velocidad manda la posición. Y tan lejos de la parada, no fue a pie.
            let moves = speed < 0 || speed >= RoutePlanner.ridingSpeed
            if aboard || moves || toBoard > RoutePlanner.maxWalk { return .ride }
        }
        if toBoard <= atStop { return .wait }
        return aboard ? .ride : .walk(minutes: leg.walking(toBoard: toBoard).walkMinutesToBoard)
    }

    /// "Camina 3 min", "Espera la R105", "Ya vas en la R105. Duerme".
    func title(_ leg: RouteOption) -> String {
        switch self {
        case .walk(let minutes): "Camina \(minutes) min"
        case .wait: "Espera la \(leg.route.name)"
        case .ride: "Ya vas en la \(leg.route.name). Duerme"
        case .getOff(let stops): stops == 1 ? "Bájate en la siguiente" : "Bájate en \(stops) paradas"
        }
    }

    /// Lo que ayuda a hacer ese paso. `alarmStops`: paradas para que suene;
    /// `change`: la ruta a la que cambias después, si hay.
    func detail(_ leg: RouteOption, alarmStops: Int?, change: String?, place: String, at date: Date) -> String {
        switch self {
        case .walk(let minutes):
            let pass = leg.times?.next(after: date.addingTimeInterval(Double(minutes) * 60))
            // La hora ya termina en punto: "2:32 p.m."
            let time = pass.map { ", programada a las \(StopTimes.clock($0.board))" } ?? "."
            return "A \(leg.board.displayName). Ahí pasa la \(leg.route.name)\(time)"
        case .getOff:
            return leg.walkToBoard < 40 ? "Ahí tomas la \(leg.route.name)."
                : "Camina \(leg.walkMinutesToBoard) min a \(leg.board.displayName) y toma la \(leg.route.name)."
        case .wait:
            return leg.times.map { $0.line(arriving: date) } ?? "En \(leg.board.displayName), rumbo a \(place)."
        case .ride:
            guard let alarmStops else { return "Te despierto antes de \(leg.alight.displayName)." }
            let stops = alarmStops <= 1 ? "1 parada" : "\(alarmStops) paradas"
            return "Te despierto en \(stops)" + (change.map { " para cambiar a la \($0)." } ?? ".")
        }
    }
}

extension RouteOption {
    /// Lo que falta del recorrido según el ritmo programado; `nil` sin horarios.
    nonisolated func timeLeft(from coordinate: CLLocationCoordinate2D) -> TimeInterval? {
        guard let pass = times?.passes.first, let length = rideAlongs.last, length > 0 else { return nil }
        let along = Geometry.nearest(to: coordinate, on: ridePath, alongs: rideAlongs).along
        return pass.alight.timeIntervalSince(pass.board) * (length - along) / length
    }
}
