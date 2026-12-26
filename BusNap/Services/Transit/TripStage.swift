//
//  TripStage.swift
//  BusNap
//
//  En qué tramo vas y cuánto llevas: camina, espera, duerme y baja. Avanza solo
//  con lo que se sabe: tu posición y el horario. Nunca por tiempo inventado.
//

import CoreLocation
import Foundation

nonisolated struct TripStage: Equatable, Sendable {
    enum Kind: Int, CaseIterable, Sendable { case walk, wait, ride, getOff }

    let kind: Kind
    /// De 0 a 1, en pasos de 2 %: menos veces se vuelve a dibujar.
    let fraction: Double

    init(_ kind: Kind, _ fraction: Double) {
        self.kind = kind
        self.fraction = (min(max(fraction.isFinite ? fraction : 0, 0), 1) * 50).rounded() / 50
    }

    /// - Parameters:
    ///   - leg: el camión que toca.
    ///   - previous: el camión del que te estás bajando, si es el caso.
    ///   - wake: metros antes de la bajada en que suena.
    static func current(_ step: TripStep, on leg: RouteOption, leaving previous: RouteOption?,
                        at coordinate: CLLocationCoordinate2D, wake: (RouteOption) -> CLLocationDistance) -> TripStage {
        switch step {
        case .walk:
            // `walkToBoard` es la caminata del plan. Si empezaste más lejos, va en 0.
            let left = Geometry.distance(coordinate, leg.board.coordinate)
            return TripStage(.walk, 1 - left / max(leg.walkToBoard, 1))
        case .wait:
            return TripStage(.wait, 0)
        case .ride:
            let ride = (leg.rideAlongs.last ?? 0) - wake(leg)
            return TripStage(.ride, 1 - (leg.distanceLeft(from: coordinate) - wake(leg)) / max(ride, 1))
        case .getOff:
            guard let previous else { return TripStage(.getOff, 0) }
            return TripStage(.getOff, 1 - previous.distanceLeft(from: coordinate) / max(wake(previous), 1))
        }
    }

    /// Lo que llevas esperando, de lo que falta según el horario.
    static func waiting(since start: Date, until board: Date, at date: Date) -> TripStage {
        TripStage(.wait, date.timeIntervalSince(start) / max(board.timeIntervalSince(start), 1))
    }
}

/// Qué parte del mapa importa ahora, detrás del viaje.
nonisolated enum TripFocus: Equatable, Sendable {
    /// Todo el recorrido.
    case route
    /// De donde estás a la parada donde te subes.
    case board(from: RouteCoordinate, to: RouteCoordinate, route: TransitNetwork.Route)
    /// Lo último antes de bajarte.
    case alight(from: RouteCoordinate, to: RouteCoordinate)

    var target: RouteCoordinate? {
        switch self {
        case .route: nil
        case .board(_, let to, _), .alight(_, let to): to
        }
    }
}
