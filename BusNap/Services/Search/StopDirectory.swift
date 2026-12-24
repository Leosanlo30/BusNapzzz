//
//  StopDirectory.swift
//  BusNap
//

import OSLog
import Foundation
import CoreLocation

/// Búsqueda de paradas locales. Funciona sin conexión.
protocol StopSearching: Sendable {
    func stops(matching query: String, near latitude: Double?, _ longitude: Double?, limit: Int) async -> [BusStop]
    func nearestStop(toLatitude latitude: Double, longitude: Double, within meters: Double) async -> BusStop?
    /// Paradas dentro de un rectángulo (B11: las que rodean la ruta).
    func stops(inLatitudes latitudes: ClosedRange<Double>, longitudes: ClosedRange<Double>) async -> [BusStop]
}

/// Directorio de paradas de Mérida, incluido en la app.
///
/// Es un `actor` para leer y buscar fuera del hilo principal. El archivo se
/// carga en la primera consulta, no al abrir la app.
/// `paradas_merida.json` se genera con `Data/build_stops.py`.
actor StopDirectory: StopSearching {

    private nonisolated struct Row: Decodable {
        let id: String
        let n: String
        let c: String
        let a: Double
        let o: Double
        let r: [String]
    }

    private struct Entry {
        let stop: BusStop
        let name: String
        /// Nombre, número y rutas, ya normalizados.
        let haystack: String
    }

    private let url: URL?
    private var cached: [Entry]?

    init(url: URL? = Bundle.main.url(forResource: "paradas_merida", withExtension: "json")) {
        self.url = url
    }

    /// Todas las palabras deben aparecer en el nombre, el número o la ruta,
    /// así "r903 plaza" encuentra las plazas por las que pasa la R903.
    func stops(matching query: String, near latitude: Double?, _ longitude: Double?, limit: Int) -> [BusStop] {
        let words = Self.normalize(query).split(separator: " ").map(String.init)
        guard !words.isEmpty, words.joined().count >= 2 else { return [] }

        let matches = entries().filter { entry in words.allSatisfy(entry.haystack.contains) }
        let first = words[0]
        let ranked = matches.map { entry in
            (stop: entry.stop,
             rank: Self.rank(entry.stop, name: entry.name, for: first),
             distance: Self.distance(entry.stop, latitude, longitude))
        }
        return ranked
            .sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.distance < $1.distance }
            .prefix(limit)
            .map(\.stop)
    }

    func stops(inLatitudes latitudes: ClosedRange<Double>, longitudes: ClosedRange<Double>) -> [BusStop] {
        entries().map(\.stop).filter { latitudes.contains($0.latitude) && longitudes.contains($0.longitude) }
    }

    func nearestStop(toLatitude latitude: Double, longitude: Double, within meters: Double) -> BusStop? {
        entries()
            .map { (stop: $0.stop, distance: Self.distance($0.stop, latitude, longitude)) }
            .filter { $0.distance <= meters }
            .min { $0.distance < $1.distance }?
            .stop
    }

    // MARK: - Privado

    private func entries() -> [Entry] {
        if let cached { return cached }
        var loaded: [Entry] = []
        do {
            guard let url else { throw CocoaError(.fileNoSuchFile) }
            loaded = try JSONDecoder().decode([Row].self, from: Data(contentsOf: url)).map { row in
                let stop = BusStop(id: row.id, name: row.n, code: row.c,
                                   latitude: row.a, longitude: row.o, routeNames: row.r)
                let name = Self.normalize(stop.displayName)
                let rest = Self.normalize(([row.c] + row.r).joined(separator: " "))
                return Entry(stop: stop, name: name, haystack: "\(name) \(rest)")
            }
        } catch {
            Log.search.error("No se pudieron cargar las paradas: \(error.localizedDescription, privacy: .public)")
        }
        cached = loaded
        return loaded
    }

    /// Orden: número de parada exacto, después las paradas de la ruta escrita
    /// ("64" o "r64" → R64, B5), después los nombres que empiezan así.
    private nonisolated static func rank(_ stop: BusStop, name: String, for word: String) -> Int {
        if stop.code == word { return 0 }
        let isRoute = stop.routeNames.contains { route in
            normalize(route) == word || (word.allSatisfy(\.isNumber) && route.filter(\.isNumber) == word)
        }
        if isRoute { return 1 }
        return name.hasPrefix(word) ? 2 : 3
    }

    private nonisolated static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX"))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Distancia en metros. Aproximación plana, suficiente dentro de una ciudad.
    private nonisolated static func distance(_ stop: BusStop, _ latitude: Double?, _ longitude: Double?) -> Double {
        guard let latitude, let longitude else { return 0 }
        let dy = (stop.latitude - latitude) * 111_320
        let dx = (stop.longitude - longitude) * 111_320 * cos(latitude * .pi / 180)
        return (dx * dx + dy * dy).squareRoot()
    }
}

// MARK: - Coordenadas pegadas

enum CoordinateParser {
    /// Reconoce "21.0298, -89.6263", el formato que copian Apple Maps y Google Maps.
    static func parse(_ text: String) -> CLLocationCoordinate2D? {
        let pattern = /^\s*(-?\d{1,2}\.\d+)\s*[,\s]\s*(-?\d{1,3}\.\d+)\s*$/
        guard let match = text.wholeMatch(of: pattern),
              let latitude = Double(match.1), let longitude = Double(match.2) else { return nil }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
    }
}
