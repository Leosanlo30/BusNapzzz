//
//  TripHistoryStore.swift
//  BusNap
//

import Foundation

/// Cuándo se inició cada viaje, por lugar (B5: viaje habitual). Solo en el teléfono.
protocol TripHistoryStoring {
    func starts(for destination: Destination) -> [Date]
    func recordStart(_ date: Date, for destination: Destination)
}

struct UserDefaultsTripHistory: TripHistoryStoring {
    private let defaults: UserDefaults
    private let key = "busnap.trip.history"
    /// Basta con los últimos viajes para saber si un lugar es habitual.
    private let keepPerPlace = 10

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func starts(for destination: Destination) -> [Date] {
        all()[PlaceFeedback.key(for: destination)] ?? []
    }

    func recordStart(_ date: Date, for destination: Destination) {
        var history = all()
        let place = PlaceFeedback.key(for: destination)
        history[place] = Array(((history[place] ?? []) + [date]).suffix(keepPerPlace))
        guard let data = try? JSONEncoder().encode(history) else { return }
        defaults.set(data, forKey: key)
    }

    private func all() -> [String: [Date]] {
        guard let data = defaults.data(forKey: key),
              let history = try? JSONDecoder().decode([String: [Date]].self, from: data) else { return [:] }
        return history
    }
}

/// Un lugar es habitual con 3 viajes en las últimas 2 semanas: "repetir el viaje de ayer".
enum HabitualTripPolicy {
    static let window: TimeInterval = 14 * 86_400
    static let minimumTrips = 3

    static func isHabitual(_ starts: [Date], now: Date = .now) -> Bool {
        recentCount(starts, now: now) >= minimumTrips
    }

    static func recentCount(_ starts: [Date], now: Date = .now) -> Int {
        starts.filter { now.timeIntervalSince($0) <= window }.count
    }
}
