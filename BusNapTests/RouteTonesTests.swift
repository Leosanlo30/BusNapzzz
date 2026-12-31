//
//  RouteTonesTests.swift
//  BusNapTests
//
//  El aviso de la alarma va en el color de tu ruta. Con las 159 rutas se tiene
//  que leer: texto ≥ 4.5:1; la línea ≥ 3:1, de día y de noche.
//

import Foundation
import Testing
@testable import BusNap

struct RouteTonesTests {
    private func routes() throws -> [RouteTag] {
        let url = try #require(Bundle.main.url(forResource: "rutas_merida", withExtension: "json"))
        let network = try TransitNetwork(data: Data(contentsOf: url))
        return network.routes.map(RouteTag.init)
    }

    private func expectReadable(_ tones: RouteTones, _ name: String) {
        #expect(Contrast.ratio(tones.onBlock, tones.blockStart) >= 4.5, "\(name): texto al inicio del bloque")
        #expect(Contrast.ratio(tones.onBlock, tones.blockEnd) >= 4.5, "\(name): texto al final del bloque")
        #expect(Contrast.ratio(tones.onBadge, tones.badge) >= 4.5, "\(name): su número")
        #expect(Contrast.ratio(tones.line.dark, Tones.notice.dark) >= 3, "\(name): la línea, de noche")
        #expect(Contrast.ratio(tones.line.light, Tones.notice.light) >= 3, "\(name): la línea, de día")
    }

    @Test("El aviso se lee con el color de cualquier ruta")
    func everyRoute() throws {
        let routes = try routes()
        #expect(routes.count > 150)
        for route in routes { expectReadable(RouteTones(route), route.name) }
    }

    @Test("Sin ruta, el aviso va en agua y también se lee")
    func withoutRoute() {
        expectReadable(RouteTones(nil), "Sin ruta")
        #expect(RouteTones(nil) == RouteTones(RouteTag(name: "", color: "0E8A8C", textColor: "FFFFFF")))
    }

    @Test("Una ruta clara conserva su color, con letra oscura")
    func lightRoute() {
        let r71 = RouteTones(RouteTag(name: "R71", color: "FDD22B", textColor: "000000"))
        #expect(r71.blockStart == 0xFDD22B)
        #expect(r71.onBlock == 0x06191D)
    }

    @Test("La R64 es naranja oscuro: lleva letra blanca aunque la oficial sea negra")
    func darkRouteWithBlackText() {
        #expect(RouteTones(RouteTag(name: "R64", color: "B45C18", textColor: "000000")).onBlock == 0xFFFFFF)
    }

    @Test("Los tonos guardan el matiz: el rojo de la R105 sigue siendo rojo")
    func keepsHue() {
        let r105 = RouteTones(RouteTag(name: "R105", color: "B71C50", textColor: "FFFFFF"))
        #expect(r105.blockStart == 0x9F1645)
        #expect(r105.blockEnd == 0x640C29)
        #expect(r105.line.dark == 0xE55D7D)
    }
}
