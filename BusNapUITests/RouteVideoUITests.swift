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
                                "-busnap.route.travelMode", "transit", "-busnap.demo.rideSpeed", "30"]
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

        // 3. Iniciar el viaje.
        app.buttons["Iniciar viaje"].tap()
        tapAlert(["Cambiar a Permitir siempre", "Change to Always Allow", "Permitir siempre", "Always Allow"], timeout: 4)
        tapAlert(["Permitir", "Allow"], timeout: 3)
        XCTAssertTrue(app.buttons["Terminar viaje"].waitForExistence(timeout: 15))
        sleep(6)

        // 4. Mapa en vivo y de vuelta.
        app.buttons["Ver mapa en vivo"].tap()
        sleep(6)
        app.buttons["Volver al descanso"].tap()

        // 5. Suena la alarma y se desliza para apagarla.
        let slider = app.buttons["Detener alarma: ya me bajé"]
        XCTAssertTrue(slider.waitForExistence(timeout: 120))
        sleep(4)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))

        // 6. Llegada.
        XCTAssertTrue(app.staticTexts["¿Te desperté a tiempo?"].waitForExistence(timeout: 10))
        sleep(5)
    }
}
