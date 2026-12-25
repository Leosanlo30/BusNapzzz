//
//  TripPhase.swift
//  BusNap
//
//  En qué momento del viaje vas. La app no dice "duerme" si aún caminas a la parada.
//

import CoreLocation

nonisolated enum TripPhase: Equatable, Sendable {
    /// Falta llegar a la parada de subida.
    case walk(stop: String, route: String)
    /// Ya estás en la parada: falta que pase tu camión.
    case wait(route: String)
    case ride
    case near
    case gpsLost

    /// Junto a la parada: a esto ya no se le llama caminar.
    static let atStop: CLLocationDistance = 90
    /// Más lejos que esto de la parada de subida ya no se sabe si caminas.
    static let walkable: CLLocationDistance = RoutePlanner.maxWalk * 2

    static func now(at coordinate: CLLocationCoordinate2D?, leg: RouteOption?, hasBoarded: Bool,
                    isNear: Bool, isGPSLost: Bool) -> TripPhase {
        if isGPSLost { return .gpsLost }
        if let coordinate, let leg, !hasBoarded, leg.stopsLeft(from: coordinate) == nil {
            let distance = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                .distance(from: CLLocation(latitude: leg.board.coordinate.latitude, longitude: leg.board.coordinate.longitude))
            if distance <= atStop { return .wait(route: leg.route.name) }
            if distance <= walkable { return .walk(stop: leg.board.displayName, route: leg.route.name) }
        }
        return isNear ? .near : .ride
    }
}
