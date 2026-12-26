//
//  SharedTrips.swift
//  BusNap
//
//  Lo que la app comparte con sus widgets (B21) por el grupo de apps: los
//  viajes guardados y el viaje en curso. Solo nombre, ícono y hora: nunca la ubicación.
//

import Foundation

/// Un viaje guardado, visto desde el widget.
nonisolated struct SharedFavorite: Codable, Hashable, Identifiable, Sendable {
    /// Coordenadas a 4 decimales: la misma clave que usa la app por lugar.
    let id: String
    let name: String
    let icon: String
    /// Nombre de un `TripColor`: el mismo color que en "Mis viajes".
    let color: String
    /// "Te aviso 5 min antes": lo que la app recuerda de ese lugar.
    let summary: String

    var tripColor: TripColor { TripColor(rawValue: color) ?? .turquesa }
}

/// El viaje en curso, para que el widget diga a qué hora suena.
nonisolated struct SharedTripState: Codable, Equatable, Sendable {
    let destinationName: String
    let alarmAt: Date?
    let arriveAt: Date?
    /// Con ruta del Va y Ven: el camión y cuántas paradas faltan para que suene.
    var route: RouteTag? = nil
    var alarmStops: Int? = nil
    var isOnFoot: Bool? = nil

    var wakeVerb: String { TripActivityAttributes.ContentState.wakeVerb(onFoot: isOnFoot) }
}

nonisolated enum SharedTrips {
    static let appGroup = "group.com.leonardo.BusNap"
    static let widgetKind = "BusNapTrips"

    private static let favoritesKey = "busnap.shared.favorites"
    private static let tripKey = "busnap.shared.trip"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static func key(latitude: Double, longitude: Double) -> String {
        String(format: "%.4f,%.4f", latitude, longitude)
    }

    static func favorites() -> [SharedFavorite] {
        guard let data = defaults.data(forKey: favoritesKey) else { return [] }
        return (try? JSONDecoder().decode([SharedFavorite].self, from: data)) ?? []
    }

    static func save(_ favorites: [SharedFavorite]) {
        defaults.set(try? JSONEncoder().encode(favorites), forKey: favoritesKey)
    }

    static func trip() -> SharedTripState? {
        guard let data = defaults.data(forKey: tripKey) else { return nil }
        return try? JSONDecoder().decode(SharedTripState.self, from: data)
    }

    static func save(trip: SharedTripState?) {
        if let trip {
            defaults.set(try? JSONEncoder().encode(trip), forKey: tripKey)
        } else {
            defaults.removeObject(forKey: tripKey)
        }
    }
}
