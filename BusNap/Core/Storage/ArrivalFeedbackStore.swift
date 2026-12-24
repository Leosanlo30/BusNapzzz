//
//  ArrivalFeedbackStore.swift
//  BusNap
//

import Foundation

/// Guarda lo aprendido de cada lugar (B2). Todo queda en el teléfono.
protocol ArrivalFeedbackStoring {
    func record(for destination: Destination) -> PlaceFeedback
    func save(_ record: PlaceFeedback, for destination: Destination)
}

struct UserDefaultsArrivalFeedbackStore: ArrivalFeedbackStoring {
    private let defaults: UserDefaults
    private let key = "busnap.arrival.feedback"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func record(for destination: Destination) -> PlaceFeedback {
        all()[PlaceFeedback.key(for: destination)] ?? PlaceFeedback()
    }

    func save(_ record: PlaceFeedback, for destination: Destination) {
        var records = all()
        records[PlaceFeedback.key(for: destination)] = record
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: key)
    }

    private func all() -> [String: PlaceFeedback] {
        guard let data = defaults.data(forKey: key),
              let records = try? JSONDecoder().decode([String: PlaceFeedback].self, from: data) else { return [:] }
        return records
    }
}
