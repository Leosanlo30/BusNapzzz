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
    let alarmRadius: CLLocationDistance
    let vehicle: VehicleKind
    let usesOfflineMap: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Group {
            if usesOfflineMap { offline } else { apple }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mapa de tu viaje")
    }

    private var apple: some View {
        // Sin gestos, pero el logo y el enlace "Legal" de Apple siguen ahí.
        Map(position: $position, interactionModes: []) {
            if let journey {
                ForEach(journey.legs) { leg in
                    MapPolyline(coordinates: leg.ridePath.map(\.coordinate))
                        .stroke(Color(routeHex: leg.route.color),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
                Annotation("", coordinate: journey.first.board.coordinate, anchor: .bottom) {
                    RouteBadge(route: journey.first.route)
                        .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
                        .fixedGlyph()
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
