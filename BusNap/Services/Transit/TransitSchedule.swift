//
//  TransitSchedule.swift
//  BusNap
//
//  Horarios programados del GTFS de la ATY: cada cuánto pasa una ruta y a qué
//  hora está programada en tu parada. No dicen dónde viene el camión.
//

import Foundation

/// Los días en que corre un grupo de salidas.
nonisolated struct TransitService: Sendable {
    /// De lunes a domingo.
    let weekdays: [Bool]
    /// Como en el GTFS: 20261221.
    let start: Int
    let end: Int
    let added: Set<Int>
    let removed: Set<Int>

    func runs(on day: ServiceDay) -> Bool {
        if removed.contains(day.number) { return false }
        if added.contains(day.number) { return true }
        return (start...max(start, end)).contains(day.number) && weekdays[day.weekday]
    }
}

/// Un día de servicio en Mérida, sin importar la zona horaria del teléfono.
nonisolated struct ServiceDay: Sendable {
    let number: Int
    /// 0 es lunes.
    let weekday: Int
    let midnight: TimeInterval

    init(containing date: Date, adding days: Int = 0) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Merida") ?? .current
        let start = calendar.startOfDay(for: date)
        let day = calendar.date(byAdding: .day, value: days, to: start) ?? start
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: day)
        number = (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
        weekday = ((parts.weekday ?? 2) + 5) % 7
        midnight = day.timeIntervalSinceReferenceDate
    }
}

/// Los pasos programados de una ruta por tu parada, desde que se buscó.
nonisolated struct StopTimes: Equatable, Sendable, Codable {
    struct Pass: Equatable, Sendable, Codable {
        /// Por la parada donde te subes.
        let board: Date
        /// Por la parada donde te bajas.
        let alight: Date
    }

    /// Los que quedan hoy, en orden.
    let passes: [Pass]
    let firstTomorrow: Date?

    /// El primero que alcanzas si llegas a la parada a esa hora.
    func next(after date: Date) -> Pass? {
        passes.first { $0.board >= date }
    }

    /// Cada cuántos minutos pasa alrededor de esa hora; `nil` si ya solo queda uno.
    func headway(at date: Date) -> Int? {
        Self.headway(passes.map(\.board.timeIntervalSinceReferenceDate), at: date.timeIntervalSinceReferenceDate)
            .map { max(1, Int(($0 / 60).rounded())) }
    }

    /// Lo que se espera en promedio al llegar a la parada a esa hora, en segundos.
    func wait(arriving date: Date) -> TimeInterval? {
        Self.wait(passes.map(\.board.timeIntervalSinceReferenceDate), arriving: date.timeIntervalSinceReferenceDate)
    }

    /// Ventana para calcular la frecuencia: la de esta hora, no la de todo el día.
    private static let window: TimeInterval = 90 * 60

    /// Segundos entre camiones, pesando más los huecos largos: si pasan dos juntos
    /// y luego nada en 20 min, a quien llega le toca la espera larga.
    static func headway(_ times: [TimeInterval], at now: TimeInterval) -> TimeInterval? {
        guard let first = times.firstIndex(where: { $0 >= now }) else { return nil }
        let ahead = times[first...]
        let near = ahead.prefix { $0 <= now + window }
        let used = near.count >= 3 ? near : ahead.prefix(3)
        let gaps = zip(used, used.dropFirst()).map { $1 - $0 }
        let total = gaps.reduce(0, +)
        guard total > 0 else { return nil }
        return gaps.reduce(0) { $0 + $1 * $1 } / total
    }

    /// Media frecuencia; o lo que falta de verdad si aún no empieza el servicio o
    /// solo queda un camión. `nil` si hoy ya no pasa.
    static func wait(_ times: [TimeInterval], arriving now: TimeInterval) -> TimeInterval? {
        guard let next = times.first(where: { $0 >= now }) else { return nil }
        guard let headway = headway(times, at: now), next - now <= headway * 1.5 else { return next - now }
        return headway / 2
    }

    // MARK: Textos

    static var overToday: String { String(localized: "Hoy ya no pasa") }
    static var overByThen: String { String(localized: "A esa hora ya no pasa") }

    /// Cuánto antes del último camión se avisa que ya casi no hay.
    private static let lastCall: TimeInterval = 60 * 60

    /// "Cada 9 min · Horario 2:32 p.m." para quien llega a la parada a esa
    /// hora: el que alcanza, no el que va a perder.
    func line(arriving date: Date) -> String {
        guard let next = next(after: date) else {
            guard let firstTomorrow else { return Self.overToday }
            return String(localized: "\(Self.overToday) · Mañana \(Self.clock(firstTomorrow))")
        }
        let time = Self.clock(next.board)
        guard let last = passes.last, last != next else { return String(localized: "Último \(time)") }
        guard let headway = headway(at: date), next.board.timeIntervalSince(date) <= Double(headway) * 90 else {
            return String(localized: "Horario \(time)")
        }
        if last.board.timeIntervalSince(date) <= Self.lastCall {
            return String(localized: "Cada \(headway) min · Último \(Self.clock(last.board))")
        }
        return String(localized: "Cada \(headway) min · Horario \(time)")
    }

    static func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

/// Las salidas de un día, listas para preguntar por cualquier parada.
nonisolated struct Timetable: Sendable {
    let now: Date
    private let network: TransitNetwork
    private let days: [(day: ServiceDay, services: Set<Int>)]
    private let tomorrow: (day: ServiceDay, services: Set<Int>)

    /// `nil` si el paquete no trae los horarios de ese día: mejor nada que inventar.
    init?(_ network: TransitNetwork, at now: Date) {
        let today = ServiceDay(containing: now)
        guard network.hasTimetable(for: today) else { return nil }
        self.now = now
        self.network = network
        // Las salidas de ayer que pasan de medianoche siguen siendo de hoy.
        days = [ServiceDay(containing: now, adding: -1), today].map { ($0, network.services(on: $0)) }
        let next = ServiceDay(containing: now, adding: 1)
        tomorrow = (next, network.hasTimetable(for: next) ? network.services(on: next) : [])
    }

    /// Horas a las que un recorrido pasa por una de sus paradas, desde ahora.
    func passes(pattern: Int, at position: Int) -> [TimeInterval] {
        rides(pattern: pattern, from: position, to: position, on: days).map(\.board)
    }

    /// Los pasos de todos los recorridos de la ruta que van de una parada a la otra.
    func stopTimes(route: Int, from board: Int, to alight: Int) -> StopTimes {
        func all(_ days: [(day: ServiceDay, services: Set<Int>)]) -> [(board: TimeInterval, alight: TimeInterval)] {
            network.patterns.indices.filter { network.patterns[$0].route == route }.flatMap { index in
                let stops = network.patterns[index].stops
                guard let end = stops.lastIndex(of: alight),
                      let start = stops[..<end].lastIndex(of: board) else { return [(board: TimeInterval, alight: TimeInterval)]() }
                return rides(pattern: index, from: start, to: end, on: days)
            }.sorted { $0.board < $1.board }
        }
        func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }
        return StopTimes(passes: all(days).map { .init(board: date($0.board), alight: date($0.alight)) },
                         firstTomorrow: all([tomorrow]).first.map { date($0.board) })
    }

    private func rides(pattern index: Int, from start: Int, to end: Int,
                       on days: [(day: ServiceDay, services: Set<Int>)]) -> [(board: TimeInterval, alight: TimeInterval)] {
        let pattern = network.patterns[index]
        let from = now.timeIntervalSinceReferenceDate
        var result: [(board: TimeInterval, alight: TimeInterval)] = []
        for (day, services) in days {
            for group in pattern.departures where services.contains(group.service) {
                let pace = pattern.paces[group.pace]
                for time in group.starts {
                    let board = day.midnight + time + pace[start]
                    if board >= from { result.append((board, day.midnight + time + pace[end])) }
                }
            }
        }
        return result.sorted { $0.board < $1.board }
    }
}
