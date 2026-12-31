//
//  GuideVideoRecorder.swift
//  BusNapUITests
//
//  Actúa el viaje del video de la primera vez mientras `Data/build_guide_video.py`
//  graba la pantalla. No es una prueba: solo corre cuando ese script lo pide.
//

import XCTest

final class GuideVideoRecorder: XCTestCase {

    /// Deja en la bitácora el momento y el lugar de cada toque, para dibujarlo en el video.
    @MainActor
    private func mark(_ name: String, _ element: XCUIElement? = nil, x: CGFloat = 0.5) {
        let frame = element?.frame ?? .zero
        print("GUIA \(name) \(Date.now.timeIntervalSince1970) \(frame.minX + frame.width * x) \(frame.midY)")
    }

    /// El video se graba una vez por idioma: `BUSNAP_IDIOMA` dice cuál.
    private let inEnglish = ProcessInfo.processInfo.environment["BUSNAP_IDIOMA"] == "en"

    @MainActor
    func testRecord() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BUSNAP_GRABAR"] == "1", "Solo al grabar el video")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-busnap.guide.done", "YES", "-com.busnap.app.activeTrip", "", "-demo", "guidevideo",
                               "-busnap.route.travelMode", "transit", "-busnap.alarm.mode", "normal",
                               "-busnap.alarm.stopsBefore", "2", "-busnap.alarm.unit", "stops",
                               // Como la primera vez, y con el mapa incluido, que lleva su crédito.
                               "-com.busnap.app.preferences.favorites", "", "-com.busnap.app.preferences.recents", "",
                               "-busnap.trip.history", "", "-busnap.trip.log", "", "-busnap.map.alwaysOffline", "YES"]
        app.launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        sleep(4)
        mark("inicio")
        sleep(1)

        mark("buscar", search)
        search.tap()
        sleep(1)
        mark("escribe")
        search.typeText("Walmart Paseo")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Walmart Paseo de Montejo'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        sleep(1)
        mark("elegir", result, x: 0.35)
        result.tap()

        let start = app.buttons[inEnglish ? "Start trip" : "Iniciar viaje"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        sleep(2)
        let one = app.buttons[inEnglish ? "1 stop before you get off" : "1 parada antes de bajarte"]
        XCTAssertTrue(one.waitForExistence(timeout: 8))
        mark("avisar", one)
        one.tap()
        sleep(2)
        mark("iniciar", start)
        start.tap()

        XCTAssertTrue(app.staticTexts[inEnglish ? "You can sleep now" : "Ya puedes dormir"].waitForExistence(timeout: 30))
        mark("dormir")
        let slider = app.buttons[inEnglish ? "Stop alarm: I'm awake" : "Detener alarma: ya desperté"]
        XCTAssertTrue(slider.waitForExistence(timeout: 240))
        mark("suena", slider)
        sleep(3)
        mark("desliza", slider, x: 0.12)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)),
                   withVelocity: 420, thenHoldForDuration: 0.1)
        mark("despierto")
        // Frena el camión, sube la hoja y se imprime el boleto.
        sleep(7)
        mark("fin")
    }
}
