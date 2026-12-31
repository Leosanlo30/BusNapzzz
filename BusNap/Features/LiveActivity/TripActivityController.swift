//
//  TripActivityController.swift
//  BusNap
//
//  B8: abre, actualiza y cierra la Live Activity según el viaje. La alarma la
//  pone en primer plano; "Llegaste" se queda 2 min y se va sola.
//

import ActivityKit
import Foundation

@MainActor
final class TripActivityController {
    static let shared = TripActivityController()

    private typealias State = TripActivityAttributes.ContentState
    private var activity: Activity<TripActivityAttributes>?

    private init() {
        // Si la app se reabrió con un viaje en curso, sigue con su actividad.
        activity = Activity<TripActivityAttributes>.activities.first
    }

    func sync(place: String, alarmTitle: String = String(localized: "Bájate en la siguiente"), state: TripActivityAttributes.ContentState?) {
        guard let state else {
            end()
            return
        }
        guard let activity else {
            if state.phase == .riding { start(place: place, state: state) }
            return
        }
        let previous = activity.content.state
        guard previous != state else { return }
        let content = ActivityContent(state: state, staleDate: nil)

        switch state.phase {
        case .riding:
            Task { await activity.update(content) }
        case .alarm:
            // La alarma enciende la pantalla y expande la isla, una sola vez.
            let alert = previous.phase == .alarm ? nil
                : AlertConfiguration(title: "\(alarmTitle)", body: "Ya casi llegas a \(place).", sound: .default)
            Task { await activity.update(content, alertConfiguration: alert) }
        case .arrived:
            Task { await activity.end(content, dismissalPolicy: .after(.now.addingTimeInterval(120))) }
            self.activity = nil
        }
    }

    private func start(place: String, state: State) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Una sola actividad: cualquier resto de un viaje anterior se cierra.
        for old in Activity<TripActivityAttributes>.activities {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        activity = try? Activity.request(attributes: TripActivityAttributes(destinationName: place),
                                         content: ActivityContent(state: state, staleDate: nil),
                                         pushType: nil)
    }

    private func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
