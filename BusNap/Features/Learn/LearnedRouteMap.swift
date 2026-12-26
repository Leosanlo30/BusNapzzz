//
//  LearnedRouteMap.swift
//  BusNap
//

import MapKit
import SwiftUI

/// Tu ruta en el mapa, quieta: por dónde pasa, dónde se detiene y dónde te bajas.
struct LearnedRouteMap: View {
    let route: LearnedRoute
    var showsStops = false

    var body: some View {
        Map(position: .constant(camera), interactionModes: []) {
            MapPolyline(coordinates: route.path.map(\.coordinate))
                .stroke(.white, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            MapPolyline(coordinates: route.path.map(\.coordinate))
                .stroke(Color(routeHex: route.color.hex), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            if showsStops {
                ForEach(Array(stops.enumerated()), id: \.offset) { _, stop in
                    Annotation("", coordinate: stop) {
                        Circle().fill(.white).stroke(Color.night, lineWidth: 3).frame(width: 14, height: 14)
                    }
                }
            }
            if let end = route.path.last {
                Annotation("", coordinate: end.coordinate) {
                    Image(systemName: "flag.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 32, height: 32)
                        .background(.white, in: Circle())
                }
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var stops: [CLLocationCoordinate2D] {
        let alongs = Geometry.alongs(route.path)
        return route.stopAlongs.compactMap { Geometry.point(at: $0, on: route.path, alongs: alongs) }
    }

    private var camera: MapCameraPosition {
        let rect = route.path.reduce(MKMapRect.null) {
            $0.union(MKMapRect(origin: MKMapPoint($1.coordinate), size: MKMapSize(width: 1, height: 1)))
        }
        let side = max(rect.width, rect.height, 2_000)
        return .rect(rect.insetBy(dx: -side * 0.18, dy: -side * 0.18))
    }
}

/// Nombre y color del camión. Se usa al aprenderlo y al editarlo.
struct LearnedRouteFields: View {
    @Binding var name: String
    @Binding var color: LearnedColor
    var typing: (Bool) -> Void = { _ in }

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("¿Cómo se llama tu camión?").font(.headline)
                TextField("Ruta 12", text: $name)
                    .font(.title3)
                    .submitLabel(.done)
                    .focused($isFocused)
                    .onChange(of: isFocused) { _, focused in typing(focused) }
                    .autocorrectionDisabled()
                    .padding(.horizontal, Space.l)
                    .frame(minHeight: 52)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .accessibilityLabel("Nombre del camión")
            }
            HStack(spacing: 0) {
                ForEach(LearnedColor.allCases) { option in
                    Button { color = option } label: {
                        Circle()
                            .fill(Color(routeHex: option.hex))
                            .frame(width: 36, height: 36)
                            .overlay {
                                if color == option {
                                    Image(systemName: "checkmark").font(.body.weight(.bold))
                                        .foregroundStyle(Color(routeHex: LearnedColor.ink)).fixedGlyph()
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                    .accessibilityAddTraits(color == option ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: color)
        }
    }
}
