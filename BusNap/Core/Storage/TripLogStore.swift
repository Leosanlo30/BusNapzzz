//
//  TripLogStore.swift
//  BusNap
//

import Foundation

/// Los viajes de esta semana y la pasada, para "Tu semana". Solo en el teléfono.
protocol TripLogStoring {
    func load() -> [FinishedTrip]
    func save(_ trips: [FinishedTrip])
}

struct UserDefaultsTripLog: TripLogStoring {
    /// Dos semanas bastan; lo más viejo se borra solo.
    static let window: TimeInterval = 15 * 86_400

    private let defaults: UserDefaults
    private let key = "busnap.trip.log"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> [FinishedTrip] {
        guard let data = defaults.data(forKey: key),
              let trips = try? JSONDecoder().decode([FinishedTrip].self, from: data) else { return [] }
        return trips
    }

    func save(_ trips: [FinishedTrip]) {
        let recent = trips.filter { Date.now.timeIntervalSince($0.date) <= Self.window }
        guard let data = try? JSONEncoder().encode(recent) else { return }
        defaults.set(data, forKey: key)
    }
}
