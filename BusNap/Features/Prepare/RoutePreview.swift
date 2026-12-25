//
//  RoutePreview.swift
//  BusNap
//
//  Tu viaje de un vistazo: por dónde va, dónde te subes y dónde te bajas. No se
//  mueve: para explorar está la pestaña Mapa.
//

import MapKit
import SwiftUI

struct RoutePreview: View {
    let destination: Destination?
    let routePath: [RouteCoordinate]
    let journey: Journey?
    /// Lo que se revisó para sugerirla: se enseña una sola vez.
    let search: RouteSearch?
    @Binding var shownSearch: RouteSearch?
    let alarmRadius: CLLocationDistance
    let vehicle: VehicleKind
    let usesOfflineMap: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: MapCameraPosition = .automatic
    /// La búsqueda dibujándose sobre el mapa; `nil` casi siempre.
    @State private var reveal: RouteRevealScene?
    /// Las líneas del mapa esperan a que se dibujen las de encima.
    @State private var hidesRoute = false
    @State private var camera = CameraMotion()

    /// Cuándo se movió el mapa por última vez, sin volver a dibujar la vista.
    private final class CameraMotion {
        var last = ContinuousClock.now
    }

    var body: some View {
        Group {
            if usesOfflineMap { offline } else { apple }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mapa de tu viaje")
    }

    private var apple: some View {
        MapReader { proxy in
            map
                .onMapCameraChange(frequency: .continuous) { _ in camera.last = .now }
                .overlay { if let reveal { RouteRevealLayer(scene: reveal) } }
                .clipped()
                .task(id: search) { await play(on: proxy) }
        }
    }

    private var map: some View {
        // Sin gestos, pero el logo y el enlace "Legal" de Apple siguen ahí.
        Map(position: $position, interactionModes: []) {
            if hidesRoute {
                // La capa de encima las está dibujando.
            } else if let journey {
                ForEach(journey.legs) { leg in
                    MapPolyline(coordinates: leg.ridePath.map(\.coordinate))
                        .stroke(Color(routeHex: leg.route.color),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
                Annotation("", coordinate: journey.first.board.coordinate, anchor: .bottom) {
                    BoardingBadge(route: journey.first.route).fixedGlyph()
                }
                .annotationTitles(.hidden)
            } else if routePath.count > 1 {
                MapPolyline(coordinates: routePath.map(\.coordinate))
                    .stroke(Color.mapAccent(colorScheme),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let destination {
                Annotation("", coordinate: destination.coordinate) { flag }
                    .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .onChange(of: routePath, initial: true) { frame() }
        .onChange(of: destination) { frame() }
    }

    /// Paradas cercanas, otras rutas y la tuya, cuando el mapa ya está quieto. No
    /// hace esperar: "Iniciar viaje" sirve desde el principio.
    private func play(on proxy: MapProxy) async {
        defer { reveal = nil; hidesRoute = false }
        guard let search, search != shownSearch else { return }
        shownSearch = search
        guard !search.journeys.isEmpty, !reduceMotion else { return }
        hidesRoute = true
        let start = ContinuousClock.now
        try? await Task.sleep(for: .milliseconds(500))
        while !Task.isCancelled, ContinuousClock.now - camera.last < .milliseconds(120) {
            guard ContinuousClock.now - start < .seconds(2) else { return }
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard !Task.isCancelled, let scene = scene(of: search, on: proxy) else { return }
        reveal = scene
        try? await Task.sleep(for: .seconds(RouteReveal.complete))
        guard !Task.isCancelled else { return }
        hidesRoute = false
        try? await Task.sleep(for: .seconds(RouteReveal.duration - RouteReveal.complete))
    }

    private func scene(of search: RouteSearch, on proxy: MapProxy) -> RouteRevealScene? {
        guard let journey else { return nil }
        func points(_ path: [RouteCoordinate]) -> [CGPoint] {
            path.compactMap { proxy.convert($0.coordinate, to: .local) }
        }
        func lines(_ legs: [RouteOption]) -> [RouteRevealScene.Line] {
            legs.map { .init(points($0.ridePath), color: Color(routeHex: $0.route.color)) }
        }
        let legs = lines(journey.legs)
        guard legs.allSatisfy({ $0.length > 0 }) else { return nil }
        return RouteRevealScene(
            stops: points(search.nearby),
            others: lines(search.journeys.filter { $0 != journey }.flatMap(\.legs)),
            legs: legs,
            board: proxy.convert(journey.first.board.coordinate, to: .local).map { (journey.first.route, $0) },
            accent: .mapAccent(colorScheme), halo: nil, width: 5, pitch: 0)
    }

    private var flag: some View {
        Image(systemName: "flag.fill")
            .font(.footnote.weight(.bold))
            .foregroundStyle(Color.onChoice)
            .fixedGlyph()
            .frame(width: 30, height: 30)
            .background(Color.choice, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
    }

    private func frame() {
        let points = routePath.count > 1 ? routePath.map(\.coordinate) : destination.map { [$0.coordinate] } ?? []
        guard !points.isEmpty else { return }
        let rect = points.reduce(MKMapRect.null) {
            $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 1, height: 1)))
        }
        let width = max(rect.width, 6_000), height = max(rect.height, 4_000)
        // Más aire arriba, por el número de la ruta sobre su parada.
        position = .rect(MKMapRect(x: rect.midX - width * 0.65, y: rect.midY - height * 0.8,
                                   width: width * 1.3, height: height * 1.5))
    }

    private var offline: some View {
        OfflineMapView(destination: destination, alarmRadius: alarmRadius, routePath: routePath,
                       isTripActive: false, vehicle: vehicle, simulatedUser: nil, followsUser: false,
                       showsStops: false, startRegion: nil, recenter: 0, onTap: { _ in }, onRegionChange: { _ in })
            .allowsHitTesting(false)
            .overlay(alignment: .bottomLeading) { OfflineMapCredit().padding(Space.s) }
    }
}
