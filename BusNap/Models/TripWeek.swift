//
//  TripWeek.swift
//  BusNap
//
//  "Tu semana": los viajes que BusNap cuidó, por día. Aparece solo si hubo
//  viajes y nunca dice lo que no hiciste. Sin rachas.
//

import Foundation

/// Un viaje que llegó a su alarma: cuándo, cuánto duró y en qué ruta. No guarda a dónde.
nonisolated struct FinishedTrip: Codable, Equatable, Sendable {
    let date: Date
    let minutes: Int
    /// BusNap vio que el camión siguió de largo ("Te pasaste").
    var missed = false
    /// Las rutas que tomaste, en orden. `nil`: sin ruta conocida, o de antes de los boletos.
    var routes: [RouteTag]?
    /// Fue a pie.
    var onFoot: Bool?
}

nonisolated struct TripWeek: Equatable, Sendable {
    struct Day: Equatable, Identifiable, Sendable {
        let id: Int
        /// "L", "M", "X"…
        let letter: String
        /// "lunes", para VoiceOver.
        let name: String
        let trips: Int
    }

    let days: [Day]
    let minutes: Int
    let missed: Int
    /// Los de la semana que se muestra, del más nuevo al más viejo: "Tus boletos".
    let log: [FinishedTrip]
    /// `false`: es la semana pasada, y se queda hasta tu primer viaje de esta.
    let isCurrent: Bool

    var trips: Int { days.reduce(0) { $0 + $1.trips } }

    init?(_ log: [FinishedTrip], now: Date = .now, calendar base: Calendar = .current) {
        var calendar = base
        calendar.firstWeekday = 2
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now),
              let previousStart = calendar.date(byAdding: .day, value: -7, to: current.start) else { return nil }
        let thisWeek = log.filter { $0.date >= current.start && $0.date < current.end }
        let lastWeek = log.filter { $0.date >= previousStart && $0.date < current.start }
        let shown = thisWeek.isEmpty ? lastWeek : thisWeek
        guard !shown.isEmpty else { return nil }

        let start = thisWeek.isEmpty ? previousStart : current.start
        let names = [(String(localized: "letra.lunes", defaultValue: "L"), String(localized: "lunes")),
                     (String(localized: "letra.martes", defaultValue: "M"), String(localized: "martes")),
                     (String(localized: "letra.miércoles", defaultValue: "X"), String(localized: "miércoles")),
                     (String(localized: "letra.jueves", defaultValue: "J"), String(localized: "jueves")),
                     (String(localized: "letra.viernes", defaultValue: "V"), String(localized: "viernes")),
                     (String(localized: "letra.sábado", defaultValue: "S"), String(localized: "sábado")),
                     (String(localized: "letra.domingo", defaultValue: "D"), String(localized: "domingo"))]
        days = names.enumerated().map { offset, name in
            let day = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            return Day(id: offset, letter: name.0, name: name.1,
                       trips: shown.count { calendar.isDate($0.date, inSameDayAs: day) })
        }
        minutes = shown.reduce(0) { $0 + $1.minutes }
        missed = shown.count { $0.missed }
        self.log = shown.sorted { $0.date > $1.date }
        isCurrent = !thisWeek.isEmpty
    }

    var title: String { isCurrent ? String(localized: "Tu semana") : String(localized: "Tu semana pasada") }

    /// Si en alguno te pasaste, no se presume.
    var headline: String {
        guard missed == 0 else { return trips == 1 ? String(localized: "1 viaje") : String(localized: "\(trips) viajes") }
        return trips == 1 ? String(localized: "1 viaje tranquilo") : String(localized: "\(trips) viajes tranquilos")
    }

    var detail: String? {
        let time = minutes > 0 ? CalmMinutes.duration(minutes) : nil
        guard missed == 0 else { return time.map { String(localized: "\($0) de camino") } }
        return time.map { String(localized: "\($0), sin pasarte de parada") } ?? String(localized: "Sin pasarte de parada")
    }

    /// Solo los días con viajes.
    var spokenDays: String {
        days.filter { $0.trips > 0 }.map { "\($0.name), \($0.trips)" }.joined(separator: "; ")
    }
}
