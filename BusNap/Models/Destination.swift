import CoreLocation

nonisolated struct Destination: Equatable, Hashable, Codable {
    var name: String?
    var latitude: Double
    var longitude: Double
    var icon: String?
    /// Nombre de un `TripColor`. Opcional: los favoritos antiguos no lo tienen.
    var color: String?

    init(name: String? = nil, latitude: Double, longitude: Double, icon: String? = nil) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.icon = icon
    }

    init(stop: BusStop) {
        self.init(name: stop.displayName, latitude: stop.latitude, longitude: stop.longitude, icon: "bus.fill")
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Dos destinos son "el mismo lugar" si están a menos de ~10 m.
    /// Evita duplicados en favoritos y recientes por diferencias de redondeo.
    func isSamePlace(as other: Destination) -> Bool {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude)) < 10
    }

    /// Para recientes: "Walmart" de ida y "Walmart" de vuelta son dos paradas,
    /// pero en la lista es el mismo lugar.
    func looksSame(as other: Destination) -> Bool {
        if isSamePlace(as: other) { return true }
        guard let name, name == other.name else { return false }
        return CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude)) < 100
    }
}
