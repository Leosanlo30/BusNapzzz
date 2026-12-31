//
//  Arrival.swift
//  BusNap
//

import Foundation

/// Respuesta a "¿Te desperté a tiempo?" (B2).
enum WakeFeedback: String, CaseIterable, Identifiable, Sendable {
    case tooEarly
    case onTime
    case tooLate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .tooEarly: String(localized: "Muy pronto")
        case .onTime: String(localized: "A tiempo")
        case .tooLate: String(localized: "Muy tarde")
        }
    }
}

/// La llegada que se muestra después de deslizar "ya desperté" (B1).
struct Arrival: Equatable {
    let destination: Destination
    let minutesTraveled: Int
    /// Aviso con el que sonó esta vez.
    let leadTimeMinutes: Int
    /// Si esta llegada pregunta "¿Te desperté a tiempo?".
    let asksFeedback: Bool
    var feedback: WakeFeedback?
    /// Aviso que se usará la próxima vez en este lugar, tras responder.
    var learnedLeadTimeMinutes: Int?
    /// B10: hito de minutos tranquilos cruzado en este viaje.
    var milestone: Int? = nil
    /// El boleto que se imprime al llegar.
    var ticket: TripTicket? = nil
    /// El viaje iba con alarma silenciosa: la llegada tampoco hace ruido.
    let isSilent: Bool

    var placeName: String { destination.name ?? String(localized: "tu parada") }
}

/// Lo que BusNap sabe de un lugar: cuántas llegadas lleva, si se ignoró la
/// pregunta y qué aviso aprendió.
struct PlaceFeedback: Codable, Equatable {
    var trips = 0
    var ignoredInARow = 0
    var leadTimeMinutes: Int?

    /// Clave por lugar: coordenadas a 4 decimales (≈ 11 m), la misma escala
    /// con la que la app decide que dos destinos son el mismo sitio.
    nonisolated static func key(for destination: Destination) -> String {
        String(format: "%.4f,%.4f", destination.latitude, destination.longitude)
    }
}

/// Cuándo preguntar y qué aprender. Preguntar en cada viaje sería insistir:
/// se pregunta en los 3 primeros viajes a un lugar y después 1 de cada 5, y
/// se deja de preguntar si se ignora dos veces seguidas.
enum ArrivalFeedbackPolicy {
    static let leadTimeRange = 1...19

    /// `record.trips` ya cuenta la llegada actual.
    static func shouldAsk(_ record: PlaceFeedback) -> Bool {
        guard record.ignoredInARow < 2 else { return false }
        return record.trips <= 3 || record.trips % 5 == 0
    }

    static func learnedLeadTime(current: Int, answer: WakeFeedback) -> Int {
        let next = switch answer {
        case .tooEarly: current - 1
        case .onTime: current
        case .tooLate: current + 1
        }
        return min(max(next, leadTimeRange.lowerBound), leadTimeRange.upperBound)
    }

    /// La app dice qué hizo con la respuesta.
    static func reply(to answer: WakeFeedback, from old: Int, to new: Int) -> String {
        if answer == .onTime { return String(localized: "Seguimos con \(new) min antes.") }
        if new == old { return String(localized: "\(new) min antes es el límite.") }
        return String(localized: "La próxima vez, \(new) min antes.")
    }
}
