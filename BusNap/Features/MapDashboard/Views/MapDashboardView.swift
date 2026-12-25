import SwiftUI
import StoreKit
import MapKit
import CoreLocation

/// Root dashboard. The Map layer and the bottom sheet are deliberately
/// separated: `MapCanvas` only receives plain map values, so sheet state
/// transitions (Initial → Configuring → Active) never redraw the Map.
@MainActor
struct MapDashboardView: View {

    @Bindable var viewModel: MapDashboardViewModel
    @Environment(ThemeManager.self) private var theme
    @Environment(\.requestReview) private var requestReview
    /// B6: la guía rápida tapa todo la primera vez; la hoja espera a que termine.
    @State private var showsGuide: Bool
    /// Pantalla de carga: solo la primera vez, antes de la guía.
    @State private var showsLoading: Bool
    /// El mapa ya dio su primera región: la pantalla de carga puede terminar.
    @State private var isMapReady = false
    @State private var canStartGuide: Bool
    /// El mapa de Mérida incluido en la app, en lugar del de Apple.
    @State private var usesOfflineMap: Bool
    /// Cada toque en el botón de ubicación del mapa incluido lo centra en ti.
    @State private var recenter = 0

    init(viewModel: MapDashboardViewModel) {
        self.viewModel = viewModel
        var shows = StartGuide.shouldShow(viewModel.settings)
        var demoMode: String?
        #if DEBUG
        demoMode = DemoLaunch.mode
        if let demoMode { shows = demoMode == "guide" }
        #endif
        _showsGuide = State(initialValue: shows)
        let loads = LoadingDrive.shouldShow(isFirstTime: shows, isTripActive: viewModel.isTripActive, demoMode: demoMode)
        _showsLoading = State(initialValue: loads)
        _canStartGuide = State(initialValue: !loads)
        _usesOfflineMap = State(initialValue: Self.wantsOfflineMap(viewModel))
    }
    @Namespace private var mapScope

    /// El usuario pidió ver el mapa vivo durante el viaje.
    @State private var showsLiveMap = false
    @Environment(\.dynamicTypeSize) private var typeSize
    /// "159 rutas revisadas: 3 te llevan", unos segundos sobre el mapa.
    @State private var found: String?

    /// Durante el viaje el mapa vivo se retira por completo y deja de gastar GPU.
    private var isResting: Bool {
        viewModel.showsWakeScreen || (viewModel.isTripActive && !showsLiveMap)
    }

    private static func wantsOfflineMap(_ viewModel: MapDashboardViewModel) -> Bool {
        let place = viewModel.userCoordinate ?? viewModel.mapVisibleRegion?.center
        return OfflineMapPolicy.shouldUse(isOffline: viewModel.isOffline,
                                          always: viewModel.settings.alwaysUsesOfflineMap,
                                          isInsideMerida: place.map(OfflineMap.covers) ?? true)
    }

    /// Sin internet el cambio es inmediato; de regreso se espera a que la señal aguante.
    private func chooseMap(wantsOffline: Bool) async {
        if !wantsOffline, usesOfflineMap {
            try? await Task.sleep(for: OfflineMapPolicy.steadyConnection)
            guard !Task.isCancelled else { return }
        }
        usesOfflineMap = wantsOffline
    }

    /// "Cae la noche": el mapa vivo se funde con la noche del viaje en 0.5 s.
    private var nightfall: AnyTransition {
        .opacity.animation(.easeInOut(duration: 0.5))
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if isResting {
                TripBackdrop(destination: viewModel.selectedDestination,
                             routePath: viewModel.routePath,
                             userCoordinate: viewModel.userCoordinate,
                             style: viewModel.settings.mapStyle,
                             hasArrived: viewModel.showsWakeScreen,
                             usesOfflineMap: usesOfflineMap,
                             vehicle: VehicleKind(viewModel.settings.travelMode))
                    .transition(nightfall)
            } else {
                liveMap
                    .transition(nightfall)
            }

            if viewModel.showSheet {
                mapControls
                foundCaption
            } else {
                TripView(viewModel: viewModel, showsLiveMap: $showsLiveMap)
            }
        }
        .mapScope(mapScope)
        .overlay {
            // Espera a la pantalla de carga: si no, su ejemplo correría tapado.
            if showsGuide, canStartGuide {
                StartGuideView(settings: viewModel.settings) {
                    withAnimation(.easeInOut(duration: 0.3)) { showsGuide = false }
                    // Los permisos se piden después de la guía, no encima de ella.
                    viewModel.onAppear()
                }
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
        // El mapa carga debajo; VoiceOver no lo lee hasta que se ve.
        .accessibilityHidden(showsLoading)
        .overlay {
            if showsLoading {
                LoadingView(isReady: isMapReady, onFinish: finishLoading)
                    .transition(.opacity)
            }
        }
        // Un viaje que empieza desde Siri o el widget no espera a la animación.
        .onChange(of: viewModel.isTripActive) { _, isActive in
            if isActive, showsLoading { finishLoading() }
        }
        .onAppear { if !showsGuide, !showsLoading { viewModel.onAppear() } }
        .task(id: Self.wantsOfflineMap(viewModel)) { await chooseMap(wantsOffline: Self.wantsOfflineMap(viewModel)) }
        .onChange(of: viewModel.wantsReview) { _, wants in
            guard wants else { return }
            Task {
                // Que primero termine de cerrarse la llegada.
                try? await Task.sleep(for: .seconds(1))
                requestReview()
                viewModel.reviewRequested()
            }
        }
        .onChange(of: viewModel.isTripActive) { _, isActive in
            if !isActive { showsLiveMap = false }
        }
        .sheet(isPresented: .init(get: { viewModel.showSheet && !showsGuide && !showsLoading }, set: { _ in })) {
            BottomSheetContent(viewModel: viewModel)
                .presentationDetents(
                    viewModel.currentDetents,
                    selection: $viewModel.selectedDetent
                )
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(true)
                .presentationBackgroundInteraction(.enabled(upThrough: .large))
        }
    }

    /// Qué se revisó, junto a las líneas que se dibujan. Se va solo: en la hoja se
    /// queda escrito.
    private var foundCaption: some View {
        ZStack {
            // Con letra muy grande taparía el mapa; en la hoja también está.
            if let found, !typeSize.isAccessibilitySize {
                Text(found)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.s)
                    .glassSurface(cornerRadius: Radius.floating)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // Entre la hoja y el logo de Mapas, que Apple pide dejar a la vista. La hoja
        // mide su fracción sin la barra de estado: un 7 % menos que `coveredHeight`.
        .padding(.bottom, coveredHeight * 0.93 + Space.s)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task(id: viewModel.routeSearch) {
            guard let summary = viewModel.routeSearch?.headline else { found = nil; return }
            withAnimation(.easeOut(duration: 0.25)) { found = summary }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.4)) { found = nil }
        }
    }

    private func finishLoading() {
        guard showsLoading else { return }
        canStartGuide = true
        withAnimation(.easeInOut(duration: 0.4)) { showsLoading = false }
        // Los permisos se piden cuando ya se ve el mapa, o después de la guía.
        if !showsGuide { viewModel.onAppear() }
    }

    @ViewBuilder
    private var liveMap: some View {
        if usesOfflineMap {
            offlineMap
        } else {
            appleMap
        }
    }

    private var offlineMap: some View {
        OfflineMapView(
            destination: viewModel.selectedDestination,
            alarmRadius: viewModel.alarmRadius,
            routePath: viewModel.routePath,
            isTripActive: viewModel.isTripActive,
            vehicle: VehicleKind(viewModel.settings.travelMode),
            simulatedUser: viewModel.simulatedUserCoordinate,
            followsUser: viewModel.settings.followsUserDuringTrip,
            showsStops: viewModel.settings.showsTransitStops,
            startRegion: viewModel.mapVisibleRegion,
            recenter: recenter,
            onTap: { viewModel.handleMapTap(at: $0) },
            onRegionChange: mapMoved
        )
        .ignoresSafeArea()
        // La licencia de OpenStreetMap pide el crédito sobre el mapa.
        .overlay(alignment: .topLeading) {
            Text("© OpenStreetMap")
                .font(.caption2)
                .foregroundStyle(.primary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(.leading, 12)
                .padding(.top, 8)
        }
    }

    private func mapMoved(_ region: MKCoordinateRegion) {
        viewModel.updateVisibleRegion(region)
        if !isMapReady { isMapReady = true }
    }

    private var appleMap: some View {
        ZStack {
            MapCanvas(
                mapScope: mapScope,
                destination: viewModel.selectedDestination,
                alarmRadius: viewModel.alarmRadius,
                routePath: viewModel.routePath,
                journey: viewModel.settings.travelMode == .transit ? viewModel.selectedJourney : nil,
                search: viewModel.routeSearch,
                isTripActive: viewModel.isTripActive,
                vehicle: VehicleKind(viewModel.settings.travelMode),
                simulatedUser: viewModel.simulatedUserCoordinate,
                followsUser: viewModel.settings.followsUserDuringTrip,
                appearance: MapAppearance(settings: viewModel.settings),
                startRegion: viewModel.mapVisibleRegion,
                coveredHeight: coveredHeight,
                onTap: { viewModel.handleMapTap(at: $0) },
                onRegionChange: mapMoved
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

    /// Lo que tapa la hoja, o la tarjeta del viaje. Apple exige que su logo y el
    /// enlace "Legal" del mapa se vean: el mapa los sube hasta la parte libre.
    private var coveredHeight: CGFloat {
        guard viewModel.showSheet else { return 280 }
        let fraction = viewModel.selectedDetent == MapDashboardViewModel.compactDetent ? 0.42 : 0.74
        return UIScreen.main.bounds.height * fraction
    }

    private var mapControls: some View {
        VStack(alignment: .trailing, spacing: 12) {
            if viewModel.isOffline {
                offlineBanner
                    .zIndex(1)
            }

            // Columna única de controles, como en Apple Maps: los botones
            // nativos del mapa se enlazan a través de `mapScope`.
            VStack(spacing: 0) {
                floatingSettingsButton
                Divider().frame(width: 28)
                MapStyleMenu(settings: viewModel.settings)
            }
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
                VStack(spacing: 10) {
                    MapUserLocationButton(scope: mapScope)
                    MapPitchToggle(scope: mapScope)
                    MapCompass(scope: mapScope)
                }
                .buttonBorderShape(.circle)
            }
        }
        .padding(.top, 8)
        .padding(.trailing, 12)
        .animation(.busnapSpring, value: viewModel.isOffline)
    }

    private var floatingSettingsButton: some View {
        Button {
            viewModel.showSettings = true
        } label: {
            Image(systemName: "gearshape")
                .font(.title3.weight(.medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.primary)
                .fixedGlyph()
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.hapticLight)
        .accessibilityLabel("Configuración")
    }

    private var offlineBanner: some View {
        NoticeBanner(kind: .info, icon: "wifi.slash", title: "Sin conexión",
                     message: "La alarma sigue activa. El tiempo estimado puede no actualizarse.",
                     surface: .map)
            .frame(maxWidth: 300)
    }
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
// sheet state, search text, detents, etc. never touch it.

@MainActor
private struct MapCanvas: View {

    let mapScope: Namespace.ID
    let destination: Destination?
    let alarmRadius: CLLocationDistance
    let routePath: [RouteCoordinate]
    /// La ruta del Va y Ven elegida: cada camión se dibuja con su color.
    let journey: Journey?
    /// Lo que se revisó para sugerirla: al llegar, se enseña una vez.
    let search: RouteSearch?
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
    let onTap: (CLLocationCoordinate2D) -> Void
    let onRegionChange: (MKCoordinateRegion) -> Void

    /// Centro de Mérida, mientras no se conoce la ubicación.
    private static let merida = CLLocationCoordinate2D(latitude: 20.9674, longitude: -89.6237)

    @State private var cameraPosition: MapCameraPosition = .userLocation(
        fallback: .camera(MapCamera(centerCoordinate: merida, distance: 6_000, pitch: 55)))
    @State private var hasTilted = false
    /// Orientación de la cámara, para que el autobús apunte a la calle correcta.
    @State private var cameraHeading: CLLocationDirection = 0
    @State private var cameraPitch: Double = 0
    /// La búsqueda enseñándose sobre el mapa; `nil` casi siempre.
    @State private var reveal: RouteRevealScene?
    /// La línea del mapa espera a que se dibuje la de encima.
    @State private var hidesRoute = false
    @State private var revealTask: Task<Void, Never>?
    @State private var cameraMotion = CameraMotion()

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCartoon: Bool { appearance.style == .cartoon }

    private var accent: Color {
        if isCartoon { return .cartoonRed }
        if appearance.style.isImagery { return .dusk }
        // `MapPolyline` no sigue el tema de la ventana: se le da el color ya resuelto.
        let style: UIUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        return Color(uiColor: UIColor(Color.link).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)))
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

                if !hidesRoute { routeLines }

                if let leg = journey?.first, !isTripActive {
                    // Dónde subirte. El transbordo ya lo marca el cambio de color de la línea.
                    Annotation("", coordinate: leg.board.coordinate, anchor: .bottom) {
                        BoardingBadge(route: leg.route)
                            .accessibilityLabel("Súbete a la \(leg.route.name) aquí")
                    }
                    .annotationTitles(.hidden)
                }

                if let destination {
                    // Zona de alarma: al entrar en ella suena el despertador.
                    MapCircle(center: destination.coordinate, radius: alarmRadius)
                        .foregroundStyle(accent.opacity(isTripActive ? 0.18 : 0.10))
                        .stroke(accent, style: StrokeStyle(lineWidth: 2, dash: isTripActive ? [] : [6, 4]))

                    Marker(destination.name ?? "Destino",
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
            .onMapCameraChange(frequency: .continuous) { context in
                if cameraMotion.moved(to: context.region.center) { stopReveal() }
            }
            .onChange(of: search) { _, found in
                play(found, on: proxy)
            }
            .overlay {
                if let reveal { RouteRevealLayer(scene: reveal).ignoresSafeArea() }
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
                guard let point, followsUser else { return }
                withAnimation(.easeInOut(duration: 0.8)) {
                    cameraPosition = .camera(MapCamera(centerCoordinate: point.coordinate, distance: 1_800,
                                                       heading: 0, pitch: cameraPitch))
                }
            }
            .onChange(of: isTripActive) { _, active in
                guard active, followsUser, simulatedUser == nil else { return }
                withAnimation(.easeInOut(duration: 0.8)) {
                    cameraPosition = .userLocation(followsHeading: false, fallback: .automatic)
                }
            }
        }
    }

    @MapContentBuilder private var routeLines: some MapContent {
        if routePath.count > 1 {
            if isCartoon {
                MapPolyline(coordinates: routePath.map(\.coordinate))
                    .stroke(Color.ink, style: StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round))
            } else if appearance.style.isImagery {
                MapPolyline(coordinates: routePath.map(\.coordinate))
                    .stroke(.white, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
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
    }

    /// Cuándo se movió el mapa por última vez, sin volver a dibujar la vista.
    private final class CameraMotion {
        var last = ContinuousClock.now
        var center: CLLocationCoordinate2D?
        /// El centro mientras se enseña la búsqueda: si cambia, la capa ya no encaja.
        var fixed: CLLocationCoordinate2D?

        func moved(to center: CLLocationCoordinate2D) -> Bool {
            last = .now
            self.center = center
            return fixed.map { Geometry.distance($0, center) > 25 } ?? false
        }
    }

    /// Enseña la búsqueda una vez, cuando la cámara ya encuadró la ruta. Con
    /// "Reducir movimiento" o durante un viaje, la ruta sale completa.
    private func play(_ found: RouteSearch?, on proxy: MapProxy) {
        stopReveal()
        guard let found, !found.journeys.isEmpty, !isTripActive, !reduceMotion else { return }
        hidesRoute = true
        revealTask = Task {
            let start = ContinuousClock.now
            try? await Task.sleep(for: .milliseconds(500))
            // Hasta que el mapa esté quieto; si tarda demasiado, sin animación.
            while !Task.isCancelled, ContinuousClock.now - cameraMotion.last < .milliseconds(120) {
                guard ContinuousClock.now - start < .seconds(2) else { return stopReveal() }
                try? await Task.sleep(for: .milliseconds(40))
            }
            guard !Task.isCancelled else { return }
            guard let scene = scene(of: found, on: proxy) else { return stopReveal() }
            cameraMotion.fixed = cameraMotion.center
            reveal = scene
            try? await Task.sleep(for: .seconds(RouteReveal.complete))
            guard !Task.isCancelled else { return }
            hidesRoute = false
            try? await Task.sleep(for: .seconds(RouteReveal.duration - RouteReveal.complete))
            if !Task.isCancelled { stopReveal() }
        }
    }

    private func stopReveal() {
        revealTask?.cancel()
        revealTask = nil
        cameraMotion.fixed = nil
        if reveal != nil { reveal = nil }
        if hidesRoute { hidesRoute = false }
    }

    private func scene(of found: RouteSearch, on proxy: MapProxy) -> RouteRevealScene? {
        guard let journey else { return nil }
        func points(_ path: [RouteCoordinate]) -> [CGPoint] {
            path.compactMap { proxy.convert($0.coordinate, to: .global) }
        }
        let legs = journey.legs.map { RouteRevealScene.Line(points($0.ridePath), color: Color(routeHex: $0.route.color)) }
        guard legs.allSatisfy({ $0.length > 0 }) else { return nil }
        return RouteRevealScene(
            stops: points(found.nearby),
            others: found.journeys.filter { $0 != journey }.flatMap(\.legs)
                .map { .init(points($0.ridePath), color: Color(routeHex: $0.route.color)) },
            legs: legs,
            board: proxy.convert(journey.first.board.coordinate, to: .global).map { (journey.first.route, $0) },
            accent: accent,
            halo: isCartoon ? (.ink, 15) : appearance.style.isImagery ? (.white, 10) : nil,
            width: isCartoon ? 8 : 6, pitch: cameraPitch)
    }

    /// Tocar "Legal" abre los avisos de Apple: no debe elegir también un destino.
    private func isOnLegalLink(_ position: CGPoint) -> Bool {
        let bottom = UIScreen.main.bounds.height - coveredHeight
        return position.x < 110 && (bottom - 36...bottom).contains(position.y)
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
