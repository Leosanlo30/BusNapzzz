//
//  RutaSimuladaTests.swift
//  BusNapTests
//
//  La ruta simulada (Rutas/san-juan-a-paseo-montejo.gpx) sirve para probar
//  la app a mano en el simulador. Estas pruebas aseguran que sigue siendo útil:
//  empieza fuera de la zona de alarma y termina en la parada.
//

import CoreLocation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct RutaSimuladaTests {

    /// Parada "Walmart Paseo de Montejo" (OpenStreetMap).
    static let destino = CLLocation(latitude: 20.985623, longitude: -89.616544)

    static func cargarRuta() throws -> [CLLocation] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Rutas/san-juan-a-paseo-montejo.gpx")
        let gpx = try String(contentsOf: url, encoding: .utf8)
        let patron = /lat="(-?[0-9.]+)" lon="(-?[0-9.]+)"/
        return gpx.matches(of: patron).compactMap { match in
            guard let lat = Double(match.1), let lon = Double(match.2) else { return nil }
            return CLLocation(latitude: lat, longitude: lon)
        }
    }

    @Test("La ruta tiene puntos suficientes")
    func tienePuntos() throws {
        #expect(try Self.cargarRuta().count >= 10)
    }

    @Test("Empieza fuera de la zona de alarma de 5 min en autobús")
    func empiezaFueraDeLaAlarma() throws {
        let ruta = try Self.cargarRuta()
        let radio = TripEngine.alarmRadius(forLeadTimeMinutes: 5, mode: .transit)
        let inicio = try #require(ruta.first)
        #expect(inicio.distance(from: Self.destino) > radio + 200)
    }

    @Test("Termina a menos de 100 m de la parada, donde suena la llegada")
    func terminaEnLaParada() throws {
        let fin = try #require(try Self.cargarRuta().last)
        #expect(fin.distance(from: Self.destino) < 100)
    }

    @Test("Se acerca a la parada sin retroceder al final del viaje")
    func seAcercaAlFinal() throws {
        let ruta = try Self.cargarRuta()
        let distancias = ruta.suffix(5).map { $0.distance(from: Self.destino) }
        #expect(zip(distancias, distancias.dropFirst()).allSatisfy { $0 > $1 })
    }

    @Test("Los tramos miden menos de 500 m y la ruta entre 2.5 y 4 km")
    func longitudes() throws {
        let ruta = try Self.cargarRuta()
        let tramos = zip(ruta, ruta.dropFirst()).map { $0.distance(from: $1) }
        #expect(tramos.allSatisfy { $0 < 500 })
        let total = tramos.reduce(0, +)
        #expect((2_500...4_000).contains(total))
    }
}
