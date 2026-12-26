//
//  RecentPlace.swift
//  BusNap
//
//  Un reciente con lo que hace falta para reconocerlo: qué es y dónde queda.
//

import CoreLocation

struct RecentPlace: Identifiable, Equatable {
    let destination: Destination
    let title: String
    let subtitle: String
    let icon: String
    /// Llegadas con BusNap a este lugar.
    let visits: Int

    var id: String { PlaceFeedback.key(for: destination) }
    /// Con tres viajes ya es de los tuyos.
    var isFrequent: Bool { visits >= 3 }
    var visitsLine: String { "Fuiste \(visits) veces" }

    /// Hasta dónde se busca una parada para decir "cerca de".
    static let searchRadius: CLLocationDistance = 1_500
    private static let sameStop: CLLocationDistance = 40
    private static let near: CLLocationDistance = 400

    init(_ destination: Destination, stop: BusStop?, visits: Int) {
        self.destination = destination
        self.visits = visits
        let name = destination.name ?? "Destino"
        // Un código postal solo, "97302", no le dice nada a nadie.
        title = name.wholeMatch(of: /\d{5}/) == nil ? name : "Código postal \(name)"

        guard let stop else {
            subtitle = ""
            icon = destination.icon == "bus.fill" ? "bus.fill" : "mappin"
            return
        }
        let meters = CLLocation(latitude: destination.latitude, longitude: destination.longitude)
            .distance(from: CLLocation(latitude: stop.latitude, longitude: stop.longitude))
        if meters <= Self.sameStop {
            icon = "bus.fill"
            subtitle = Self.routesLine(stop.routeNames)
        } else {
            icon = "mappin"
            subtitle = meters <= Self.near ? "Cerca de \(stop.displayName)"
                : "A \(Self.distance(meters)) de \(stop.displayName)"
        }
    }

    static func routesLine(_ all: [String]) -> String {
        // En OpenStreetMap hay claves internas, como "R10002", que ningún camión lleva escritas.
        let known = all.filter { $0.filter(\.isNumber).count <= 3 }
        let routes = known.isEmpty ? all : known
        return switch routes.count {
        case 0: "Parada"
        case 1: "Pasa la \(routes[0])"
        case 2, 3: "Pasan \(routes.formatted(.list(type: .and).locale(Locale(identifier: "es_MX"))))"
        default: "Pasan \(routes.prefix(3).joined(separator: ", ")) y más"
        }
    }

    private static func distance(_ meters: CLLocationDistance) -> String {
        let rounded = Int((meters / 100).rounded()) * 100
        if rounded < 1_000 { return "\(rounded) m" }
        return "\((meters / 1_000).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "es_MX")))) km"
    }
}
