import Foundation
import CoreLocation

/// Parada de autobús de Mérida, Yucatán (datos de OpenStreetMap).
nonisolated struct BusStop: Identifiable, Equatable, Sendable, Codable {
    let id: String
    let name: String
    /// Número pintado en la parada ("2795"), o vacío si no se conoce.
    let code: String
    let latitude: Double
    let longitude: Double
    let routeNames: [String]

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Nombre visible: las paradas sin nombre se identifican por su ruta.
    var displayName: String {
        name.isEmpty ? routeNames.first.map { String(localized: "Parada de la \($0)") } ?? String(localized: "Parada") : name
    }

    /// "Parada 2795, R64 y R903"
    var detail: String {
        let stop = code.isEmpty ? String(localized: "Parada") : String(localized: "Parada \(code)")
        guard !routeNames.isEmpty else { return stop }
        return "\(stop), \(routeNames.formatted(.list(type: .and)))"
    }
}
