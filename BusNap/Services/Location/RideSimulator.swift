//
//  RideSimulator.swift
//  BusNap
//
//  Solo versiones de prueba: "Simular viaje" en Configuración. Se pone delante
//  del GPS real y, durante un viaje a la parada de la ruta, recorre esa ruta
//  real de Mérida sin moverse. Todo lo demás (alarma, Live Activity, llegada)
//  funciona igual que en un viaje de verdad.
//

#if DEBUG
import CoreLocation
import Foundation

@MainActor
final class RideSimulator: LocationManaging {

    /// San Juan → Walmart Paseo de Montejo (ruta R64), unos 3 km.
    static let meridaRoute: [CLLocationCoordinate2D] = [
        (20.96200, -89.62400), (20.96500, -89.62380), (20.96700, -89.62370), (20.97000, -89.62330),
        (20.97300, -89.62290), (20.97600, -89.62260), (20.97850, -89.62230), (20.97870, -89.62000),
        (20.97890, -89.61850), (20.98100, -89.61800), (20.98350, -89.61740), (20.98560, -89.61656),
    ].map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }

    /// Parada "Walmart Paseo de Montejo" (OpenStreetMap), al final de la ruta.
    static let meridaStop = Destination(name: "Walmart Paseo de Montejo",
                                        latitude: 20.985623, longitude: -89.616544, icon: "bus.fill")

    /// 20 m/s: el viaje dura unos 2 min 30 s y la alarma suena a mitad.
    nonisolated static let rideSpeed: CLLocationSpeed = 20

    private let base: LocationManaging
    /// Pausa entre lecturas. Cada lectura avanza `speed` metros (un segundo de viaje).
    private let tick: Duration

    /// La ruta corre ahora mismo.
    private(set) var isSimulating = false
    /// Desde que empieza hasta que se apaga el GPS, el real no cuenta.
    private(set) var holdsRoute = false
    private var simulated: CLLocation?
    private var destination: CLLocationCoordinate2D?
    private var armed: (route: [CLLocationCoordinate2D], speed: CLLocationSpeed)?
    private var playback: Task<Void, Never>?
    private var locationHandler: ((CLLocation) -> Void)?

    init(base: LocationManaging, tick: Duration = .seconds(1)) {
        self.base = base
        self.tick = tick
    }

    /// El siguiente viaje a la parada final de `route` la recorrerá a `speed` m/s.
    func arm(route: [CLLocationCoordinate2D], speed: CLLocationSpeed) {
        armed = (route, speed)
    }

    // MARK: - LocationManaging

    var permissionState: LocationPermissionState { base.permissionState }

    var distanceToDestination: CLLocationDistance? {
        guard holdsRoute else { return base.distanceToDestination }
        guard let simulated, let destination else { return nil }
        return simulated.distance(from: CLLocation(latitude: destination.latitude, longitude: destination.longitude))
    }

    /// El viaje simulado empieza en su primer punto, aunque el GPS real esté en otro lado.
    var lastKnownCoordinate: CLLocationCoordinate2D? {
        if holdsRoute, let simulated { return simulated.coordinate }
        return armed?.route.first ?? base.lastKnownCoordinate
    }

    var recordsRoute: Bool {
        get { base.recordsRoute }
        set { base.recordsRoute = newValue }
    }

    func requestWhenInUseAuthorization() { base.requestWhenInUseAuthorization() }
    func requestAlwaysAuthorization() { base.requestAlwaysAuthorization() }
    func enableEcoMode() { base.enableEcoMode() }
    func disableEcoMode() { base.disableEcoMode() }

    func setLocationHandler(_ handler: @escaping (CLLocation) -> Void) {
        locationHandler = handler
        base.setLocationHandler { [weak self] location in
            guard let self, !self.holdsRoute else { return }
            handler(location)
        }
    }

    func setAuthorizationHandler(_ handler: @escaping (LocationPermissionState) -> Void) {
        base.setAuthorizationHandler(handler)
    }

    func setFailureHandler(_ handler: @escaping () -> Void) {
        // Si el GPS real falla mientras se simula, no es "Perdí el GPS".
        base.setFailureHandler { [weak self] in
            guard let self, !self.holdsRoute else { return }
            handler()
        }
    }

    func startTracking(to coordinate: CLLocationCoordinate2D) {
        destination = coordinate
        base.startTracking(to: coordinate)
        guard let armed else { return }
        self.armed = nil
        guard let end = armed.route.last, Self.distance(end, coordinate) < 150 else { return }
        play(Self.positions(along: armed.route, every: armed.speed), speed: armed.speed)
    }

    func stopTracking() {
        playback?.cancel()
        playback = nil
        isSimulating = false
        holdsRoute = false
        simulated = nil
        destination = nil
        armed = nil
        base.stopTracking()
    }

    // MARK: - Recorrido

    private func play(_ points: [CLLocationCoordinate2D], speed: CLLocationSpeed) {
        guard let first = points.first else { return }
        isSimulating = true
        holdsRoute = true
        simulated = CLLocation(latitude: first.latitude, longitude: first.longitude)
        playback = Task { [weak self, tick] in
            for (index, point) in points.enumerated() {
                guard let self, !Task.isCancelled else { return }
                let next = points.indices.contains(index + 1) ? points[index + 1] : point
                let location = CLLocation(coordinate: point, altitude: 0, horizontalAccuracy: 5,
                                          verticalAccuracy: 5, course: Self.bearing(point, next),
                                          speed: speed, timestamp: .now)
                self.simulated = location
                self.locationHandler?(location)
                if index < points.count - 1 { try? await Task.sleep(for: tick) }
            }
            self?.isSimulating = false
        }
    }

    /// Puntos cada `step` metros a lo largo de la ruta, de la salida a la llegada.
    nonisolated static func positions(along route: [CLLocationCoordinate2D],
                                      every step: CLLocationDistance) -> [CLLocationCoordinate2D] {
        guard let first = route.first, step > 0 else { return route }
        var points = [first]
        var carried: CLLocationDistance = 0
        for (from, to) in zip(route, route.dropFirst()) {
            let length = distance(from, to)
            guard length > 0 else { continue }
            var offset = step - carried
            while offset <= length {
                let fraction = offset / length
                points.append(CLLocationCoordinate2D(latitude: from.latitude + (to.latitude - from.latitude) * fraction,
                                                     longitude: from.longitude + (to.longitude - from.longitude) * fraction))
                offset += step
            }
            carried = length - (offset - step)
        }
        if let last = route.last, let end = points.last, distance(end, last) > 0.5 {
            points.append(last)
        }
        return points
    }

    nonisolated private static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    /// Rumbo en grados (0 = norte), para que el vehículo mire hacia donde va.
    nonisolated private static func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDirection {
        guard distance(a, b) > 0.5 else { return -1 }
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let deltaLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(deltaLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
#endif
