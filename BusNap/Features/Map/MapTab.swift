//
//  MapTab.swift
//  BusNap
//
//  El mapa, entero. Sirve para una cosa: tocar el punto donde te bajas.
//

import CoreLocation
import MapKit
import SwiftUI

struct MapTab: View {
    let viewModel: MapDashboardViewModel
    let usesOfflineMap: Bool

    @Namespace private var mapScope
    /// Cada toque en el botón de ubicación del mapa incluido lo centra en ti.
    @State private var recenter = 0

    var body: some View {
        GeometryReader { proxy in
            LiveMap(viewModel: viewModel, usesOfflineMap: usesOfflineMap,
                    coveredHeight: proxy.safeAreaInsets.bottom, scope: mapScope, recenter: recenter)
        }
        .overlay(alignment: .top) {
            HStack(alignment: .top, spacing: Space.m) {
                hint
                Spacer(minLength: 0)
                controls
            }
            .padding(.horizontal, Space.m)
            .padding(.top, Space.s)
        }
        .mapScope(mapScope)
    }

    /// Sin esto, nada en un mapa vacío dice qué se hace aquí.
    @ViewBuilder
    private var hint: some View {
        if viewModel.isOffline {
            NoticeBanner(kind: .info, icon: "wifi.slash", title: String(localized: "Sin conexión"),
                         message: String(localized: "Toca a dónde vas."), surface: .map)
        } else {
            Label("Toca a dónde vas", systemImage: "hand.tap.fill")
                .font(.headline)
                .padding(.horizontal, Space.l)
                .frame(minHeight: 44)
                .glassSurface(cornerRadius: 22)
        }
    }

    /// Una sola columna, como en Mapas de Apple.
    private var controls: some View {
        VStack(spacing: Space.m) {
            MapStyleMenu(settings: viewModel.settings)
                .glassSurface(cornerRadius: 22)
            if usesOfflineMap {
                // Los botones nativos solo mandan en el mapa de Apple.
                Button { recenter += 1 } label: {
                    Image(systemName: "location")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedGlyph()
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.hapticLight)
                .glassSurface(cornerRadius: 22)
                .accessibilityLabel("Mi ubicación")
            } else {
                Group {
                    MapUserLocationButton(scope: mapScope)
                    MapCompass(scope: mapScope)
                }
                .buttonBorderShape(.circle)
            }
        }
    }
}

// MARK: - Mapa vivo

/// El mapa de Apple o el incluido en la app, con tu destino. Lo usan la pestaña
/// Mapa y el viaje.
struct LiveMap: View {
    let viewModel: MapDashboardViewModel
    let usesOfflineMap: Bool
    /// Lo que tapa la barra o la tarjeta del viaje. Apple exige que su logo y el
    /// enlace "Legal" se vean: el mapa los sube hasta la parte libre.
    let coveredHeight: CGFloat
    var scope: Namespace.ID?
    /// Cada aumento centra el mapa en ti.
    var recenter = 0
    /// Moviste el mapa durante el viaje: deja de seguirte hasta que lo centres.
    var onExplore: (Bool) -> Void = { _ in }

    @Namespace private var ownScope

    var body: some View {
        if usesOfflineMap { offline } else { apple }
    }

    private var offline: some View {
        OfflineMapView(
            destination: viewModel.selectedDestination,
            alarmRadius: viewModel.alarmRadius,
            routePath: viewModel.routePath,
            walks: viewModel.walkPaths,
            journey: viewModel.settings.travelMode == .transit ? viewModel.selectedJourney : nil,
            isTripActive: viewModel.isTripActive,
            vehicle: VehicleKind(viewModel.settings.travelMode),
            simulatedUser: viewModel.simulatedUserCoordinate,
            followsUser: viewModel.settings.followsUserDuringTrip,
            showsStops: viewModel.settings.showsTransitStops,
            startRegion: viewModel.mapVisibleRegion,
            recenter: recenter,
            onTap: { viewModel.handleMapTap(at: $0) },
            onRegionChange: { viewModel.updateVisibleRegion($0) },
            onExplore: onExplore
        )
        .ignoresSafeArea()
        .overlay(alignment: .bottomLeading) {
            OfflineMapCredit()
                .padding(.leading, Space.m)
                .padding(.bottom, viewModel.isTripActive ? coveredHeight : Space.s)
        }
    }

    private var apple: some View {
        ZStack {
            MapCanvas(
                mapScope: scope ?? ownScope,
                destination: viewModel.selectedDestination,
                alarmRadius: viewModel.alarmRadius,
                routePath: viewModel.routePath,
                walks: viewModel.walkPaths,
                journey: viewModel.settings.travelMode == .transit ? viewModel.selectedJourney : nil,
                isTripActive: viewModel.isTripActive,
                vehicle: VehicleKind(viewModel.settings.travelMode),
                simulatedUser: viewModel.simulatedUserCoordinate,
                followsUser: viewModel.settings.followsUserDuringTrip,
                appearance: MapAppearance(settings: viewModel.settings),
                startRegion: viewModel.mapVisibleRegion,
                coveredHeight: coveredHeight,
                recenter: recenter,
                onTap: { viewModel.handleMapTap(at: $0) },
                onRegionChange: { viewModel.updateVisibleRegion($0) },
                onExplore: onExplore
            )
            .ignoresSafeArea()

            if viewModel.settings.mapStyle.isImagery {
                DuskOverlay()
            } else if viewModel.settings.mapStyle == .cartoon {
                // La barra de estado es blanca y este mapa es claro.
                LinearGradient(colors: [.ink.opacity(0.75), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.16))
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }
}

/// La licencia de OpenStreetMap pide el crédito sobre el mapa.
struct OfflineMapCredit: View {
    var body: some View {
        Text("© OpenStreetMap")
            .font(.caption2)
            .foregroundStyle(.primary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

extension Color {
    /// `MapPolyline` no sigue el tema de la ventana: se le da el color ya resuelto.
    static func mapAccent(_ scheme: ColorScheme) -> Color {
        Color(uiColor: UIColor(Color.link).resolvedColor(
            with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)))
    }

    /// Lo que se camina, en cualquier mapa.
    static func mapWalk(_ scheme: ColorScheme) -> Color { scheme == .dark ? .white : .night }

    /// El borde de una línea con el color de su ruta: sin él, la amarilla se pierde de
    /// día y la azul marino, de noche.
    static func mapEdge(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white.opacity(0.8) : .night.opacity(0.65)
    }
}

/// Quita el azul marino del mapa oscuro de Apple, debajo de la ruta: lo que resalta es tu camino.
/// Solo en mapas planos: los edificios 3D quedan fuera del color y se ven manchados.
struct MapNight: MapContent {
    let scheme: ColorScheme

    /// Todo el mundo: BusNap también aprende rutas fuera de Mérida.
    private static let world: [MKMapPoint] = {
        let all = MKMapRect.world
        return [.init(x: all.minX, y: all.minY), .init(x: all.maxX, y: all.minY),
                .init(x: all.maxX, y: all.maxY), .init(x: all.minX, y: all.maxY)]
    }()

    var body: some MapContent {
        if scheme == .dark {
            MapPolygon(points: Self.world)
                .foregroundStyle(Color.surface.opacity(0.6))
                .mapOverlayLevel(level: .aboveRoads)
        }
    }
}

extension StrokeStyle {
    /// Puntos redondos, como los pasos: así se ve que ese tramo es a pie.
    static let walk = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: [0.1, 9])
}

// MARK: - Map Style Menu

/// Selector rápido del tipo de mapa y capas, como el botón de mapas de Apple Maps.
private struct MapStyleMenu: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Menu {
            Picker("Tipo de mapa", selection: $settings.mapStyle) {
                ForEach(MapStyleOption.allCases) { option in
                    Label(option.label, systemImage: option.icon).tag(option)
                }
            }
            Section("Capas") {
                Toggle(isOn: $settings.showsTraffic) {
                    Label("Tráfico", systemImage: "car.2")
                }
                Toggle(isOn: $settings.showsTransitStops) {
                    Label("Paradas de transporte", systemImage: "bus")
                }
                Toggle(isOn: $settings.showsRealisticElevation) {
                    Label("Edificios en 3D", systemImage: "building.2")
                }
            }
        } label: {
            Image(systemName: settings.mapStyle.icon)
                .font(.title3.weight(.medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.primary)
                .fixedGlyph()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Tipo de mapa")
    }
}

// MARK: - Map Appearance

/// Valores de estilo del mapa. `Equatable` para que el `MapCanvas` solo se
/// reevalúe cuando cambian de verdad.
struct MapAppearance: Equatable {
    let style: MapStyleOption
    let showsTraffic: Bool
    let showsTransitStops: Bool
    let realisticElevation: Bool

    @MainActor
    init(settings: AppSettings) {
        style = settings.mapStyle
        showsTraffic = settings.showsTraffic
        showsTransitStops = settings.showsTransitStops
        realisticElevation = settings.showsRealisticElevation
    }

    var mapStyle: MapStyle {
        let elevation: MapStyle.Elevation = realisticElevation ? .realistic : .flat
        let pointsOfInterest: PointOfInterestCategories = showsTransitStops
            ? .including([.publicTransport])
            : .excludingAll

        switch style {
        case .standard:
            return .standard(elevation: elevation, pointsOfInterest: pointsOfInterest, showsTraffic: showsTraffic)
        case .transit:
            return .standard(elevation: elevation, emphasis: .muted,
                             pointsOfInterest: .including([.publicTransport]), showsTraffic: showsTraffic)
        case .hybrid:
            return .hybrid(elevation: elevation, pointsOfInterest: pointsOfInterest, showsTraffic: showsTraffic)
        case .satellite:
            return .imagery(elevation: elevation)
        case .cartoon:
            return .standard(elevation: elevation, pointsOfInterest: pointsOfInterest, showsTraffic: showsTraffic)
        }
    }
}

// MARK: - Isolated Map Canvas
//
// Receives plain values + closures instead of the whole view model, so
// search text and other screen state never touch it.

@MainActor
private struct MapCanvas: View {

    let mapScope: Namespace.ID
    let destination: Destination?
    let alarmRadius: CLLocationDistance
    let routePath: [RouteCoordinate]
    let walks: [[RouteCoordinate]]
    /// La ruta del Va y Ven elegida: cada camión se dibuja con su color.
    let journey: Journey?
    let isTripActive: Bool
    /// Camión, coche o flecha a pie, según la forma de viajar.
    let vehicle: VehicleKind
    /// "Simular viaje": la posición de la ruta, no la del GPS.
    let simulatedUser: CLLocationCoordinate2D?
    let followsUser: Bool
    let appearance: MapAppearance
    /// Donde estaba el mapa sin conexión, al regresar de él.
    let startRegion: MKCoordinateRegion?
    let coveredHeight: CGFloat
    let recenter: Int
    let onTap: (CLLocationCoordinate2D) -> Void
    let onRegionChange: (MKCoordinateRegion) -> Void
    let onExplore: (Bool) -> Void

    /// Centro de Mérida, mientras no se conoce la ubicación.
    private static let merida = CLLocationCoordinate2D(latitude: 20.9674, longitude: -89.6237)

    @State private var cameraPosition: MapCameraPosition = .userLocation(
        fallback: .camera(MapCamera(centerCoordinate: merida, distance: 6_000, pitch: 55)))
    @State private var hasTilted = false
    /// Orientación de la cámara, para que el autobús apunte a la calle correcta.
    @State private var cameraHeading: CLLocationDirection = 0
    @State private var cameraPitch: Double = 0

    @Environment(\.colorScheme) private var colorScheme

    private var isCartoon: Bool { appearance.style == .cartoon }

    private var accent: Color {
        if isCartoon { return .cartoonRed }
        if appearance.style.isImagery { return .moonlight }
        return .mapAccent(colorScheme)
    }

    private var walkInk: Color {
        appearance.style.isImagery ? .white : .mapWalk(isCartoon ? .light : colorScheme)
    }

    var body: some View {
        MapReader { proxy in
            Map(position: $cameraPosition, scope: mapScope) {
                if isTripActive, let simulatedUser {
                    Annotation(vehicle.accessibilityName, coordinate: simulatedUser, anchor: .center) {
                        VehicleMarker(kind: vehicle, angle: nil, pitch: cameraPitch)
                    }
                    .annotationTitles(.hidden)
                } else if isTripActive {
                    // Durante el viaje eres tu vehículo, que gira con tu rumbo.
                    UserAnnotation { userLocation in
                        VehicleMarker(kind: vehicle,
                                      angle: VehicleMarker.screenAngle(course: userLocation.location?.course,
                                                                       speed: userLocation.location?.speed,
                                                                       cameraHeading: cameraHeading),
                                      pitch: cameraPitch)
                    }
                } else {
                    UserAnnotation()
                }

                if routePath.count > 1, vehicle == .walker {
                    // Todo el viaje es caminando.
                    MapPolyline(coordinates: routePath.map(\.coordinate)).stroke(walkInk, style: .walk)
                } else if routePath.count > 1 {
                    if isCartoon {
                        MapPolyline(coordinates: routePath.map(\.coordinate))
                            .stroke(Color.ink, style: StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round))
                    } else if appearance.style.isImagery {
                        MapPolyline(coordinates: routePath.map(\.coordinate))
                            .stroke(.white, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                    } else if let journey {
                        ForEach(journey.legs) { leg in
                            MapPolyline(coordinates: leg.ridePath.map(\.coordinate))
                                .stroke(Color.mapEdge(colorScheme), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                        }
                    }
                    if let journey {
                        ForEach(journey.legs) { leg in
                            MapPolyline(coordinates: leg.ridePath.map(\.coordinate))
                                .stroke(Color(routeHex: leg.route.color),
                                        style: StrokeStyle(lineWidth: isCartoon ? 8 : 6, lineCap: .round, lineJoin: .round))
                        }
                    } else {
                        MapPolyline(coordinates: routePath.map(\.coordinate))
                            .stroke(accent,
                                    style: StrokeStyle(lineWidth: isCartoon ? 8 : 6, lineCap: .round, lineJoin: .round))
                    }
                }

                ForEach(walks, id: \.self) { walk in
                    MapPolyline(coordinates: walk.map(\.coordinate))
                        .stroke(walkInk, style: .walk)
                }

                if let leg = journey?.first, !isTripActive {
                    // Dónde subirte. El transbordo ya lo marca el cambio de color de la línea.
                    Annotation("", coordinate: leg.board.coordinate, anchor: .bottom) {
                        RouteBadge(route: leg.route)
                            .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
                            .accessibilityLabel("Súbete a la \(leg.route.name) aquí")
                    }
                    .annotationTitles(.hidden)
                }

                if let destination {
                    // Zona de alarma: al entrar en ella suena el despertador.
                    MapCircle(center: destination.coordinate, radius: alarmRadius)
                        .foregroundStyle(accent.opacity(isTripActive ? 0.18 : 0.10))
                        .stroke(accent, style: StrokeStyle(lineWidth: 2, dash: isTripActive ? [] : [6, 4]))

                    Marker(destination.name ?? String(localized: "Destino"),
                           systemImage: isTripActive ? "bell.and.waves.left.and.right.fill" : "mappin",
                           coordinate: destination.coordinate)
                        .tint(accent)
                }
            }
            // Al empezar o terminar el viaje el mapa se arma de nuevo: MapKit no
            // siempre cambia la figura de tu ubicación y podía quedarse el vehículo.
            .id(isTripActive)
            .mapStyle(appearance.mapStyle)
            .safeAreaPadding(.bottom, coveredHeight)
            // Con los valores neutros no se aplica ningún filtro.
            .saturation(isCartoon ? 1.9 : 1)
            .contrast(isCartoon ? 1.12 : 1)
            .transformEnvironment(\.colorScheme) { if isCartoon { $0 = .light } }
            .onTapGesture { position in
                guard !isOnLegalLink(position), let coordinate = proxy.convert(position, from: .local) else { return }
                onTap(coordinate)
            }
            .mapControls {
                // Los botones de ubicación, 3D y brújula viven en la columna flotante.
                MapScaleView()
            }
            .onAppear {
                // Al abrir el mapa del viaje se ve por dónde vas, no la última zona que miraste.
                if isTripActive, followsUser { return centerOnUser() }
                guard let startRegion, !hasTilted else { return }
                hasTilted = true
                cameraPosition = .region(startRegion)
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                onRegionChange(context.region)
                cameraHeading = context.camera.heading
                cameraPitch = context.camera.pitch
                tiltOnce(context.camera)
            }
            .onChange(of: routePath) { _, newPath in
                guard !isTripActive || !followsUser else { return }
                frame(newPath)
            }
            .onChange(of: destination) { _, newDestination in
                guard let newDestination, routePath.isEmpty, !isTripActive else { return }
                withAnimation(.easeInOut(duration: 0.6)) {
                    cameraPosition = .camera(MapCamera(centerCoordinate: newDestination.coordinate,
                                                       distance: max(alarmRadius * 5, 3_000)))
                }
            }
            .onChange(of: simulatedUser.map(SimulatedPoint.init), initial: true) { _, point in
                // "Simular viaje": la cámara sigue al vehículo de la ruta, no al GPS real.
                // Si estás explorando, no te lo quita de las manos.
                guard point != nil, followsUser, !cameraPosition.positionedByUser else { return }
                withAnimation(.easeInOut(duration: 0.8)) { centerOnUser() }
            }
            .onChange(of: cameraPosition.positionedByUser) { _, explores in
                if isTripActive { onExplore(explores) }
            }
            .onChange(of: recenter) {
                withAnimation(.easeInOut(duration: 0.5)) { centerOnUser() }
            }
            .onChange(of: isTripActive) { _, active in
                guard active, followsUser, simulatedUser == nil else { return }
                withAnimation(.easeInOut(duration: 0.8)) { centerOnUser() }
            }
        }
    }

    /// En tu vehículo: el de la simulación o el del GPS, que además se sigue.
    private func centerOnUser() {
        if let simulatedUser {
            cameraPosition = .camera(MapCamera(centerCoordinate: simulatedUser, distance: 1_800,
                                               heading: 0, pitch: cameraPitch))
        } else {
            cameraPosition = .userLocation(followsHeading: false, fallback: .automatic)
        }
    }

    /// Tocar "Legal" abre los avisos de Apple: no debe elegir también un destino.
    private func isOnLegalLink(_ position: CGPoint) -> Bool {
        let bottom = UIScreen.main.bounds.height - coveredHeight
        return position.x < 140 && (bottom - 36...bottom).contains(position.y)
    }

    /// Coordenada comparable para seguir al vehículo simulado.
    private nonisolated struct SimulatedPoint: Equatable {
        let latitude: Double
        let longitude: Double
        init(_ coordinate: CLLocationCoordinate2D) {
            latitude = coordinate.latitude
            longitude = coordinate.longitude
        }
        var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    }

    /// Al encontrar al usuario, inclina la cámara una vez. Después manda él.
    private func tiltOnce(_ camera: MapCamera) {
        guard !hasTilted, appearance.realisticElevation, cameraPosition.followsUserLocation, destination == nil else { return }
        let center = CLLocation(latitude: camera.centerCoordinate.latitude, longitude: camera.centerCoordinate.longitude)
        let fallback = CLLocation(latitude: Self.merida.latitude, longitude: Self.merida.longitude)
        guard center.distance(from: fallback) > 50 else { return }
        hasTilted = true
        withAnimation(.easeInOut(duration: 1)) {
            cameraPosition = .camera(MapCamera(centerCoordinate: camera.centerCoordinate, distance: 3_200, pitch: 55))
        }
    }

    /// Encuadra la ruta completa.
    private func frame(_ path: [RouteCoordinate]) {
        guard path.count > 1 else { return }
        let rect = path.reduce(MKMapRect.null) { partial, point in
            partial.union(MKMapRect(origin: MKMapPoint(point.coordinate), size: MKMapSize(width: 1, height: 1)))
        }
        // El mapa ya encuadra en la parte que deja libre la hoja (`coveredHeight`):
        // solo falta aire alrededor, y más arriba por la barra de estado y el pin.
        let width = max(rect.width, 3_000), height = max(rect.height, 3_000)
        let framed = MKMapRect(x: rect.midX - width * 0.8, y: rect.midY - height * 0.95, width: width * 1.6, height: height * 1.6)
        withAnimation(.easeInOut(duration: 0.8)) {
            cameraPosition = .rect(framed)
        }
    }
}
