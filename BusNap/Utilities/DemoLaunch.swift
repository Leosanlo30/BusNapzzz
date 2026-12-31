//
//  DemoLaunch.swift
//  BusNap
//
//  Solo DEBUG: prepara estados de la app para capturas y pruebas manuales.
//  `-demo trip` inicia un viaje a una parada real de Mérida.
//  `-demo undo` inicia un viaje y lo termina, con la opción de deshacer.
//  `-demo credits` abre la pantalla de créditos.
//  `-demo arrival` inicia un viaje silencioso, hace sonar la alarma y desliza:
//  muestra "Cae la noche" (A1), la alarma y "Llegaste" (A5) sin ruido.
//  `-demo alarm` hace sonar la alarma, en silencio, y espera a que se deslice (A5).
//  `-demo gpslost` inicia un viaje y muestra el aviso "Perdí el GPS" (B19).
//  `-demo habitual` muestra Casa como viaje habitual; `-demo search` busca "64" (B5).
//  `-demo guide` muestra el video de la primera vez.
//  `-demo guidevideo` recorre el viaje que elijas, sin ruido: así se graba ese video.
//  `-demo missed` muestra "Te pasaste" (B18); `-demo milestone`, una llegada con hito (B10).
//  `-demo empty` muestra Inicio la primera vez, sin nada guardado.
//  `-demo setup` guarda solo Casa, usada a esta hora: "¿Vas a Casa?" (B13) y 1 de 3 (B9).
//  `-demo widgettip` muestra cómo poner el widget (B21).
//  `-demo ride` inicia "Simular viaje": la ruta real de San Juan a Paseo de Montejo.
//  `-demo map` abre la pestaña Mapa; `-demo settings`, Ajustes; `-demo save`, guardar un lugar.
//  `-demo prepare` elige Casa y deja lista la pantalla para iniciar el viaje.
//  `-demo walk` inicia el viaje a Casa desde donde estés: camina, espera, duerme.
//  `-demo onboard` inicia el viaje de `-demo route`, ya en la parada.
//  `-busnap.map.alwaysOffline YES` abre con el mapa sin conexión, con cualquier demo.
//  `-demo learn` prepara un viaje donde no hay rutas conocidas, desde donde estés, y
//  `-demo learntrip` lo inicia; `-demo learned`, "Ya me sé tu ruta"; `-demo learnedstops`,
//  "Encontré N paradas"; `-demo learnedroutes`, "Tus rutas"; `-demo learnedprepare`, el segundo viaje.
//  Los datos aprendidos son de ejemplo y solo están en memoria.
//  `-demo widgets`, `card`, `alarms` y `arrivals`: la pantalla de bloqueo (`WidgetGallery`).
//  `-demo tickets` abre "Tus boletos" con la semana de ejemplo de `-demo week`.
//  `-demo edit` muestra "Mis lugares" en modo Editar; `-demo deleted`, además, borra Trabajo.
//

#if DEBUG
import CoreLocation
import Foundation
import SwiftUI

enum DemoLaunch {
    static var mode: String? {
        UserDefaults.standard.string(forKey: "demo")
    }

    /// El cielo del boleto depende de la hora: en los ejemplos se elige, para que
    /// las capturas y el video de la guía salgan siempre iguales.
    private static func today(at hour: Double) -> Date {
        Calendar.current.startOfDay(for: .now).addingTimeInterval(hour * 3_600)
    }

    @MainActor
    static func apply(to viewModel: MapDashboardViewModel) async {
        if mode == "home" { seedFavorites(viewModel); return }
        if mode == "week" || mode == "tickets" {
            // Inicio con recientes reales y una semana de ejemplo, en memoria.
            seedFavorites(viewModel)
            let monday = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
            // Rutas y colores reales (GTFS de la ATY).
            let r64 = RouteTag(name: "R64", color: "B45C18", textColor: "000000")
            let r702 = RouteTag(name: "R702", color: "55278F", textColor: "FFFFFF")
            // Ninguno en un día que todavía no llega.
            let today = Int(Date.now.timeIntervalSince(monday) / 86_400)
            // Día, hora, minutos y rutas: a horas distintas, para ver cada cielo.
            let week: [(day: Int, hour: Double, minutes: Int, routes: [RouteTag]?)] = [
                (0, 7.2, 27, [r64]), (0, 18.1, 24, [r702]), (1, 6.8, 31, [r64, r702]),
                (2, 7.1, 26, [r64]), (2, 13, 28, nil), (4, 21, 24, [r702])
            ]
            let trips = week.map { trip in
                let day = monday.addingTimeInterval(Double(min(trip.day, today)) * 86_400)
                return FinishedTrip(date: day.addingTimeInterval(trip.hour * 3_600), minutes: trip.minutes, routes: trip.routes)
            }
            viewModel.demoWeek(trips, recents: [
                Destination(name: "Walmart Paseo de Montejo", latitude: 20.985654, longitude: -89.616556, icon: "bus.fill"),
                Destination(name: "Paseo 60", latitude: 20.98399, longitude: -89.6201, icon: "bus.fill"),
                // Uno que no repites: así siempre se ve "Otros recientes".
                Destination(name: "Parque de Santa Ana", latitude: 20.97577, longitude: -89.62027),
            ],
                               visits: ["Walmart Paseo de Montejo": 6, "Paseo 60": 4])
            return
        }
        if mode == "habitual" {
            viewModel.settings.calmMinutes = 312
            // Casa con 3 viajes esta semana: aparece como viaje habitual (B5).
            let casa = Destination(name: String(localized: "Casa"), latitude: 21.035199, longitude: -89.654278)
            let history = UserDefaultsTripHistory()
            if HabitualTripPolicy.recentCount(history.starts(for: casa)) < 3 {
                for day in [1.0, 3, 6] { history.recordStart(.now.addingTimeInterval(-day * 86_400), for: casa) }
            }
            seedFavorites(viewModel)
            return
        }
        if mode == "setup" {
            let casa = Destination(name: String(localized: "Casa"), latitude: 21.035199, longitude: -89.654278)
            let history = UserDefaultsTripHistory()
            if !HabitualTripPolicy.isUsualTime(history.starts(for: casa)) {
                for day in [1, 2, 5] {
                    history.recordStart(Calendar.current.date(byAdding: .day, value: -day, to: .now)!, for: casa)
                }
            }
            if viewModel.savedFavorites.isEmpty {
                viewModel.updateDestination(casa)
                viewModel.saveFavorite(icon: "house.fill")
                viewModel.clearDestination()
            }
            return
        }
        if mode == "route" || mode == "onboard" {
            try? await Task.sleep(for: .seconds(1.5))
            if viewModel.isTripActive { viewModel.cancelTrip() }
            // "-busnap.demo.rideSpeed 30": más rápido, para grabar el recorrido en video.
            let speed = UserDefaults.standard.double(forKey: "busnap.demo.rideSpeed")
            await viewModel.previewSimulatedRide(speed: speed > 0 ? speed : RideSimulator.rideSpeed)
            if mode == "onboard" {
                try? await Task.sleep(for: .seconds(1))
                viewModel.settings.alarmMode = .silent
                viewModel.activateTrip()
            }
            return
        }
        if mode == "guidevideo" {
            await viewModel.rideSelected(speed: 28)
            // El recorrido va acelerado: al llegar se dice lo que dura de verdad ese viaje.
            while viewModel.arrival == nil { try? await Task.sleep(for: .milliseconds(30)) }
            viewModel.demoTraveled(17, at: today(at: 7))
            return
        }
        if mode == "ride" {
            try? await Task.sleep(for: .seconds(1.5))
            // Si se restauró el viaje de la corrida anterior, se empieza de cero.
            if viewModel.isTripActive { viewModel.cancelTrip() }
            viewModel.simulateRide()
            return
        }
        if mode == "widgettip" {
            seedFavorites(viewModel)
            let history = UserDefaultsTripHistory()
            if let casa = viewModel.savedFavorites.first, history.starts(for: casa).count < 3 {
                for day in [1.0, 2, 4] { history.recordStart(.now.addingTimeInterval(-day * 86_400), for: casa) }
            }
            viewModel.settings.widgetTipDone = false
            return
        }
        if mode == "edit" || mode == "deleted" {
            seedFavorites(viewModel)
            try? await Task.sleep(for: .seconds(1))
            viewModel.isEditingFavorites = true
            if mode == "deleted", let trabajo = viewModel.savedFavorites.first(where: { $0.name == String(localized: "Trabajo") }) {
                try? await Task.sleep(for: .seconds(1))
                viewModel.deleteFavorite(trabajo)
            }
            return
        }
        if mode == "walk" {
            seedFavorites(viewModel)
            try? await Task.sleep(for: .seconds(1.5))
            if viewModel.isTripActive { viewModel.cancelTrip() }
            if let casa = viewModel.savedFavorites.first(where: { $0.name == String(localized: "Casa") }) { viewModel.selectFavorite(casa) }
            for _ in 0..<20 where viewModel.selectedJourney == nil { try? await Task.sleep(for: .milliseconds(500)) }
            viewModel.settings.alarmMode = .silent
            viewModel.activateTrip()
            return
        }
        if mode == "prepare" {
            seedFavorites(viewModel)
            try? await Task.sleep(for: .seconds(1.5))
            if let casa = viewModel.savedFavorites.first(where: { $0.name == String(localized: "Casa") }) { viewModel.selectFavorite(casa) }
            return
        }
        if let mode, mode.hasPrefix("learn") {
            await learn(mode, viewModel)
            return
        }
        if mode == "save" {
            viewModel.updateDestination(Destination(name: "Walmart Paseo de Montejo", latitude: 20.985623, longitude: -89.616544))
            return
        }
        if mode == "search" {
            seedFavorites(viewModel)
            try? await Task.sleep(for: .seconds(1))
            viewModel.searchText = "64"
            return
        }
        guard ["trip", "undo", "alarm", "arrival", "gpslost", "missed", "milestone"].contains(mode) else { return }
        if mode == "alarm" || mode == "arrival" || mode == "missed" || mode == "milestone" {
            // `-demo.sound YES`: con la alarma, la campanita y el sonido del boleto.
            viewModel.settings.alarmMode = UserDefaults.standard.bool(forKey: "demo.sound") ? .normal : .silent
            // Cada grabación empieza como la primera llegada: con pregunta.
            UserDefaults.standard.removeObject(forKey: "busnap.arrival.feedback")
        }
        try? await Task.sleep(for: .seconds(1.5))
        // Parada "Walmart Paseo de Montejo" (OSM node 13021449882), ruta R64.
        let stop = Destination(name: "Walmart Paseo de Montejo", latitude: 20.985623, longitude: -89.616544, icon: "bus.fill")
        viewModel.updateDestination(stop)
        if mode == "arrival" || mode == "milestone", viewModel.settings.travelMode == .transit {
            // Con su ruta: el boleto dice dónde subiste y dónde bajaste.
            for _ in 0..<12 where viewModel.selectedJourney == nil { try? await Task.sleep(for: .milliseconds(500)) }
        }
        viewModel.activateTrip()
        if mode == "undo" {
            try? await Task.sleep(for: .seconds(2))
            viewModel.endTripWithUndo()
        }
        if mode == "gpslost" {
            try? await Task.sleep(for: .seconds(2))
            viewModel.demoLoseGPS()
        }
        if mode == "milestone" {
            viewModel.demoTriggerArrival()
            try? await Task.sleep(for: .seconds(1))
            viewModel.completeArrival()
            viewModel.demoMilestone(300)
        }
        if mode == "alarm" {
            try? await Task.sleep(for: .seconds(3))
            viewModel.demoTriggerArrival()
        }
        if mode == "missed" {
            viewModel.demoTriggerArrival()
            try? await Task.sleep(for: .seconds(1))
            viewModel.completeArrival()
            try? await Task.sleep(for: .seconds(1))
            viewModel.demoMissStop()
        }
        if mode == "arrival" {
            // `-demo.pace 4`: cuatro veces más despacio, para ver la tarjeta con el teléfono bloqueado.
            let pace = max(1, UserDefaults.standard.double(forKey: "demo.pace"))
            try? await Task.sleep(for: .seconds(3 * pace))
            viewModel.demoTriggerArrival()
            try? await Task.sleep(for: .seconds(2.5 * pace))
            viewModel.completeArrival()
            // `-demo.hour 18` llega de tarde.
            let hour = UserDefaults.standard.string(forKey: "demo.hour").flatMap(Double.init) ?? 7
            viewModel.demoTraveled(27, at: today(at: hour))
        }
    }

    /// Un destino a unos 5 km de donde estés; la ruta de ejemplo sale de Mapas.
    @MainActor
    private static func learn(_ mode: String, _ viewModel: MapDashboardViewModel) async {
        try? await Task.sleep(for: .seconds(1.5))
        if viewModel.isTripActive { viewModel.cancelTrip() }
        let gps = CLLocationManager()
        for _ in 0..<40 where gps.location == nil { try? await Task.sleep(for: .milliseconds(500)) }
        guard let here = gps.location?.coordinate else { return }
        // El viaje en vivo, más corto: lo recorre una prueba.
        let north = mode == "learntrip" ? 0.015 : 0.032, east = mode == "learntrip" ? 0.008 : 0.028
        let work = Destination(name: String(localized: "Trabajo"), latitude: here.latitude + north, longitude: here.longitude + east)
        viewModel.updateDestination(work)
        if mode == "learntrip" { viewModel.activateTrip() }
        guard mode.hasPrefix("learned") else { return }
        for _ in 0..<30 where viewModel.routePath.count < 2 { try? await Task.sleep(for: .milliseconds(500)) }
        let path = viewModel.routePath, alongs = Geometry.alongs(path)
        guard let length = alongs.last, length > 1_000 else { return }
        let halts = [0.12, 0.25, 0.37, 0.5, 0.62, 0.74, 0.87].compactMap {
            Geometry.point(at: length * $0, on: path, alongs: alongs).map { RouteCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
        }
        let rides = mode == "learnedstops" ? 4 : 1
        let route = LearnedRoute(id: UUID(), name: mode == "learned" ? LearnedRoute.unnamed : String(localized: "Ruta 12"),
                                 color: .verde, destination: work, path: path, rides: (0..<rides).map { _ in
            .init(date: .now, meters: length, seconds: length / 5.5, endPace: 330, halts: halts, gap: 20)
        })
        viewModel.clearDestination()
        try? await Task.sleep(for: .seconds(1))
        viewModel.learning.demo([route], question: mode == "learned" ? .name(route.id) : mode == "learnedstops" ? .stops(route.id) : nil)
        if mode == "learnedprepare" { viewModel.updateDestination(work) }
    }

    /// Tres favoritos con paradas reales de Mérida (OpenStreetMap).
    @MainActor
    private static func seedFavorites(_ viewModel: MapDashboardViewModel) {
        guard viewModel.savedFavorites.isEmpty else { return }
        // Las capturas no muestran la fila "1 de 3" (B9).
        viewModel.settings.favoriteSetupDone = true
        let seeds: [(String, Double, Double, String, TripColor)] = [
            (String(localized: "Casa"), 21.035199, -89.654278, "house.fill", .coral),
            (String(localized: "Trabajo"), 20.985623, -89.616544, "briefcase.fill", .azul),
            (String(localized: "Escuela"), 20.990559, -89.616556, "graduationcap.fill", .verde),
        ]
        for (name, lat, lon, icon, color) in seeds {
            viewModel.updateDestination(Destination(name: name, latitude: lat, longitude: lon))
            viewModel.confirmDestinationName()
            viewModel.saveFavorite(icon: icon)
            if let saved = viewModel.savedFavorites.last { viewModel.setColor(color, for: saved) }
        }
        viewModel.clearDestination()
    }
}
#endif
