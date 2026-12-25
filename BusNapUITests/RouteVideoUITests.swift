//
//  RouteVideoUITests.swift
//  BusNapUITests
//
//  Recorre todo el flujo con la ruta del Va y Ven, con pausas para grabarlo
//  en video. Solo corre si se pide: TEST_RUNNER_BUSNAP_VIDEO=1 xcodebuild test …
//

import XCTest

final class RouteVideoUITests: XCTestCase {

    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func tapAlert(_ labels: [String], timeout: TimeInterval = 5) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for label in labels where springboard.buttons[label].exists {
                springboard.buttons[label].tap()
                return
            }
            usleep(200_000)
        }
    }

    @MainActor
    func testRecorridoCompleto() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BUSNAP_VIDEO"] == "1", "Solo para grabar el video")
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments += ["-busnap.guide.done", "YES", "-demo", "route",
                                "-busnap.route.travelMode", "transit", "-busnap.demo.rideSpeed", "25"]
        app.launch()
        tapAlert(["Permitir al usar la app", "Allow While Using App"])

        // 1. Qué camión tomar.
        let take = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Toma la R")).firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 15))
        sleep(4)

        // 2. Otras rutas: se ve otra opción y se regresa a la sugerida.
        take.swipeUp()
        sleep(2)
        let choices = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tomar "))
        if choices.count > 1 {
            choices.element(boundBy: 1).tap()
            sleep(3)
            choices.element(boundBy: 0).tap()
            sleep(2)
        }

        // Avisar 1 parada antes de cada bajada.
        let oneStop = app.buttons["1 parada antes de bajarte"]
        if oneStop.waitForExistence(timeout: 3) {
            oneStop.tap()
            sleep(2)
        }
        attach("0 qué ruta tomar y aviso por paradas")

        // 3. Iniciar el viaje.
        app.buttons["Iniciar viaje"].tap()
        tapAlert(["Cambiar a Permitir siempre", "Change to Always Allow", "Permitir siempre", "Always Allow"], timeout: 4)
        tapAlert(["Permitir", "Allow"], timeout: 3)
        XCTAssertTrue(app.buttons["Terminar viaje"].waitForExistence(timeout: 15))
        sleep(3)
        attach("1 viaje en el primer camión")

        // 4. Suena para bajarte a cambiar de camión; al deslizar, el viaje sigue.
        let slider = app.buttons["Detener alarma: ya desperté"]
        XCTAssertTrue(slider.waitForExistence(timeout: 120))
        sleep(2)
        attach("2 alarma para cambiar de camión")
        swipe(slider)
        XCTAssertTrue(slider.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Terminar viaje"].waitForExistence(timeout: 10))
        sleep(2)
        attach("3 sigue el viaje en el segundo camión")

        // 5. Mapa en vivo y de vuelta.
        if app.buttons["Ver mapa en vivo"].exists {
            app.buttons["Ver mapa en vivo"].tap()
            sleep(4)
            if app.buttons["Volver al descanso"].exists { app.buttons["Volver al descanso"].tap() }
        }

        // 6. Suena al llegar a tu destino.
        XCTAssertTrue(slider.waitForExistence(timeout: 120))
        sleep(3)
        attach("4 alarma al llegar a tu destino")
        swipe(slider)

        // 7. Llegada.
        XCTAssertTrue(app.staticTexts["¿Te desperté a tiempo?"].waitForExistence(timeout: 10))
        sleep(4)
        attach("5 llegada")
    }

    private func swipe(_ slider: XCUIElement) {
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIApplication().screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
