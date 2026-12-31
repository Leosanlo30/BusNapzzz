//
//  TripTicket+Journey.swift
//  BusNap
//
//  El boleto y el letrero salen de la red de rutas, que solo conoce la app.
//

import Foundation

extension TripTicket {
    /// El boleto de un viaje que acaba de llegar. En una ruta que tú enseñaste, la
    /// parada de subida es un punto sin nombre: no se inventa uno.
    init(_ finished: FinishedTrip, journey: Journey?, milestone: Int?) {
        self.init(trip: finished, milestone: milestone)
        guard let journey, journey.learned == nil else { return }
        board = journey.first.board.displayName
        alight = journey.last.alight.displayName
    }
}

extension RouteTag {
    init(_ route: TransitNetwork.Route) {
        self.init(name: route.name, color: route.color, textColor: route.textColor)
    }
}
