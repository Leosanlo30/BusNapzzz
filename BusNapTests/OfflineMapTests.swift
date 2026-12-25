//
//  OfflineMapTests.swift
//  BusNapTests
//
//  Mapa incluido: que el archivo se lea completo, que las calles caigan en su
//  lugar y que salga solo cuando debe.
//

import CoreLocation
import MapKit
import Testing
import UIKit
@testable import BusNap

@MainActor
struct OfflineMapTests {

    @Test("El archivo se lee completo")
    func loads() throws {
        let map = try #require(OfflineMap.merida)
        #expect(map.lines.count > 15_000)
        #expect(map.shapes.count > 500)
        #expect(map.places.contains { $0.name == "Mérida" })
        #expect(map.names.contains("Paseo de Montejo"))
    }

    @Test("Un archivo cortado o ajeno no truena: no hay mapa")
    func damaged() throws {
        let url = try #require(Bundle.main.url(forResource: "mapa_merida", withExtension: "bin"))
        let data = try Data(contentsOf: url)
        #expect(OfflineMap(data: data.prefix(data.count / 2)) == nil)
        #expect(OfflineMap(data: Data("hola".utf8)) == nil)
        #expect(OfflineMap(data: Data()) == nil)
    }

    @Test("Casi todas las paradas quedan dentro del mapa y junto a una calle")
    func stopsOnStreets() async throws {
        let map = try #require(OfflineMap.merida)
        let all = await StopDirectory().stops(inLatitudes: -90...90, longitudes: -180...180)
        // Las rutas de la ATY llegan a Progreso y otros municipios, fuera del mapa sin conexión.
        let stops = all.filter { OfflineMap.covers($0.coordinate) }
        #expect(stops.count > 2_500)
        #expect(Double(stops.count) > Double(all.count) * 0.95)
        let near = stops.filter { stop in
            let point = MKMapPoint(stop.coordinate)
            let reach = 60 * MKMapPointsPerMeterAtLatitude(stop.latitude)
            return !map.lines(in: CGRect(x: point.x - reach, y: point.y - reach, width: reach * 2, height: reach * 2)).isEmpty
        }
        // Si la proyección estuviera corrida, casi ninguna tendría calle a 60 m.
        #expect(Double(near.count) > Double(stops.count) * 0.97)
    }

    @Test("Sale sin internet o si se pide siempre, y solo en Mérida")
    func policy() {
        #expect(OfflineMapPolicy.shouldUse(isOffline: true, always: false, isInsideMerida: true))
        #expect(OfflineMapPolicy.shouldUse(isOffline: false, always: true, isInsideMerida: true))
        #expect(!OfflineMapPolicy.shouldUse(isOffline: false, always: false, isInsideMerida: true))
        #expect(!OfflineMapPolicy.shouldUse(isOffline: true, always: true, isInsideMerida: false))
        #expect(OfflineMap.covers(CLLocationCoordinate2D(latitude: 20.9674, longitude: -89.6237)))
        #expect(!OfflineMap.covers(CLLocationCoordinate2D(latitude: 21.1619, longitude: -86.8515)), "Cancún queda fuera")
    }

    @Test("En el fondo del viaje, el destino queda arriba y a la distancia correcta", arguments: [0.0, 45, 137, 270])
    func projection(degrees: Double) {
        let center = MKMapPoint(CLLocationCoordinate2D(latitude: 20.97, longitude: -89.62))
        let heading = degrees * .pi / 180
        let projection = OfflineMapPainter.Projection(center: CGPoint(x: center.x, y: center.y), scale: 0.01,
                                                      heading: heading, size: CGSize(width: 400, height: 800))
        let ahead = MKMapPoint(x: center.x + 10_000 * sin(heading), y: center.y - 10_000 * cos(heading))
        let point = projection.point(for: ahead.coordinate)
        #expect(abs(point.x - 200) < 0.1)
        #expect(abs(point.y - 300) < 0.1)
    }

    @Test("Los nombres nunca quedan de cabeza ni en una calle donde no caben")
    func labelSpots() throws {
        let west = OfflineMapPainter.spots(on: [CGPoint(x: 100, y: 0), CGPoint(x: 0, y: 0)], width: 40, every: 1_000)
        #expect(west.count == 1)
        #expect(abs(try #require(west.first).angle) < 0.001)
        #expect(OfflineMapPainter.spots(on: [.zero, CGPoint(x: 30, y: 0)], width: 40, every: 1_000).isEmpty)
        let corner = [CGPoint.zero, CGPoint(x: 50, y: 0), CGPoint(x: 50, y: 50)]
        #expect(OfflineMapPainter.spots(on: corner, width: 40, every: 1_000).isEmpty)
    }
}
