//
//  OfflineMapView.swift
//  BusNap
//
//  El mapa incluido, dentro de un `MKMapView`: los gestos, tu ubicación y la
//  zona de alarma se comportan igual que en el mapa de Apple.
//

import MapKit
import SwiftUI

/// Un tramo a pie: se distingue de la ruta al dibujarlo.
nonisolated private final class WalkLine: MKPolyline {}

/// Un tramo en camión, con el color de su ruta; sin color, es el borde que va debajo.
nonisolated private final class RideLine: MKPolyline {
    var color: UIColor?
}

/// Tapa por completo el mapa de Apple, que sin internet solo sería una cuadrícula.
nonisolated private final class OfflineMapOverlay: NSObject, MKOverlay {
    let painter: OfflineMapPainter
    let coordinate = CLLocationCoordinate2D(latitude: 20.97, longitude: -89.63)
    let boundingMapRect = MKMapRect.world
    let canReplaceMapContent = true

    init(painter: OfflineMapPainter) { self.painter = painter }
}

nonisolated private final class OfflineMapRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let overlay = overlay as? OfflineMapOverlay else { return }
        overlay.painter.draw(rect(for: mapRect), scale: zoomScale, in: context)
    }
}

struct OfflineMapView: UIViewRepresentable {
    let destination: Destination?
    let alarmRadius: CLLocationDistance
    let routePath: [RouteCoordinate]
    var walks: [[RouteCoordinate]] = []
    /// Los camiones del viaje, para pintar cada tramo con su color.
    var journey: Journey?
    let isTripActive: Bool
    let vehicle: VehicleKind
    let simulatedUser: CLLocationCoordinate2D?
    let followsUser: Bool
    let showsStops: Bool
    /// Donde estaba el otro mapa, para que al cambiar no se mueva nada.
    let startRegion: MKCoordinateRegion?
    /// Cada aumento centra el mapa en tu ubicación.
    let recenter: Int
    let onTap: (CLLocationCoordinate2D) -> Void
    let onRegionChange: (MKCoordinateRegion) -> Void
    /// Moviste el mapa durante el viaje: deja de seguirte hasta que lo centres.
    var onExplore: (Bool) -> Void = { _ in }
    /// En una vista previa: su tamaño y el aire alrededor de la ruta, que siempre se ve entera.
    var preview: Preview?

    struct Preview: Equatable {
        let size: CGSize
        let padding: UIEdgeInsets
    }

    @Environment(\.colorScheme) private var colorScheme

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let view = MKMapView()
        view.delegate = context.coordinator
        view.showsUserLocation = true
        // Plano y con el norte arriba: los nombres de las calles siempre se leen.
        view.isPitchEnabled = false
        view.isRotateEnabled = false
        view.pointOfInterestFilter = .excludingAll
        view.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 300, maxCenterCoordinateDistance: 120_000)
        if let startRegion {
            view.setRegion(startRegion, animated: false)
            context.coordinator.hasCentered = true
        } else {
            view.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 20.9674, longitude: -89.6237),
                                              latitudinalMeters: 5_000, longitudinalMeters: 5_000), animated: false)
        }

        let double = UITapGestureRecognizer()
        double.numberOfTapsRequired = 2
        double.delegate = context.coordinator
        double.cancelsTouchesInView = false
        let single = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        single.require(toFail: double)
        view.addGestureRecognizer(double)
        view.addGestureRecognizer(single)
        return view
    }

    func updateUIView(_ view: MKMapView, context: Context) {
        context.coordinator.update(view, to: self, isDark: colorScheme == .dark)
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        private var parent: OfflineMapView?
        private var base: OfflineMapOverlay?
        private var baseKey: [Bool] = []
        private var overlays: [MKOverlay] = []
        /// Tu vehículo durante el viaje; gira con tu rumbo.
        private var userMarker: UIHostingController<VehicleMarker>?
        private var ride: MKPointAnnotation?
        private var target: MKPointAnnotation?
        var hasCentered = false
        private var isExploring = false

        func update(_ view: MKMapView, to new: OfflineMapView, isDark: Bool) {
            let old = parent
            parent = new
            let themeChanged = baseKey.first.map { $0 != isDark } ?? false
            updateBase(view, key: [isDark, new.showsStops])

            if themeChanged || old?.journey != new.journey
                || old?.routePath != new.routePath || old?.walks != new.walks || old?.destination != new.destination
                || old?.alarmRadius != new.alarmRadius || old?.isTripActive != new.isTripActive
                || old?.vehicle != new.vehicle {
                updateTrip(view, new)
            }
            if old?.isTripActive != new.isTripActive || old?.vehicle != new.vehicle {
                // Al empezar o terminar el viaje tu punto cambia de figura.
                view.showsUserLocation = false
                view.showsUserLocation = !(new.isTripActive && new.simulatedUser != nil)
                view.setUserTrackingMode(new.isTripActive && new.followsUser && new.simulatedUser == nil ? .follow : .none, animated: true)
            }
            updateRide(view, new)

            if let old, old.recenter != new.recenter, new.isTripActive {
                isExploring = false
                new.onExplore(false)
                if let point = new.simulatedUser ?? view.userLocation.location?.coordinate {
                    view.setCenter(point, animated: true)
                }
                if new.simulatedUser == nil, new.followsUser { view.setUserTrackingMode(.follow, animated: true) }
            } else if let old, old.recenter != new.recenter, let user = view.userLocation.location {
                view.setRegion(MKCoordinateRegion(center: user.coordinate, latitudinalMeters: 2_000, longitudinalMeters: 2_000), animated: true)
            }
            if let preview = new.preview {
                if old?.routePath != new.routePath || old?.preview != preview || old?.recenter != new.recenter {
                    // Al crearse, el mapa aún no tiene tamaño.
                    Task { [weak self, weak view] in
                        guard let view else { return }
                        self?.frame((new.walks.flatMap(\.self) + new.routePath).map(\.coordinate), in: view, padding: preview.padding)
                    }
                }
            } else if let old, !new.isTripActive {
                if new.routePath != old.routePath, new.routePath.count > 1 {
                    frame(new.routePath.map(\.coordinate), in: view)
                } else if new.destination != old.destination, let destination = new.destination, new.routePath.isEmpty {
                    let meters = max(new.alarmRadius * 5, 3_000)
                    view.setRegion(MKCoordinateRegion(center: destination.coordinate, latitudinalMeters: meters, longitudinalMeters: meters), animated: true)
                }
            }
        }

        private func updateBase(_ view: MKMapView, key: [Bool]) {
            guard key != baseKey else { return }
            baseKey = key
            Task { [weak self, weak view] in
                // Leer el archivo y las paradas toma un instante: fuera del hilo principal.
                let painter = await Self.painter(isDark: key[0], showsStops: key[1])
                guard let self, let view, let painter, self.baseKey == key else { return }
                let overlay = OfflineMapOverlay(painter: painter)
                // Hasta abajo de lo nuestro, pero sobre los nombres que Apple tenga guardados.
                view.insertOverlay(overlay, at: 0, level: .aboveLabels)
                if let base = self.base { view.removeOverlay(base) }
                self.base = overlay
            }
        }

        @concurrent
        private nonisolated static func painter(isDark: Bool, showsStops: Bool) async -> OfflineMapPainter? {
            guard let map = OfflineMap.merida else { return nil }
            let stops = showsStops
                ? await StopDirectory().stops(inLatitudes: OfflineMap.latitudes, longitudes: OfflineMap.longitudes)
                : []
            return OfflineMapPainter(map: map, palette: isDark ? .dark : .light, stops: stops.map {
                let point = MKMapPoint($0.coordinate)
                return CGPoint(x: point.x, y: point.y)
            })
        }

        private func updateTrip(_ view: MKMapView, _ new: OfflineMapView) {
            view.removeOverlays(overlays)
            overlays = []
            if let journey = new.journey {
                for isEdge in [true, false] {
                    for leg in journey.legs {
                        let path = leg.ridePath.map(\.coordinate)
                        let line = RideLine(coordinates: path, count: path.count)
                        line.color = isEdge ? nil : UIColor(Color(routeHex: leg.route.color))
                        overlays.append(line)
                    }
                }
            } else if new.routePath.count > 1 {
                let path = new.routePath.map(\.coordinate)
                overlays.append(new.vehicle == .walker ? WalkLine(coordinates: path, count: path.count)
                                                       : MKPolyline(coordinates: path, count: path.count))
            }
            for walk in new.walks where walk.count > 1 {
                overlays.append(WalkLine(coordinates: walk.map(\.coordinate), count: walk.count))
            }
            if let destination = new.destination {
                overlays.append(MKCircle(center: destination.coordinate, radius: new.alarmRadius))
            }
            view.addOverlays(overlays, level: .aboveLabels)

            if let target { view.removeAnnotation(target) }
            target = new.destination.map {
                let annotation = MKPointAnnotation()
                annotation.coordinate = $0.coordinate
                annotation.title = $0.name ?? String(localized: "Destino")
                return annotation
            }
            if let target { view.addAnnotation(target) }
        }

        /// "Simular viaje": el vehículo va por la ruta, no por el GPS.
        private func updateRide(_ view: MKMapView, _ new: OfflineMapView) {
            guard new.isTripActive, let point = new.simulatedUser else {
                if let ride { view.removeAnnotation(ride) }
                ride = nil
                return
            }
            if ride == nil {
                let annotation = MKPointAnnotation()
                annotation.coordinate = point
                view.addAnnotation(annotation)
                ride = annotation
            }
            UIView.animate(withDuration: 0.8) { self.ride?.coordinate = point }
            if new.followsUser, !isExploring { view.setCenter(point, animated: true) }
        }

        /// La ruta completa, en la franja que deja libre la hoja.
        private func frame(_ path: [CLLocationCoordinate2D], in view: MKMapView, padding: UIEdgeInsets? = nil) {
            guard path.count > 1 else { return }
            let rect = MKPolyline(coordinates: path, count: path.count).boundingMapRect
            view.setVisibleMapRect(rect, edgePadding: padding ?? UIEdgeInsets(top: 90, left: 50, bottom: view.bounds.height * 0.55, right: 70),
                                   animated: padding == nil)
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? MKMapView else { return }
            parent?.onTap(view.convert(gesture.location(in: view), toCoordinateFrom: view))
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        private func marker(for user: MKUserLocation?) -> VehicleMarker {
            VehicleMarker(kind: parent?.vehicle ?? .bus,
                          angle: VehicleMarker.screenAngle(course: user?.location?.course, speed: user?.location?.speed, cameraHeading: 0))
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            // Solo cuenta si lo mueven los dedos, no la app.
            guard let parent, parent.isTripActive, !isExploring,
                  mapView.subviews.first?.gestureRecognizers?.contains(where: { $0.state == .began || $0.state == .ended }) == true
            else { return }
            isExploring = true
            parent.onExplore(true)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            parent?.onRegionChange(mapView.region)
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            userMarker?.rootView = marker(for: userLocation)
            guard !hasCentered, let user = userLocation.location, OfflineMap.covers(user.coordinate),
                  parent?.destination == nil else { return }
            hasCentered = true
            mapView.setRegion(MKCoordinateRegion(center: user.coordinate, latitudinalMeters: 2_600, longitudinalMeters: 2_600), animated: true)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let accent = UIColor(AppConstants.Colors.primaryAccent)
            let scheme: ColorScheme = mapView.traitCollection.userInterfaceStyle == .dark ? .dark : .light
            if let overlay = overlay as? OfflineMapOverlay { return OfflineMapRenderer(overlay: overlay) }
            if let line = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: line)
                renderer.strokeColor = accent
                renderer.lineWidth = 6
                renderer.lineCap = .round
                renderer.lineJoin = .round
                if let ride = line as? RideLine {
                    renderer.strokeColor = ride.color ?? UIColor(.mapEdge(scheme))
                    renderer.lineWidth = ride.color == nil ? 9 : 6
                }
                if line is WalkLine {
                    renderer.strokeColor = UIColor(.mapWalk(scheme))
                    renderer.lineWidth = 5
                    renderer.lineDashPattern = [0.1, 9]
                }
                return renderer
            }
            if let circle = overlay as? MKCircle {
                let isActive = parent?.isTripActive == true
                let renderer = MKCircleRenderer(circle: circle)
                renderer.fillColor = accent.withAlphaComponent(isActive ? 0.18 : 0.10)
                renderer.strokeColor = accent
                renderer.lineWidth = 2
                renderer.lineDashPattern = isActive ? nil : [6, 4]
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let parent else { return nil }
            if annotation === target {
                let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
                view.markerTintColor = UIColor(AppConstants.Colors.primaryAccent)
                view.glyphImage = UIImage(systemName: parent.isTripActive ? "bell.and.waves.left.and.right.fill" : "mappin")
                view.displayPriority = .required
                return view
            }
            // Sin viaje, tu ubicación es el punto azul de siempre.
            guard annotation === ride || (annotation is MKUserLocation && parent.isTripActive && parent.simulatedUser == nil) else { return nil }
            let marker = UIHostingController(rootView: marker(for: annotation as? MKUserLocation))
            if annotation is MKUserLocation { userMarker = marker }
            marker.view.backgroundColor = .clear
            marker.view.frame = CGRect(x: -32, y: -32, width: 64, height: 64)
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            view.addSubview(marker.view)
            view.displayPriority = .required
            return view
        }
    }
}
