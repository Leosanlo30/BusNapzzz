//
//  BusNapFlowUITests.swift
//  BusNapUITests
//
//  Flujos de punta a punta desde un estado limpio (permisos sin decidir).
//  Si el hilo principal se bloquea, XCUITest no logra obtener la jerarquía
//  de la app y la prueba falla por tiempo de espera.
//

import CoreLocation
import XCTest

final class BusNapFlowUITests: XCTestCase {

    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // El video de la primera vez tiene su propia prueba; aquí se salta.
        app.launchArguments += ["-busnap.guide.done", "YES"]
        // Xcode reinstala la app entre corridas, a veces antes de que iOS escriba en
        // disco que el viaje terminó: sin esto, reaparece el de la corrida anterior.
        app.launchArguments += ["-com.busnap.app.activeTrip", ""]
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

    private var searchField: XCUIElement { app.searchFields.firstMatch }
    private var mapTab: XCUIElement { app.tabBars.buttons["Mapa"] }
    private var settingsTab: XCUIElement { app.tabBars.buttons["Ajustes"] }
    /// El enlace de Apple sobre su mapa: "Legal" o "Aviso legal", según la versión.
    private var legalLink: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Legal', 'Aviso legal'}")).firstMatch
    }

    /// Los renglones de una lista se crean al llegar a ellos.
    private func scroll(to element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    private func assertResponsive(_ element: XCUIElement, _ message: String,
                                  timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, file: file, line: line)
        // Puede seguir entrando con su animación.
        let deadline = Date().addingTimeInterval(3)
        while !element.isHittable, Date() < deadline { usleep(100_000) }
        XCTAssertTrue(element.isHittable, "\(message) (no interactuable)", file: file, line: line)
    }

    /// Si la barra o la lista aún se mueven, iOS puede dar el toque a otra cosa: se
    /// espera a que el elemento esté quieto.
    private func tapWhenStill(_ element: XCUIElement) {
        var frame = element.frame
        for _ in 0..<20 {
            usleep(250_000)
            let now = element.frame
            if now == frame { break }
            frame = now
        }
        element.tap()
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
        assertResponsive(settingsTab, "La pestaña Ajustes debe responder")
        settingsTab.tap()
        XCTAssertTrue(app.staticTexts["Falta un permiso"].waitForExistence(timeout: 5),
                      "Sin permiso, Ajustes dice que falta algo")
        // La burbuja de la barra sigue corriendo un instante después de cambiar.
        sleep(1)
        app.tabBars.buttons["Inicio"].tap()
        assertResponsive(searchField, "Debe volver a Inicio")
    }

    @MainActor
    func testFullTripFlow() {
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(mapTab, "Pestañas listas")
        mapTab.tap()
        XCTAssertTrue(legalLink.waitForExistence(timeout: 10), "Mapa listo")

        // Elegir destino tocando el mapa, alejado antes: a una cuadra ya estarías en
        // la zona de la alarma y sonaría al iniciar.
        app.maps.firstMatch.pinch(withScale: 0.1, velocity: -3)
        sleep(2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.15)).tap()
        let start = app.buttons["Iniciar viaje"]
        assertResponsive(start, "Tocar el mapa debe abrir la hoja del viaje")
        XCTAssertTrue(app.buttons["Cancelar"].exists, "La hoja se puede cancelar")

        // Iniciar: pide "Siempre" y el viaje arranca al concederlo.
        start.tap()
        tapSystemAlert(["Cambiar a Permitir siempre", "Change to Always Allow",
                        "Permitir siempre", "Always Allow"])
        tapSystemAlert(["Permitir", "Allow"], timeout: 5) // notificaciones

        let finish = app.buttons["Terminar viaje"]
        assertResponsive(finish, "El viaje debe quedar activo", timeout: 15)

        finish.tap()
        assertResponsive(app.buttons["Deshacer"], "Terminar vuelve a planear y se puede deshacer")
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
        assertResponsive(searchField, "Listo vuelve a Inicio")
    }

    /// "Enséñale tu ruta", con el GPS moviéndose: viaja, suena, llega, le pone nombre y la borra.
    @MainActor
    func testTeachesRouteInAnotherCity() {
        // Guadalajara: BusNap no trae sus rutas.
        let home = CLLocationCoordinate2D(latitude: 20.6700, longitude: -103.3500)
        func move(to point: CLLocationCoordinate2D) {
            XCUIDevice.shared.location = XCUILocation(location: CLLocation(
                coordinate: point, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, course: 0, speed: 15, timestamp: .now))
        }
        addTeardownBlock { @MainActor in
            XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 20.9674, longitude: -89.6237))
        }
        move(to: home)
        app.launchArguments += ["-demo", "learntrip", "-busnap.route.travelMode", "transit", "-busnap.alarm.mode", "silent",
                                "-busnap.alarm.escalatesSilent", "NO", "-busnap.learn.routes", "YES"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        tapSystemAlert(["Cambiar a Permitir siempre", "Change to Always Allow", "Permitir siempre", "Always Allow"], timeout: 6)
        XCTAssertTrue(app.staticTexts["Aprendiendo tu ruta"].waitForExistence(timeout: 15), "Dice que está aprendiendo")

        // 1.7 km al norte y 0.8 km al este, por la esquina, a unos 100 km/h.
        let slider = app.buttons["Detener alarma: ya desperté"]
        var hasRung = false
        let steps = 84
        for step in 1...steps {
            let part = Double(step) / Double(steps)
            move(to: CLLocationCoordinate2D(latitude: home.latitude + 0.015 * min(part / 0.66, 1),
                                            longitude: home.longitude + 0.008 * max((part - 0.66) / 0.34, 0)))
            usleep(1_050_000)
            if step == 8 { attachScreenshot("Aprendiendo en vivo") }
            if !hasRung, step.isMultiple(of: 3), slider.exists {
                hasRung = true
                slider.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
            }
        }
        XCTAssertTrue(hasRung, "La alarma suena igual, sin conocer la ruta")
        let done = app.buttons["Listo"]
        if done.waitForExistence(timeout: 6) { done.tap() }

        XCTAssertTrue(app.staticTexts["Ya me sé tu ruta"].waitForExistence(timeout: 10), "Al llegar pregunta el nombre")
        let name = app.textFields["Nombre del camión"]
        name.tap()
        name.typeText("Ruta 12")
        let save = app.buttons["Guardar ruta"]
        XCTAssertLessThan(name.frame.maxY, save.frame.minY, "El teclado no tapa lo que escribes")
        attachScreenshot("Ya me se tu ruta")
        save.tap()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Ruta 12'")).firstMatch
        assertResponsive(searchField, "Vuelve a Inicio")
        for _ in 0..<5 where !(row.exists && row.isHittable) { app.swipeUp() }
        assertResponsive(row, "Queda en Tus rutas")
        attachScreenshot("Tus rutas")
        tapWhenStill(row)
        let delete = app.buttons["Borrar ruta"]
        XCTAssertTrue(app.staticTexts["Aprendo tus paradas"].waitForExistence(timeout: 5) || app.navigationBars["Tu ruta"].exists)
        attachScreenshot("Tu ruta")
        for _ in 0..<3 where !(delete.exists && delete.isHittable) { app.swipeUp() }
        delete.tap()
        let confirm = app.sheets.buttons["Borrar ruta"].firstMatch
        (confirm.waitForExistence(timeout: 3) ? confirm : app.buttons.matching(identifier: "Borrar ruta").element(boundBy: 1)).tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "Borrada")
    }

    /// La primera vez: un video corto. Se pausa, se sigue y se puede saltar desde el inicio.
    @MainActor
    func testStartGuideIsAVideo() {
        app.launchArguments = ["-busnap.guide.done", "NO", "-com.busnap.app.activeTrip", ""]
        app.launch()

        let video = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Video:'")).firstMatch
        assertResponsive(video, "El video de la primera vez", timeout: 8)
        assertResponsive(app.buttons["Empezar"], "Se puede saltar desde el inicio")
        sleep(3)
        attachScreenshot("Video de la primera vez")
        video.tap()
        attachScreenshot("Video en pausa")
        video.tap()
        app.buttons["Empezar"].tap()

        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(searchField, "Al terminar la guía se ve Inicio")
    }

    /// "Simular viaje" con el mapa vivo: se ve el camión y, al terminar, vuelve
    /// el punto normal de tu ubicación, sin quedarse el vehículo.
    @MainActor
    func testSimulatedRideMarkerGoesAwayAfterTrip() {
        // En camión siempre: el dibujo cambia con el modo que haya quedado guardado.
        app.launchArguments += ["-demo", "ride", "-busnap.route.travelMode", "transit"]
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

        // Al explorar el mapa aparece el botón para volver a ti, y se va al tocarlo.
        let recenter = app.buttons["Centrar mapa"]
        XCTAssertFalse(recenter.exists, "Mientras te sigue no hace falta")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        XCTAssertTrue(recenter.waitForExistence(timeout: 4), "Al mover el mapa se puede centrar")
        let explored = XCTAttachment(screenshot: app.screenshot())
        explored.name = "Explorando el mapa"
        explored.lifetime = .keepAlways
        add(explored)
        recenter.tap()
        XCTAssertTrue(recenter.waitForNonExistence(timeout: 4), "Centrado, el botón se va")

        finish.tap()
        assertResponsive(searchField, "Terminar vuelve a la búsqueda")
        mapTab.tap()
        XCTAssertTrue(legalLink.waitForExistence(timeout: 10), "Mapa listo")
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

    /// Inicio con "Vas seguido" y "Tu semana": la estrella guarda y se puede deshacer.
    @MainActor
    func testFrequentPlaceIsStarredAndWeekShows() {
        app.launchArguments += ["-demo", "week"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        XCTAssertTrue(app.staticTexts["¿A dónde vas?"].waitForExistence(timeout: 10))
        attachScreenshot("Inicio, arriba")

        let star = app.buttons["Guardar Paseo 60 en Mis lugares"]
        for _ in 0..<4 where !star.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(star.isHittable, "Lo que repites se guarda con la estrella")
        attachScreenshot("Vas seguido")
        tapWhenStill(star)
        let undo = app.buttons["Deshacer"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        attachScreenshot("Guardado con la estrella")
        undo.tap()
        XCTAssertTrue(star.waitForExistence(timeout: 4), "Deshacer lo regresa a Vas seguido")

        // Borrar los recientes es un toque, y se puede deshacer.
        let clear = app.buttons["Borrar otros recientes"]
        for _ in 0..<4 where !clear.isHittable { app.swipeUp(velocity: .slow) }
        attachScreenshot("Borrar recientes")
        tapWhenStill(clear)
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        XCTAssertTrue(clear.waitForNonExistence(timeout: 3), "La lista se va completa")
        attachScreenshot("Recientes borrados")
        undo.tap()
        XCTAssertTrue(clear.waitForExistence(timeout: 4), "Deshacer los regresa")

        let week = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "6 viajes tranquilos")).firstMatch
        for _ in 0..<4 where !week.isHittable { app.swipeUp() }
        XCTAssertTrue(week.isHittable, "Tu semana cierra Inicio")
        attachScreenshot("Tu semana")
        XCTAssertFalse(app.buttons["Compartir"].exists)
    }

    /// "Tu semana" abre tus boletos.
    @MainActor
    func testTicketsFromWeek() {
        app.launchArguments += ["-demo", "week"]
        app.launch()
        let week = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "6 viajes tranquilos")).firstMatch
        XCTAssertTrue(app.staticTexts["¿A dónde vas?"].waitForExistence(timeout: 10))
        // Está al final de Inicio: no existe hasta que se acerca a la pantalla.
        for _ in 0..<4 where !week.isHittable { app.swipeUp() }
        tapWhenStill(week)
        XCTAssertTrue(app.navigationBars["Tus boletos"].waitForExistence(timeout: 4))
        let ticket = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Ruta R", "de viaje tranquilo")).firstMatch
        XCTAssertTrue(ticket.waitForExistence(timeout: 4), "Cada boleto dice su ruta y cuánto viajaste")
        attachScreenshot("Tus boletos")
        app.buttons["Listo"].tap()
        XCTAssertTrue(app.navigationBars["Tus boletos"].waitForNonExistence(timeout: 4))
    }

    /// Cambiar de ruta es un toque, y la estrella abre el favorito para editarlo.
    @MainActor
    func testSwitchRouteAndOpenFavorite() {
        // La prueba pone su ubicación: sin ella la hoja se queda, con razón, buscándote.
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 20.9674, longitude: -89.6237))
        app.launchArguments += ["-demo", "prepare", "-busnap.route.travelMode", "transit"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])

        let routes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tomar "))
        XCTAssertTrue(routes.firstMatch.waitForExistence(timeout: 20), "Debe haber rutas para elegir")
        XCTAssertGreaterThan(routes.count, 1)
        XCTAssertTrue(routes.element(boundBy: 0).isSelected, "La primera, la más rápida, ya viene elegida")
        sleep(3)
        for index in [1, 0, routes.count - 1] {
            routes.element(boundBy: index).tap()
            XCTAssertTrue(routes.element(boundBy: index).isSelected)
            sleep(1)
        }
        attachScreenshot("rutas de la más rápida a la más lenta")

        app.buttons["Editar favorito"].tap()
        XCTAssertTrue(app.navigationBars["Editar lugar"].waitForExistence(timeout: 5))
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Con cambio de camión los pasos no caben: se deslizan solo ellos, y las rutas
    /// y "Iniciar viaje" se quedan a la vista.
    @MainActor
    func testStepsScrollWithoutCoveringTheRest() {
        app.launchArguments += ["-demo", "route", "-busnap.route.travelMode", "transit"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])

        func step(_ start: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        }
        XCTAssertTrue(step("Toma la R").waitForExistence(timeout: 15))
        XCTAssertTrue(step("Cambia a la R").exists, "Este viaje lleva cambio de camión")
        // De noche puede quedar una sola ruta y no hay nada que elegir: lo que sigue abajo es el aviso.
        let route = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tomar ")).firstMatch
        let choice = route.exists ? route : app.buttons["1 parada antes de bajarte"]
        let start = app.buttons["Iniciar viaje"]
        let before = (choice.frame, start.frame)

        step("Toma la R").swipeUp()
        sleep(1)
        XCTAssertLessThanOrEqual(step("Bajas").frame.maxY, choice.frame.minY, "El último paso se alcanza deslizando")
        XCTAssertEqual(choice.frame, before.0)
        XCTAssertEqual(start.frame, before.1)
        attachScreenshot("pasos deslizados")
    }

    /// El mapa de la hoja se agranda con un toque, se explora sin cerrar la hoja y regresa.
    @MainActor
    func testMapGrowsAndShrinks() {
        app.launchArguments += ["-demo", "route", "-busnap.route.travelMode", "transit"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        let step = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Toma la R")).firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 15))
        let map = app.maps.firstMatch
        let small = map.frame.height
        sleep(4)
        attachScreenshot("mapa chico")

        app.buttons["Agrandar mapa"].tap()
        XCTAssertTrue(app.buttons["Reducir mapa"].waitForExistence(timeout: 4))
        XCTAssertTrue(step.waitForNonExistence(timeout: 4), "El mapa ocupa el lugar de los pasos")
        sleep(1)
        XCTAssertGreaterThan(map.frame.height, small * 2)
        attachScreenshot("mapa grande")

        map.swipeDown()
        XCTAssertTrue(app.buttons["Iniciar viaje"].isHittable, "Mover el mapa no cierra la hoja")
        let recenter = app.buttons["Ver todo el viaje"]
        XCTAssertTrue(recenter.waitForExistence(timeout: 4))
        attachScreenshot("mapa grande movido")
        recenter.tap()
        XCTAssertTrue(recenter.waitForNonExistence(timeout: 4))

        app.buttons["Reducir mapa"].tap()
        XCTAssertTrue(step.waitForExistence(timeout: 4), "Los pasos regresan")
    }

    /// Cuándo avisa y cómo suena se eligen con un toque, y se ve cuál quedó.
    @MainActor
    func testOptionsAreOneTap() {
        app.launchArguments += ["-demo", "prepare", "-busnap.route.travelMode", "walking"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"], timeout: 2)
        let three = app.buttons["3 minutos antes"], five = app.buttons["5 minutos antes"]
        let silent = app.buttons["Alarma silenciosa"], normal = app.buttons["Alarma normal"]
        assertResponsive(three, "El aviso en minutos")
        for (tapped, other) in [(three, five), (five, three), (silent, normal), (normal, silent)] {
            tapped.tap()
            XCTAssertTrue(tapped.isSelected, "Queda elegida: \(tapped.label)")
            XCTAssertFalse(other.isSelected, "Solo una a la vez: \(other.label)")
        }
    }

    /// Cancelar la hoja del viaje quita el destino, sin iniciar nada.
    @MainActor
    func testCancelPreparingReturnsHome() {
        app.launchArguments += ["-demo", "prepare"]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(app.buttons["Iniciar viaje"], "La hoja del viaje")
        app.buttons["Cancelar"].tap()
        XCTAssertTrue(app.buttons["Cancelar"].waitForNonExistence(timeout: 4), "La hoja se cierra")
        assertResponsive(searchField, "Vuelve a Inicio")
    }

    /// Apple exige que el enlace "Legal" de su mapa se pueda tocar; el aviso de
    /// privacidad y los términos deben abrirse desde Ajustes.
    @MainActor
    func testLegalIsReachable() {
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        assertResponsive(mapTab, "Pestañas listas")
        mapTab.tap()
        XCTAssertTrue(legalLink.waitForExistence(timeout: 10), "El mapa lleva el enlace Legal")
        XCTAssertLessThan(legalLink.frame.maxY, mapTab.frame.minY, "La barra no debe tapar el enlace Legal")
        // Abre los avisos de Apple en Safari, sin elegir un destino por detrás.
        legalLink.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 6), "Legal debe abrir los avisos de Apple")
        app.activate()
        assertResponsive(mapTab, "Al volver, el mapa sigue igual")
        XCTAssertFalse(app.buttons["Iniciar viaje"].exists, "Tocar Legal no debe elegir un destino")

        settingsTab.tap()
        let help = app.buttons["Ayuda y legal"]
        scroll(to: help)
        help.tap()
        for title in ["Aviso de privacidad", "Términos de uso"] {
            let row = app.buttons[title]
            assertResponsive(row, "Debe estar \(title)")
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
        assertResponsive(mapTab, "Pestañas listas")
        mapTab.tap()
        XCTAssertTrue(app.staticTexts["© OpenStreetMap"].waitForExistence(timeout: 5), "El mapa incluido lleva su crédito")
        assertResponsive(app.buttons["Mi ubicación"], "Botón de ubicación del mapa incluido")
        app.buttons["Mi ubicación"].tap()

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
        assertResponsive(app.buttons["Iniciar viaje"], "Tocar el mapa debe abrir la hoja del viaje")
    }

    /// Deslizar → Borrar → Deshacer en "Mis lugares", con tres lugares guardados.
    @MainActor
    func testDeleteSavedPlaceAndUndo() {
        // Sin historial: con viajes de otras pruebas, Trabajo saldría como "¿Vas a Trabajo?".
        // Sin guardados: si una corrida se cortó entre Borrar y Deshacer, faltaría Trabajo.
        app.launchArguments += ["-demo", "home", "-busnap.trip.history", "", "-com.busnap.app.preferences.favorites", "",
                                // Ni recientes: podría haber otro "Trabajo".
                                "-com.busnap.app.preferences.recents", ""]
        app.launch()
        tapSystemAlert(["Permitir al usar la app", "Allow While Using App"])
        let place = app.buttons["Trabajo"]
        assertResponsive(place, "Trabajo está en Mis lugares")
        assertResponsive(app.buttons["Editar"], "Mis lugares debe tener Editar")

        place.swipeLeft()
        let delete = app.buttons["Eliminar"]
        assertResponsive(delete, "Deslizar muestra Eliminar, en español")
        delete.tap()

        XCTAssertTrue(app.staticTexts["Borraste Trabajo"].waitForExistence(timeout: 3), "Debe avisar qué se borró")
        XCTAssertFalse(place.exists, "Trabajo ya no debe estar en la lista")
        app.buttons["Deshacer"].tap()
        assertResponsive(place, "Deshacer debe devolver Trabajo")
    }
}
