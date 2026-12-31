//
//  TripTicket.swift
//  BusNap
//
//  El boleto que se imprime al llegar: tu ruta, dónde subiste y bajaste, y
//  cuánto viajaste. Las paradas solo se ven en ese momento: el boleto que se
//  queda en "Tu semana" va sin ellas. También sale en el aviso de la pantalla
//  de bloqueo, y por eso vive aquí.
//

import Foundation

/// Un viaje que llegó a su alarma: cuándo, cuánto duró y en qué ruta. No guarda a dónde.
nonisolated struct FinishedTrip: Codable, Hashable, Sendable {
    let date: Date
    let minutes: Int
    /// BusNap vio que el camión siguió de largo ("Te pasaste").
    var missed = false
    /// Las rutas que tomaste, en orden. `nil`: sin ruta conocida, o de antes de los boletos.
    var routes: [RouteTag]?
    /// Fue a pie.
    var onFoot: Bool?
}

nonisolated struct TripTicket: Equatable, Identifiable, Sendable {
    let trip: FinishedTrip
    var board: String?
    var alight: String?
    /// B10: hito de minutos tranquilos cruzado en este viaje.
    var milestone: Int?

    var id: Date { trip.date }
    var routes: [RouteTag] { trip.routes ?? [] }

    /// Sin ruta conocida, el boleto dice cómo viajaste.
    var fallbackTitle: String { trip.onFoot == true ? String(localized: "A pie") : String(localized: "Viaje") }

    /// El cielo de la hora en que llegaste.
    var sky: TicketSky { TicketSky(at: trip.date) }

    /// "mié 30 dic"
    var day: String { trip.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    var duration: String { trip.minutes < 1 ? "< 1 min" : CalmMinutes.duration(trip.minutes) }

    /// Si te pasaste de parada, no se presume.
    var caption: String { trip.missed ? String(localized: "de viaje") : String(localized: "de viaje tranquilo") }

    var spoken: String {
        [routes.isEmpty ? fallbackTitle : String(localized: "Ruta \(routes.map(\.name).formatted(.list(type: .and)))"),
         day,
         board.map { String(localized: "Subiste en \($0)") },
         alight.map { String(localized: "Bajaste en \($0)") },
         "\(duration) \(caption)",
         milestone.map(CalmMinutes.milestoneLine)]
            .compactMap(\.self).joined(separator: ". ")
    }
}

/// Lo que se ve por la ventana del boleto. Las horas son las de Mérida, donde el
/// sol sale entre 5:20 y 6:40 y se mete entre 5:40 y 6:45 todo el año.
nonisolated enum TicketSky: CaseIterable, Sendable {
    case dawn, day, dusk, night

    init(at date: Date, calendar: Calendar = .current) {
        self = switch calendar.component(.hour, from: date) {
        case 5..<8: .dawn
        case 8..<17: .day
        case 17..<19: .dusk
        default: .night
        }
    }
}
