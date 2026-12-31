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
    /// Por dónde caminas: punteado, por las calles.
    var walks: [[RouteCoordinate]] = []
    /// Todo el viaje es caminando: el camino entero va punteado.
    var isOnFoot = false
    let userCoordinate: CLLocationCoordinate2D?
    let style: MapStyleOption
    /// Lo que BusNap lleva aprendido de tu ruta en este viaje.
    var trail: [RouteCoordinate] = []
    let hasArrived: Bool
    var usesOfflineMap = false
    var vehicle: VehicleKind = .bus
    /// Qué parte del viaje se enseña: cada encuadre es otra imagen.
    var focus = TripFocus.route
    /// Mientras esperas, una luz recorre tu ruta una sola vez.
    var tracesRoute = false
    /// Ya vas dormido: más oscuro.
    var isAsleep = false

    @State private var rendered: Rendered?
    /// Hasta dónde va la luz; `nil` si no hay.
    @State private var trace: Double?
    @State private var hasTraced = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Rendered {
        let image: UIImage
        /// De coordenadas a puntos de la imagen, venga de Apple o del mapa incluido.
        let point: (CLLocationCoordinate2D) -> CGPoint
        /// Inclinación de la cámara, para dibujar el vehículo igual.
        let pitch: Double
        let focus: TripFocus
    }

    /// Solo lo que obliga a generar otra imagen. La ruta se recalcula cada minuto,
    /// así que cuenta si existe, no su contenido.
    private struct Key: Equatable {
        let destination: Destination?
        let hasRoute: Bool
        let hasUser: Bool
        let style: MapStyleOption
        let size: CGSize
        let target: RouteCoordinate?
        let walks: [[RouteCoordinate]]
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color.night

                if let rendered {
                    Image(uiImage: rendered.image)
                        .resizable()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .id(rendered.focus.target)
                        // El encuadre nuevo llega acercándose.
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 1.12)))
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

                if isAsleep, !hasArrived { night.opacity(0.4).transition(.opacity) }

                if let rendered, let trace, !hasArrived {
                    routeLight(trace, on: rendered.point)
                }

                if let rendered, trail.count > 1, !hasArrived {
                    Path { $0.addLines(trail.map { rendered.point($0.coordinate) }) }
                        .stroke(Color.learned, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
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
                          hasUser: userCoordinate != nil, style: style, size: proxy.size, target: focus.target, walks: walks)) {
                await render(size: proxy.size)
            }
            .task(id: tracesRoute && rendered?.focus == .route) { await playTrace() }
            .animation(.easeInOut(duration: 1.2), value: isAsleep)
            // Los encuadres se salen un poco de la pantalla al entrar.
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// No es tu camión: es el camino que va a hacer.
    private func routeLight(_ end: Double, on point: (CLLocationCoordinate2D) -> CGPoint) -> some View {
        RouteLight(points: routePath.map { point($0.coordinate) }, end: end)
            .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            .shadow(color: .white.opacity(0.8), radius: 8)
    }

    private func playTrace() async {
        guard tracesRoute, rendered?.focus == .route, !hasTraced, !reduceMotion, routePath.count > 1 else { return }
        hasTraced = true
        trace = 0
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { trace = nil; return }
        withAnimation(.easeInOut(duration: 3)) { trace = 1 + RouteLight.length }
        try? await Task.sleep(for: .seconds(3))
        trace = nil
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
        let path = routePath.map(\.coordinate), walks = walks.map { $0.map(\.coordinate) }
        let end = destination.coordinate
        let focus = focus
        let from: CLLocationCoordinate2D, to: CLLocationCoordinate2D
        switch focus {
        case .route: (from, to) = (path.first ?? userCoordinate ?? end, end)
        case .board(let here, let stop, _), .alight(let here, let stop): (from, to) = (here.coordinate, stop.coordinate)
        }

        let options = MKMapSnapshotter.Options()
        options.size = size
        let camera = Self.camera(from: from, to: to, isClose: focus != .route,
                                 through: focus == .route ? [] : walks.first ?? [], in: size)
        options.camera = camera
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
            await renderOffline(path: path, walks: walks, end: end, camera: camera, focus: focus, size: size)
            return
        }
        let image = Self.draw(path: path, walks: walks, end: end, on: isCartoon ? Self.vivid(snapshot.image) : snapshot.image,
                              point: snapshot.point(for:), isCartoon: isCartoon, isOnFoot: isOnFoot, focus: focus)
        withAnimation(.easeOut(duration: 0.5)) { rendered = Rendered(image: image, point: snapshot.point(for:), pitch: 40, focus: focus) }
    }

    private func renderOffline(path: [CLLocationCoordinate2D], walks: [[CLLocationCoordinate2D]], end: CLLocationCoordinate2D, camera: MKMapCamera,
                               focus: TripFocus, size: CGSize) async {
        guard OfflineMap.covers(path.first ?? end), OfflineMap.covers(end) else { return }
        let center = MKMapPoint(camera.centerCoordinate)
        // Lo que la cámara de Apple alcanza a ver a esa distancia, visto desde arriba.
        let meters = camera.centerCoordinateDistance * 0.536
        let projection = OfflineMapPainter.Projection(
            center: CGPoint(x: center.x, y: center.y),
            scale: size.height / (meters * MKMapPointsPerMeterAtLatitude(camera.centerCoordinate.latitude)),
            heading: camera.heading * .pi / 180, size: size)
        let palette: OfflineMapPalette = isCartoon ? .light : .dark
        guard let map = await Self.offlineImage(projection, palette: palette), !Task.isCancelled else { return }
        let image = Self.draw(path: path, walks: walks, end: end, on: map, point: projection.point(for:), isCartoon: isCartoon, isOnFoot: isOnFoot, focus: focus)
        withAnimation(.easeOut(duration: 0.5)) { rendered = Rendered(image: image, point: projection.point(for:), pitch: 0, focus: focus) }
    }

    @concurrent
    private nonisolated static func offlineImage(_ projection: OfflineMapPainter.Projection, palette: OfflineMapPalette) async -> UIImage? {
        OfflineMap.merida.map { OfflineMapPainter(map: $0, palette: palette).image(projection) }
    }

    /// Mira hacia el destino, que queda arriba. El viaje ocupa la mitad superior.
    private static func camera(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D, isClose: Bool,
                               through walk: [CLLocationCoordinate2D], in size: CGSize) -> MKMapCamera {
        let a = MKMapPoint(start), b = MKMapPoint(end)
        let length = a.distance(to: b)
        let heading = length < 50 ? 0 : atan2(b.x - a.x, a.y - b.y) * 180 / .pi
        // El centro queda por detrás de la salida para dejar sitio al arco.
        let center = MKMapPoint(x: a.x + (b.x - a.x) * -0.28, y: a.y + (b.y - a.y) * -0.28)
        // Si el camino rodea una manzana, también tiene que caber a lo ancho.
        let dx = b.x - a.x, dy = b.y - a.y, span = max(hypot(dx, dy), 1)
        var aside = 0.0
        for coordinate in walk {
            let p = MKMapPoint(coordinate)
            aside = max(aside, abs((p.x - a.x) * dy - (p.y - a.y) * dx) / span)
        }
        let meters = aside / MKMapPointsPerMeterAtLatitude(start.latitude)
        let wide = meters * 2.6 / 0.536 * Double(size.height / size.width)
        return MKMapCamera(lookingAtCenter: center.coordinate, fromDistance: max(isClose ? 700 : 1_600, length * 4.4, wide),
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

    private static func draw(path: [CLLocationCoordinate2D], walks: [[CLLocationCoordinate2D]], end: CLLocationCoordinate2D,
                             on map: UIImage, point: (CLLocationCoordinate2D) -> CGPoint, isCartoon: Bool, isOnFoot: Bool, focus: TripFocus) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = map.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: map.size, format: format).image { _ in
            map.draw(at: .zero)

            if isOnFoot {
                drawWalk(path.map(point), isCartoon: isCartoon)
            } else if path.count > 1 {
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

            walks.forEach { drawWalk($0.map(point), isCartoon: isCartoon) }
            if case .board(_, let stop, let route) = focus { drawBadge(route, at: point(stop.coordinate)) }

            // Ya casi: la bandera va donde te bajas, aunque ahí solo cambies de camión.
            let flag: CGPoint = if case .alight(_, let stop) = focus { point(stop.coordinate) } else { point(end) }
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

private extension TripBackdrop {
    /// La caminata, punteada por las calles.
    static func drawWalk(_ points: [CGPoint], isCartoon: Bool) {
        guard points.count > 1 else { return }
        let walk = UIBezierPath()
        walk.move(to: points[0])
        points.dropFirst().forEach { walk.addLine(to: $0) }
        walk.lineWidth = 6
        walk.lineCapStyle = .round
        walk.lineJoinStyle = .round
        walk.setLineDash([0.1, 11], count: 2, phase: 0)
        (isCartoon ? UIColor(Color.ink) : .white).setStroke()
        walk.stroke()
    }

    /// El número del camión sobre su parada.
    static func drawBadge(_ route: TransitNetwork.Route, at stop: CGPoint) {
        let text = NSAttributedString(string: route.name, attributes: [
            .font: UIFont.systemFont(ofSize: 17, weight: .heavy), .foregroundColor: UIColor(Color(routeHex: route.textColor)),
        ])
        let size = text.size()
        let badge = CGRect(x: stop.x - size.width / 2 - 10, y: stop.y - size.height / 2 - 5,
                           width: size.width + 20, height: size.height + 10)
        let capsule = UIBezierPath(roundedRect: badge, cornerRadius: badge.height / 2)
        UIColor(Color(routeHex: route.color)).setFill()
        capsule.fill()
        UIColor.white.setStroke()
        capsule.lineWidth = 2
        capsule.stroke()
        text.draw(at: CGPoint(x: badge.minX + 10, y: badge.minY + 5))
    }
}

/// Un pedazo de la ruta que avanza. Es una figura propia porque los dos extremos
/// salen del mismo valor: animados por separado empiezan y terminan juntos.
private struct RouteLight: Shape {
    static let length = 0.18
    let points: [CGPoint]
    var end: Double

    var animatableData: Double {
        get { end }
        set { end = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines(points)
        return path.trimmedPath(from: min(max(end - Self.length, 0), 1), to: min(end, 1))
    }
}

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

