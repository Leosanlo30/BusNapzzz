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
    var usesOfflineMap = false
    var vehicle: VehicleKind = .bus

    @State private var rendered: Rendered?
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Rendered {
        let image: UIImage
        /// De coordenadas a puntos de la imagen, venga de Apple o del mapa incluido.
        let point: (CLLocationCoordinate2D) -> CGPoint
        /// Inclinación de la cámara, para dibujar el vehículo igual.
        let pitch: Double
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
                    let point = rendered.point(userCoordinate)
                    marker(angle: routeAngle(at: userCoordinate, on: rendered.point), pitch: rendered.pitch)
                        .position(x: point.x, y: point.y)
                        .animation(.easeOut(duration: 0.6), value: point)
                }

                // Con letra muy grande el texto llega hasta arriba y pasa sobre la ruta.
                if typeSize.isAccessibilitySize, !hasArrived {
                    night.opacity(0.7)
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
    private var night: Color { isCartoon ? .ink : .night }

    @ViewBuilder
    private func marker(angle: Double?, pitch: Double) -> some View {
        if isCartoon {
            Circle().fill(Color.cartoonRed).stroke(.white, lineWidth: 4).stroke(Color.ink, lineWidth: 1.5)
                .frame(width: 24, height: 24)
        } else {
            VehicleMarker(kind: vehicle, angle: angle, pitch: pitch, size: 72)
        }
    }

    /// Hacia dónde sigue la ruta desde tu posición, medido en la imagen.
    private func routeAngle(at user: CLLocationCoordinate2D, on point: (CLLocationCoordinate2D) -> CGPoint) -> Double? {
        let points = routePath.map(\.coordinate)
        guard points.count > 1 else { return nil }
        let here = MKMapPoint(user)
        guard let nearest = points.indices.min(by: {
            MKMapPoint(points[$0]).distance(to: here) < MKMapPoint(points[$1]).distance(to: here)
        }) else { return nil }
        let from = nearest == points.count - 1 ? points[nearest - 1] : points[nearest]
        let to = nearest == points.count - 1 ? points[nearest] : points[nearest + 1]
        let a = point(from), b = point(to)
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

        let snapshot = usesOfflineMap ? nil : try? await MKMapSnapshotter(options: options).start()
        guard !Task.isCancelled else { return }
        guard let snapshot else {
            // Sin conexión, el mapa incluido. Fuera de Mérida queda el color de fondo.
            await renderOffline(path: path, from: start, to: end, size: size)
            return
        }
        let image = Self.draw(path: path, end: end, on: isCartoon ? Self.vivid(snapshot.image) : snapshot.image,
                              point: snapshot.point(for:), isCartoon: isCartoon)
        withAnimation(.easeOut(duration: 0.5)) { rendered = Rendered(image: image, point: snapshot.point(for:), pitch: 40) }
    }

    private func renderOffline(path: [CLLocationCoordinate2D], from start: CLLocationCoordinate2D,
                               to end: CLLocationCoordinate2D, size: CGSize) async {
        guard OfflineMap.covers(start), OfflineMap.covers(end) else { return }
        let camera = Self.camera(from: start, to: end)
        let center = MKMapPoint(camera.centerCoordinate)
        // Lo que la cámara de Apple alcanza a ver a esa distancia, visto desde arriba.
        let meters = camera.centerCoordinateDistance * 0.536
        let projection = OfflineMapPainter.Projection(
            center: CGPoint(x: center.x, y: center.y),
            scale: size.height / (meters * MKMapPointsPerMeterAtLatitude(camera.centerCoordinate.latitude)),
            heading: camera.heading * .pi / 180, size: size)
        let palette: OfflineMapPalette = isCartoon ? .light : .dark
        guard let map = await Self.offlineImage(projection, palette: palette), !Task.isCancelled else { return }
        let image = Self.draw(path: path, end: end, on: map, point: projection.point(for:), isCartoon: isCartoon)
        withAnimation(.easeOut(duration: 0.5)) { rendered = Rendered(image: image, point: projection.point(for:), pitch: 0) }
    }

    @concurrent
    private nonisolated static func offlineImage(_ projection: OfflineMapPainter.Projection, palette: OfflineMapPalette) async -> UIImage? {
        OfflineMap.merida.map { OfflineMapPainter(map: $0, palette: palette).image(projection) }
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
                             on map: UIImage, point: (CLLocationCoordinate2D) -> CGPoint, isCartoon: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = map.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: map.size, format: format).image { _ in
            map.draw(at: .zero)

            if path.count > 1 {
                let line = UIBezierPath()
                line.move(to: point(path[0]))
                path.dropFirst().forEach { line.addLine(to: point($0)) }
                line.lineCapStyle = .round
                line.lineJoinStyle = .round
                (isCartoon ? UIColor(Color.ink) : .white).setStroke()
                line.lineWidth = isCartoon ? 15 : 10
                line.stroke()
                UIColor(isCartoon ? Color.cartoonRed : .moonlight).setStroke()
                line.lineWidth = isCartoon ? 8 : 6
                line.stroke()
            }

            let flag = point(end)
            let circle = UIBezierPath(arcCenter: flag, radius: 17, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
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
                symbol.draw(at: CGPoint(x: flag.x - symbol.size.width / 2, y: flag.y - symbol.size.height / 2))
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
                : [Color.night, .nightMid, .night],
            startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)
        )
        .opacity(isSunrise ? 0.36 : strength)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

