//
//  BusNapFlowUITests.swift
//  BusNapUITests
//
//  Flujos de punta a punta desde un estado limpio (permisos sin decidir).
//  Si el hilo principal se bloquea, XCUITest no logra obtener la jerarquía
//  de la app y la prueba falla por tiempo de espera.
//

import XCTest

final class BusNapFlowUITests: XCTestCase {

    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // La guía rápida (B6) tiene sus propias pruebas; aquí se salta.
        app.launchArguments += ["-busnap.guide.done", "YES"]
        app.resetAuthorizationStatus(for: .location)
    }

    // MARK: - Helpers

    /// Pulsa un botón de una alerta del sistema si aparece.
    @discardableResult
    private func tapSystemAlert(_ labels: [String], timeout: TimeInterval = 8) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for label in labels {
                let button = springboard.buttons[label]
                if button.exists {
                    button.tap()
                    // Mientras la alerta se abre, iOS ignora el toque: se insiste hasta que se cierre.
                    if button.waitForNonExistence(timeout: 1) { return true }
                }
            }
            usleep(200_000)
        }
        return false
    }

    private var searchField: XCUIElement { app.textFields["¿Dónde te bajas?"] }

    private func assertResponsive(_ element: XCUIElement, _ message: String,
                                  timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(message) (no interactuable)", file: file, line: line)
    }

    // MARK: - Tests

    @MainActor
    func testFreshLaunchIsResponsive() {
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])

        assertResponsive(searchField, "La barra de búsqueda debe aparecer tras el arranque")
        searchField.tap()
        searchField.typeText("Plaza")
        XCTAssertEqual(searchField.value as? String, "Plaza", "El campo debe aceptar texto sin congelarse")
    }

    @MainActor
    func testFreshLaunchWithPermissionDeniedIsResponsive() {
        app.launch()
        tapSystemAlert(["No permitir", "Don’t Allow", "Don't Allow"])

        assertResponsive(searchField, "La app debe seguir usable sin permiso de ubicación")
        assertResponsive(app.buttons["Configuración"], "El botón de ajustes debe responder")
        app.buttons["Configuración"].tap()
        assertResponsive(app.buttons["Listo"], "Ajustes debe abrirse")
        app.buttons["Listo"].tap()
        assertResponsive(searchField, "Debe volver al mapa")
    }

    @MainActor
    func testFullTripFlow() {
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(searchField, "Mapa listo")

        // Elegir destino tocando el mapa, alejado antes: a una cuadra ya estarías en
        // la zona de la alarma y sonaría al iniciar.
        app.maps.firstMatch.pinch(withScale: 0.1, velocity: -3)
        sleep(2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.15)).tap()
        let start = app.buttons["Iniciar viaje"]
        assertResponsive(start, "Tocar el mapa debe abrir la configuración del viaje")

        // Iniciar: pide "Siempre" y el viaje arranca al concederlo.
        start.tap()
        tapSystemAlert(["Cambiar a Permitir siempre", "Change to Always Allow",
                        "Permitir siempre", "Always Allow"])
        tapSystemAlert(["Permitir", "Allow"], timeout: 5) // notificaciones

        let finish = app.buttons["Terminar viaje"]
        assertResponsive(finish, "El viaje debe quedar activo", timeout: 15)

        finish.tap()
        assertResponsive(searchField, "Terminar debe volver a la búsqueda")
    }

    /// A5: la alarma se apaga deslizando aunque la animación no haya terminado, y
    /// la llegada se cierra con "Listo".
    @MainActor
    func testSlideStopsAlarmDuringDawn() {
        app.launchArguments += ["-demo", "alarm"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        tapSystemAlert(["Cambiar a Permitir siempre", "Change to Always Allow", "Permitir siempre", "Always Allow"], timeout: 2)

        let slider = app.buttons["Detener alarma: ya desperté"]
        XCTAssertTrue(slider.waitForExistence(timeout: 12), "Debe sonar la alarma")
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))

        let done = app.buttons["Listo"]
        assertResponsive(done, "Al llegar a la parada sube la hoja con Listo", timeout: 6)
        XCTAssertFalse(slider.exists, "El deslizador ya no debe estar")
        done.tap()
        assertResponsive(searchField, "Listo vuelve al mapa")
    }

    /// B6: la guía se aprende haciendo: buscar, iniciar, elegir modo y deslizar.
    @MainActor
    func testStartGuideIsInteractive() {
        app.launchArguments = ["-busnap.guide.done", "NO"]
        app.launch()

        // 1. El buscador escribe un ejemplo y el resultado se toca.
        let result = app.buttons["Walmart Paseo de Montejo"]
        assertResponsive(result, "El ejemplo de búsqueda debe mostrar un resultado", timeout: 8)
        result.tap()
        XCTAssertTrue(app.staticTexts["Listo, ahí te bajas."].waitForExistence(timeout: 3))
        app.buttons["Siguiente"].tap()

        // 2. Iniciar el viaje de ejemplo: el camión avanza y suena antes de la parada.
        let start = app.buttons["Iniciar viaje"]
        assertResponsive(start, "Debe haber un viaje de ejemplo para iniciar")
        start.tap()
        XCTAssertTrue(app.staticTexts["Bájate en la siguiente"].waitForExistence(timeout: 8),
                      "El ejemplo debe llegar a la alarma")
        app.buttons["Siguiente"].tap()

        // 3. Modo de alarma.
        assertResponsive(app.buttons["Me duermo"], "Elegir modo")
        app.buttons["Me duermo"].tap()
        app.buttons["Siguiente"].tap()

        // 4. Deslizar para apagar.
        let slider = app.buttons["Detener alarma: ya desperté"]
        assertResponsive(slider, "El riel para deslizar")
        // Desde el riel, fuera de la perilla: medio dormido no se le atina.
        let from = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        assertResponsive(app.buttons["Empezar"], "Empezar tras deslizar")
        app.buttons["Empezar"].tap()

        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(searchField, "Al terminar la guía se ve el mapa")
    }

    /// "Simular viaje" con el mapa vivo: se ve el camión y, al terminar, vuelve
    /// el punto normal de tu ubicación, sin quedarse el vehículo.
    @MainActor
    func testSimulatedRideMarkerGoesAwayAfterTrip() {
        app.launchArguments += ["-demo", "ride"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        tapSystemAlert(["Cambiar a Permitir siempre", "Change to Always Allow", "Permitir siempre", "Always Allow"], timeout: 4)
        tapSystemAlert(["Permitir", "Allow"], timeout: 3)

        let finish = app.buttons["Terminar viaje"]
        assertResponsive(finish, "El viaje simulado debe arrancar", timeout: 15)
        app.buttons["Ver mapa en vivo"].tap()

        let bus = app.descendants(matching: .any)["Tu autobús"]
        XCTAssertTrue(bus.waitForExistence(timeout: 8), "En el mapa vivo se ve el camión")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Mapa vivo con el camión simulado"
        shot.lifetime = .keepAlways
        add(shot)

        finish.tap()
        assertResponsive(searchField, "Terminar vuelve a la búsqueda")
        XCTAssertTrue(bus.waitForNonExistence(timeout: 5), "Al terminar ya no debe quedarse el camión")
    }

    /// En camión, al elegir destino se ve qué ruta tomar; en el viaje, las paradas exactas.
    @MainActor
    func testRouteSuggestionAndExactStops() {
        app.launchArguments += ["-demo", "route", "-busnap.route.travelMode", "transit"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])

        let take = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Toma la R")).firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 15), "Debe decir qué camión tomar")
        attachScreenshot("1 qué ruta tomar")

        app.buttons["Iniciar viaje"].tap()
        tapSystemAlert(["Cambiar a Permitir siempre", "Change to Always Allow", "Permitir siempre", "Always Allow"], timeout: 4)
        tapSystemAlert(["Permitir", "Allow"], timeout: 3)

        let finish = app.buttons["Terminar viaje"]
        assertResponsive(finish, "El viaje debe arrancar", timeout: 15)
        let exact = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND NOT (label CONTAINS %@)", "paradas", "≈")).firstMatch
        XCTAssertTrue(exact.waitForExistence(timeout: 20), "Con la ruta del Va y Ven, el conteo es exacto")
        attachScreenshot("2 viaje con paradas exactas")

        app.buttons["Ver mapa en vivo"].tap()
        sleep(3)
        attachScreenshot("3 mapa vivo con la ruta en su color")
        finish.tap()
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Un dedo no cae justo en el dibujo del engrane: tocar la orilla del botón
    /// debe abrir Configuración, no poner un pin en el mapa.
    @MainActor
    func testSettingsOpensFromButtonEdge() {
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        let settings = app.buttons["Configuración"]
        assertResponsive(settings, "El botón de ajustes debe estar")

        settings.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.12)).tap()

        assertResponsive(app.buttons["Listo"], "Tocar la orilla del engrane debe abrir Configuración")
        XCTAssertFalse(app.buttons["Iniciar viaje"].exists, "No debe haber puesto un pin")
    }

    /// Apple exige que el enlace "Legal" de su mapa se pueda tocar; el aviso de
    /// privacidad y los términos deben abrirse desde Configuración.
    @MainActor
    func testLegalIsReachable() {
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(searchField, "Mapa listo")
        let legal = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Legal'")).firstMatch
        XCTAssertTrue(legal.waitForExistence(timeout: 6), "El mapa lleva el enlace Legal")
        XCTAssertLessThan(legal.frame.maxY, searchField.frame.minY - 20, "La hoja no debe tapar el enlace Legal")
        // Abre los avisos de Apple en Safari, sin elegir un destino por detrás.
        legal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 6), "Legal debe abrir los avisos de Apple")
        app.activate()
        assertResponsive(searchField, "Al volver, el mapa sigue igual")
        XCTAssertFalse(app.buttons["Iniciar viaje"].exists, "Tocar Legal no debe elegir un destino")

        app.buttons["Configuración"].tap()
        for title in ["Aviso de privacidad", "Términos de uso"] {
            let row = app.buttons[title]
            for _ in 0..<6 where !row.isHittable { app.swipeUp() }
            row.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 3), "Debe abrir \(title)")
            app.navigationBars[title].buttons.firstMatch.tap()
        }
    }

    /// Mapa sin conexión: se puede elegir destino tocándolo y volver a tu ubicación.
    @MainActor
    func testOfflineMapPicksDestination() {
        app.launchArguments += ["-busnap.map.alwaysOffline", "YES"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(searchField, "Mapa listo")
        XCTAssertTrue(app.staticTexts["© OpenStreetMap"].exists, "El mapa incluido lleva su crédito")
        assertResponsive(app.buttons["Mi ubicación"], "Botón de ubicación del mapa incluido")
        app.buttons["Mi ubicación"].tap()

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
        assertResponsive(app.buttons["Iniciar viaje"], "Tocar el mapa debe abrir la configuración del viaje")
    }

    /// Editar → Borrar → Deshacer en "Mis viajes", con tres viajes guardados.
    @MainActor
    func testDeleteSavedTripAndUndo() {
        // Sin historial: con viajes de otras pruebas, Trabajo saldría como "¿Vas a Trabajo?".
        // Sin guardados: si una corrida se cortó entre Borrar y Deshacer, faltaría Trabajo.
        app.launchArguments += ["-demo", "home", "-busnap.trip.history", "", "-com.busnap.app.preferences.favorites", ""]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(searchField, "Mapa listo")
        app.swipeUp()

        assertResponsive(app.buttons["Editar"], "Mis viajes debe tener Editar")
        app.buttons["Editar"].tap()
        assertResponsive(app.buttons["Borrar Trabajo"], "Cada viaje debe tener su botón Borrar")
        app.buttons["Borrar Trabajo"].tap()

        XCTAssertTrue(app.staticTexts["Borraste Trabajo"].waitForExistence(timeout: 3), "Debe avisar qué se borró")
        XCTAssertFalse(app.buttons["Borrar Trabajo"].exists, "Trabajo ya no debe estar en la lista")

        app.buttons["Deshacer"].tap()
        assertResponsive(app.buttons["Borrar Trabajo"], "Deshacer debe devolver Trabajo")
        app.buttons["Listo"].tap()
        XCTAssertTrue(app.staticTexts["Trabajo"].waitForExistence(timeout: 3), "Trabajo vuelve a Mis viajes")
    }
}
