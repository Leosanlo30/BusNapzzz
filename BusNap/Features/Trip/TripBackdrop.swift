//
//  TripBackdrop.swift
//  BusNap
//

import SwiftUI
import MapKit
import CoreImage.CIFilterBuiltins

/// Fondo del viaje: una sola imagen del mapa con la ruta dibujada.
///
/// `MKMapSnapshotter` la genera una vez por viaje. Después, mover el autobús es
/// cambiar un `offset`, sin volver a renderizar el mapa.
struct TripBackdrop: View {
    let destination: Destination?
    let routePath: [RouteCoordinate]
    let userCoordinate: CLLocationCoordinate2D?
    let style: MapStyleOption
    let hasArrived: Bool
    var vehicle: VehicleKind = .bus

    @State private var rendered: Rendered?

    private struct Rendered {
        let image: UIImage
        let snapshot: MKMapSnapshotter.Snapshot
    }

    /// Solo lo que obliga a generar otra imagen. La ruta se recalcula cada minuto,
    /// así que cuenta si existe, no su contenido.
    private struct Key: Equatable {
        let destination: Destination?
        let hasRoute: Bool
        let hasUser: Bool
        let style: MapStyleOption
        let size: CGSize
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color.night

                if let rendered {
                    Image(uiImage: rendered.image)
                        .resizable()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .transition(.opacity)
                }

                if !isCartoon || hasArrived {
                    // El mapa de Apple ya es oscuro: solo un velo ligero de noche.
                    DuskOverlay(isSunrise: hasArrived, strength: style.isImagery ? 0.55 : 0.25)
                }
                LinearGradient(stops: [.init(color: .clear, location: 0.22),
                                       .init(color: night.opacity(0.72), location: 0.58),
                                       .init(color: night, location: 0.95)],
                               startPoint: .top, endPoint: .bottom)
                if isCartoon {
                    // La barra de estado es blanca y este mapa es claro.
                    LinearGradient(colors: [night.opacity(0.75), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.16))
                }

                // Encima de los degradados, para que no se oscurezca.
                if let rendered, let userCoordinate, !hasArrived {
                    let point = rendered.snapshot.point(for: userCoordinate)
                    marker(angle: routeAngle(at: userCoordinate, on: rendered.snapshot))
                        .position(x: point.x, y: point.y)
                        .animation(.easeOut(duration: 0.6), value: point)
                }
            }
            .task(id: Key(destination: destination, hasRoute: routePath.count > 1,
                          hasUser: userCoordinate != nil, style: style, size: proxy.size)) {
                await render(size: proxy.size)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var isCartoon: Bool { style == .cartoon }
    private var night: Color { isCartoon ? .ink : .black }

    @ViewBuilder
    private func marker(angle: Double?) -> some View {
        if isCartoon {
            Circle().fill(Color.cartoonRed).stroke(.white, lineWidth: 4).stroke(Color.ink, lineWidth: 1.5)
                .frame(width: 24, height: 24)
        } else {
            // La cámara de la imagen está inclinada 40°.
            VehicleMarker(kind: vehicle, angle: angle, pitch: 40, size: 72)
        }
    }

    /// Hacia dónde sigue la ruta desde tu posición, medido en la imagen.
    private func routeAngle(at user: CLLocationCoordinate2D, on snapshot: MKMapSnapshotter.Snapshot) -> Double? {
        let points = routePath.map(\.coordinate)
        guard points.count > 1 else { return nil }
        let here = MKMapPoint(user)
        guard let nearest = points.indices.min(by: {
            MKMapPoint(points[$0]).distance(to: here) < MKMapPoint(points[$1]).distance(to: here)
        }) else { return nil }
        let from = nearest == points.count - 1 ? points[nearest - 1] : points[nearest]
        let to = nearest == points.count - 1 ? points[nearest] : points[nearest + 1]
        let a = snapshot.point(for: from), b = snapshot.point(for: to)
        guard hypot(b.x - a.x, b.y - a.y) > 0.5 else { return nil }
        return Double(atan2(b.x - a.x, a.y - b.y)) * 180 / Double.pi
    }

    private func render(size: CGSize) async {
        guard let destination, size.width > 0, size.height > 0 else { return }
        let path = routePath.map(\.coordinate)
        let end = destination.coordinate
        let start = path.first ?? userCoordinate ?? end

        let options = MKMapSnapshotter.Options()
        options.size = size
        options.camera = Self.camera(from: start, to: end)
        options.traitCollection = UITraitCollection(userInterfaceStyle: isCartoon ? .light : .dark)
        options.preferredConfiguration = switch style {
        case .satellite, .hybrid: MKImageryMapConfiguration(elevationStyle: .realistic)
        case .cartoon: Self.cartoonConfiguration
        case .standard, .transit: Self.appleMapConfiguration
        }

        // Sin conexión puede fallar: queda el color de fondo y todo sigue legible.
        guard let snapshot = try? await MKMapSnapshotter(options: options).start(), !Task.isCancelled else { return }
        let image = Self.draw(path: path, end: end, on: snapshot, isCartoon: isCartoon)
        withAnimation(.easeOut(duration: 0.5)) { rendered = Rendered(image: image, snapshot: snapshot) }
    }

    /// Mira hacia el destino, que queda arriba. El viaje ocupa la mitad superior.
    private static func camera(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> MKMapCamera {
        let a = MKMapPoint(start), b = MKMapPoint(end)
        let length = a.distance(to: b)
        let heading = length < 50 ? 0 : atan2(b.x - a.x, a.y - b.y) * 180 / .pi
        // El centro queda por detrás de la salida para dejar sitio al arco.
        let center = MKMapPoint(x: a.x + (b.x - a.x) * -0.28, y: a.y + (b.y - a.y) * -0.28)
        return MKMapCamera(lookingAtCenter: center.coordinate, fromDistance: max(1_600, length * 4.4),
                           pitch: 40, heading: heading < 0 ? heading + 360 : heading)
    }

    /// Mapa estándar de Apple, atenuado y con paradas de transporte visibles.
    private static var appleMapConfiguration: MKStandardMapConfiguration {
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = MKPointOfInterestFilter(including: [.publicTransport])
        return configuration
    }

    private static var cartoonConfiguration: MKStandardMapConfiguration {
        let configuration = MKStandardMapConfiguration(elevationStyle: .realistic)
        configuration.pointOfInterestFilter = .excludingAll
        return configuration
    }

    /// Colores vivos, aplicados una sola vez a la imagen.
    private static func vivid(_ image: UIImage) -> UIImage {
        guard let input = CIImage(image: image) else { return image }
        let filter = CIFilter.colorControls()
        filter.inputImage = input
        filter.saturation = 1.9
        filter.contrast = 1.12
        guard let output = filter.outputImage,
              let result = CIContext().createCGImage(output, from: input.extent) else { return image }
        return UIImage(cgImage: result, scale: image.scale, orientation: image.imageOrientation)
    }

    private static func draw(path: [CLLocationCoordinate2D], end: CLLocationCoordinate2D,
                             on snapshot: MKMapSnapshotter.Snapshot, isCartoon: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = snapshot.image.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: snapshot.image.size, format: format).image { _ in
            (isCartoon ? vivid(snapshot.image) : snapshot.image).draw(at: .zero)

            if path.count > 1 {
                let line = UIBezierPath()
                line.move(to: snapshot.point(for: path[0]))
                path.dropFirst().forEach { line.addLine(to: snapshot.point(for: $0)) }
                line.lineCapStyle = .round
                line.lineJoinStyle = .round
                (isCartoon ? UIColor(Color.ink) : .white).setStroke()
                line.lineWidth = isCartoon ? 15 : 10
                line.stroke()
                UIColor(isCartoon ? Color.cartoonRed : .dusk).setStroke()
                line.lineWidth = isCartoon ? 8 : 6
                line.stroke()
            }

            let point = snapshot.point(for: end)
            let circle = UIBezierPath(arcCenter: point, radius: 17, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
            UIColor.white.setFill()
            circle.fill()
            if isCartoon {
                UIColor(Color.ink).setStroke()
                circle.lineWidth = 4
                circle.stroke()
            }
            let symbol = UIImage(systemName: "flag.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold))?
                .withTintColor(.black, renderingMode: .alwaysOriginal)
            if let symbol {
                symbol.draw(at: CGPoint(x: point.x - symbol.size.width / 2, y: point.y - symbol.size.height / 2))
            }
        }
    }
}

// MARK: - Piezas

/// Tinte de noche, o de amanecer al llegar. Un degradado fijo, sin desenfoque.
struct DuskOverlay: View {
    var isSunrise = false
    var strength = 0.55

    var body: some View {
        LinearGradient(
            colors: isSunrise
                ? [Color.sunriseDeep, Color.sunrise]
                : [Color.night, Color(red: 0.07, green: 0.15, blue: 0.32), Color(red: 0.05, green: 0.11, blue: 0.24)],
            startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)
        )
        .opacity(isSunrise ? 0.36 : strength)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

