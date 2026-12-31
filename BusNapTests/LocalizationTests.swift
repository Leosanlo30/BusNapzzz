//
//  LocalizationTests.swift
//  BusNapTests
//
//  El español es el idioma de origen; el inglés vive en `Shared/Localizable.xcstrings`.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct LocalizationTests {

    private func english(_ table: String) throws -> [String: String] {
        let url = try #require(Bundle.main.url(forResource: table, withExtension: "strings", subdirectory: nil, localization: "en"))
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    /// "%1$@ de %lld" → ["%@", "%lld"]
    private func arguments(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(@|lld|%)/).map { "%\($0.output.1)" }.sorted()
    }

    @Test("Cada texto en inglés lleva los mismos datos que en español")
    func sameArguments() throws {
        let texts = try english("Localizable")
        #expect(texts.count > 350)
        for (key, value) in texts {
            #expect(!value.isEmpty, "Vacío: \(key)")
            // Las claves con nombre propio ("en.lugar") no son el texto en español.
            guard !["en.", "letra."].contains(where: key.hasPrefix) else { continue }
            #expect(arguments(key) == arguments(value), "\(key) → \(value)")
        }
    }

    @Test("Lo que se lee medio dormido está en inglés")
    func essentials() throws {
        let texts = try english("Localizable")
        #expect(texts["¿A dónde vas?"] == "Where are you going?")
        #expect(texts["Iniciar viaje"] == "Start trip")
        #expect(texts["¡Despierta!"] == "Wake up!")
        #expect(texts["Bájate en la siguiente"] == "Get off at the next stop")
        #expect(texts["en.lugar"] == "At %@" && texts["En %@"] == "In %@", "\"En\" un lugar no es \"en\" 2 paradas")
        for caption in StartGuide.captions { #expect(texts[caption.text] != nil, "Falta: \(caption.text)") }
    }

    @Test("Los permisos se piden en los dos idiomas", arguments: ["en", "es"])
    func permissions(language: String) throws {
        let url = try #require(Bundle.main.url(forResource: "InfoPlist", withExtension: "strings", subdirectory: nil, localization: language))
        let texts = try #require(NSDictionary(contentsOf: url) as? [String: String])
        for key in ["NSLocationWhenInUseUsageDescription", "NSLocationAlwaysAndWhenInUseUsageDescription"] {
            #expect(texts[key]?.contains("BusNap") == true, "\(language): \(key)")
        }
    }
}
