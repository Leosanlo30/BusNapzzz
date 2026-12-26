//
//  TripWeek.swift
//  BusNap
//
//  "Tu semana": los viajes que BusNap cuidó, por día. Aparece solo si hubo
//  viajes y nunca dice lo que no hiciste. Sin rachas.
//

import Foundation

/// Un viaje que llegó a su alarma: cuándo y cuánto duró. No guarda a dónde.
nonisolated struct FinishedTrip: Codable, Equatable, Sendable {
    let date: Date
    let minutes: Int
    /// BusNap vio que el camión siguió de largo ("Te pasaste").
    var missed = false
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
        let names = [("L", "lunes"), ("M", "martes"), ("X", "miércoles"), ("J", "jueves"),
                     ("V", "viernes"), ("S", "sábado"), ("D", "domingo")]
        days = names.enumerated().map { offset, name in
            let day = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            return Day(id: offset, letter: name.0, name: name.1,
                       trips: shown.count { calendar.isDate($0.date, inSameDayAs: day) })
        }
        minutes = shown.reduce(0) { $0 + $1.minutes }
        missed = shown.count { $0.missed }
        isCurrent = !thisWeek.isEmpty
    }

    var title: String { isCurrent ? "Tu semana" : "Tu semana pasada" }

    /// Si en alguno te pasaste, no se presume.
    var headline: String {
        let count = trips == 1 ? "1 viaje" : "\(trips) viajes"
        guard missed == 0 else { return count }
        return count + (trips == 1 ? " tranquilo" : " tranquilos")
    }

    var detail: String? {
        let time = minutes > 0 ? CalmMinutes.duration(minutes) : nil
        guard missed == 0 else { return time.map { "\($0) de camino" } }
        return time.map { "\($0), sin pasarte de parada" } ?? "Sin pasarte de parada"
    }

    /// Solo los días con viajes.
    var spokenDays: String {
        days.filter { $0.trips > 0 }.map { "\($0.name), \($0.trips)" }.joined(separator: "; ")
    }
}
