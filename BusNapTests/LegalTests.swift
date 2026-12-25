//
//  LegalTests.swift
//  BusNapTests
//
//  Lo que Apple y la ley piden que esté dentro de la app.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct LegalTests {

    @Test("Los documentos están en la app, completos y sin datos pendientes", arguments: LegalDocument.Kind.allCases)
    func documents(kind: LegalDocument.Kind) throws {
        let document = try #require(LegalDocument.load(kind))
        #expect(!document.title.isEmpty)
        #expect(document.sections.count > 5)
        #expect(!String(describing: document).contains("PENDIENTE"), "Falta un dato del responsable")
    }

    @Test("El aviso dice qué recibe Apple y cómo ejercer los derechos ARCO")
    func privacyContents() throws {
        let text = String(describing: try #require(LegalDocument.load(.privacy)))
        for topic in ["Mapas de Apple", "ARCO", "revocar tu consentimiento", "borra la app", "pantalla bloqueada"] {
            #expect(text.contains(topic), "Falta: \(topic)")
        }
    }

    @Test("Los términos dicen de dónde salen las rutas y que la app es independiente")
    func termsContents() throws {
        let text = String(describing: try #require(LegalDocument.load(.terms)))
        for topic in ["Agencia de Transporte de Yucatán", "OpenStreetMap", "no está afiliada", "No garantiza"] {
            #expect(text.contains(topic), "Falta: \(topic)")
        }
    }

    @Test("Títulos, viñetas y párrafos se separan bien")
    func parsing() {
        let document = LegalDocument(kind: .terms, markdown: "# Hola\n\nFecha\n\n## Uno\n\nTexto\n\n- a\n- b\n")
        #expect(document.title == "Hola")
        #expect(document.sections.map(\.title) == [nil, "Uno"])
        #expect(document.sections[1].blocks == [.paragraph("Texto"), .bullet("a"), .bullet("b")])
    }

    @Test("El manifiesto de privacidad va en la app y declara UserDefaults")
    func manifest() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try #require(NSDictionary(contentsOf: url))
        #expect(plist["NSPrivacyTracking"] as? Bool == false)
        let apis = try #require(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(apis.first?["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults")
    }

    @Test("Los recorridos de prueba no se publican con la app")
    func noTestRoutes() {
        #expect(Bundle.main.urls(forResourcesWithExtension: "gpx", subdirectory: nil)?.isEmpty ?? true)
    }
}
