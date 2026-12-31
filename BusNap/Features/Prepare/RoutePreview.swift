//
//  RoutePreview.swift
//  BusNap
//
//  Tu viaje de un vistazo: por dónde caminas, dónde te subes y dónde te bajas.
//  Chico no se mueve; un toque lo agranda y entonces se explora.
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
    /// Dónde suena: una campana por bajada.
    let wakePoints: [RouteCoordinate]
    let alarmRadius: CLLocationDistance
    let vehicle: VehicleKind
    let usesOfflineMap: Bool
    /// Lo que se está buscando, dicho sobre el mapa; `nil` cuando ya hay ruta.
    var status: String?
    /// Llena la hoja y se puede mover y acercar.
    @Binding var isExpanded: Bool
    /// La ruta empieza a dibujarse: lo demás puede seguirle el paso.
    var onReveal: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: MapCameraPosition = .automatic
    /// La búsqueda dibujándose sobre el mapa; `nil` casi siempre.
    @State private var reveal: RouteRevealScene?
    /// Las líneas del mapa esperan a que se dibujen las de encima.
    @State private var hidesRoute = false
    @State private var camera = CameraMotion()
    @State private var size = CGSize.zero
    /// Cada aumento vuelve a encuadrar el viaje en el mapa incluido.
    @State private var recenter = 0
    /// La ruta que se va mientras entra la nueva, y cuánto lleva el cambio.
    @State private var outgoing: Drawn?
    @State private var blend = 1.0
    private static let change = 0.35
    /// La nueva entra antes de que se vaya la anterior: a medio camino nada se oscurece.
    private var entering: Double { min(blend / 0.6, 1) }
    private var leaving: Double { min((1 - blend) / 0.6, 1) }

    /// Lo que cambia al elegir otra ruta u otro aviso.
    private struct Drawn: Equatable {
        let journey: Journey?
        let bells: [RouteCoordinate]
    }
    private var drawn: Drawn { Drawn(journey: journey, bells: wakePoints) }
    /// Todo el viaje es caminando: el camino entero va punteado.
    private var isOnFoot: Bool { vehicle == .walker }

    /// Cuándo se movió el mapa por última vez, sin volver a dibujar la vista.
    private final class CameraMotion {
        var last = ContinuousClock.now
    }

    var body: some View {
        Group {
            if usesOfflineMap { offline } else { apple }
        }
        // Abajo a la derecha no tapa la bandera ni el logo de Apple.
        .overlay(alignment: .bottomTrailing) {
            if let status {
                Text(status)
                    .font(.subheadline.weight(.semibold))
                    .contentTransition(.opacity)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, 6)
                    .background(Color.surface, in: Capsule())
                    .padding(Space.m)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .topTrailing) { sizeButton }
        .overlay(alignment: .bottomTrailing) { if showsRecenter { recenterButton } }
        .animation(.easeOut(duration: 0.2), value: status)
        .animation(.easeOut(duration: 0.2), value: showsRecenter)
        // Lo que se estaba dibujando encima ya no coincide con el mapa.
        .onChange(of: isExpanded) { reveal = nil; hidesRoute = false }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mapa de tu viaje")
    }

    // MARK: - Agrandar

    private func toggle() {
        withAnimation(reduceMotion ? nil : .busnapSpring) { isExpanded.toggle() }
    }

    private var sizeButton: some View {
        control(isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", action: toggle)
            .accessibilityLabel(isExpanded ? "Reducir mapa" : "Agrandar mapa")
    }

    /// Solo si lo moviste. El mapa incluido no avisa: ahí está siempre.
    private var showsRecenter: Bool { isExpanded && status == nil && (usesOfflineMap || position.positionedByUser) }

    private var recenterButton: some View {
        control("scope") {
            recenter += 1
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { frame() }
        }
        .accessibilityLabel("Ver todo el viaje")
        .transition(.opacity)
    }

    private func control(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedGlyph()
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.hapticLight)
        .glassSurface(cornerRadius: 22)
        .padding(Space.s)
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
        // Chico, sin gestos; el logo y el enlace "Legal" de Apple siguen ahí.
        Map(position: $position, interactionModes: isExpanded ? [.pan, .zoom] : []) {
            MapNight(scheme: colorScheme)
            UserAnnotation()
            if hidesRoute || status != nil {
                // La capa de encima las está dibujando, o todavía no se sabe cuál es.
            } else if let journey {
                // Con identidad propia: la que se va es la misma que estaba, no una copia que parpadea.
                ForEach(shownRoutes(journey), id: \.id) { shown in
                    route(shown, opacity: opacity(of: shown))
                }
            } else if routePath.count > 1 {
                MapPolyline(coordinates: routePath.map(\.coordinate))
                    .stroke(isOnFoot ? Color.mapWalk(colorScheme) : .mapAccent(colorScheme),
                            style: isOnFoot ? .walk : StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            ForEach(shownBells, id: \.self) { point in
                Annotation("", coordinate: point.coordinate) { bell.opacity(opacity(of: point)) }
                    .annotationTitles(.hidden)
            }
            if let destination {
                Annotation("", coordinate: destination.coordinate) { flag }
                    .annotationTitles(.hidden)
            }
        }
        .onTapGesture { point in
            // Tocar "Legal" abre los avisos de Apple, no agranda el mapa.
            guard !isExpanded, !(point.x < 150 && point.y > size.height - 36) else { return }
            toggle()
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .onChange(of: routePath, initial: true) { old, new in
            // Entre una ruta y otra el mapa se desliza; la primera vez ya aparece en su sitio.
            let slides = !reduceMotion && old != new && old.count > 1 && new.count > 1
            withAnimation(slides ? .easeInOut(duration: Self.change + 0.1) : nil) { frame() }
        }
        .onChange(of: drawn) { old, new in
            let fades = !reduceMotion && old.journey != nil && new.journey != nil && reveal == nil && !hidesRoute
            outgoing = fades ? old : nil
            blend = fades ? 0 : 1
        }
        .task(id: drawn) { await crossfade() }
        .onChange(of: destination) { frame() }
        // Los pasos llegan después y le quitan alto: la ruta se vuelve a ver entera.
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0; frame() }
        .task(id: size) {
            // MapKit encuadra con el tamaño que tenía: al terminar de crecer se acomoda.
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 50 : 380))
            guard !Task.isCancelled, !position.positionedByUser, reveal == nil else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { frame(settling: true) }
        }
    }

    /// Ancho de la línea con su borde.
    private static let edge: CGFloat = 8

    @MapContentBuilder
    private func route(_ journey: Journey, opacity: Double) -> some MapContent {
        ForEach(walks(of: journey), id: \.self) { walk in
            MapPolyline(coordinates: walk.map(\.coordinate))
                .stroke(Color.mapWalk(colorScheme).opacity(opacity), style: .walk)
        }
        ForEach(journey.legs) { leg in
            MapPolyline(coordinates: leg.ridePath.map(\.coordinate))
                .stroke(Color.mapEdge(colorScheme).opacity(opacity),
                        style: StrokeStyle(lineWidth: Self.edge, lineCap: .round, lineJoin: .round))
        }
        ForEach(journey.legs) { leg in
            MapPolyline(coordinates: leg.ridePath.map(\.coordinate))
                .stroke(Color(routeHex: leg.route.color).opacity(opacity),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
        Annotation("", coordinate: journey.first.board.coordinate, anchor: .bottom) {
            BoardingBadge(route: journey.first.route).fixedGlyph().opacity(opacity)
        }
        .annotationTitles(.hidden)
    }

    private func walks(of journey: Journey) -> [[RouteCoordinate]] {
        (search?.walks[journey.id] ?? []).filter { !$0.isEmpty }
    }

    private func shownRoutes(_ journey: Journey) -> [Journey] {
        guard let old = outgoing?.journey, old.id != journey.id else { return [journey] }
        return [old, journey]
    }

    private func opacity(of shown: Journey) -> Double {
        guard let old = outgoing?.journey, let journey, old.id != journey.id else { return 1 }
        return shown.id == old.id ? leaving : entering
    }

    private var shownBells: [RouteCoordinate] {
        (outgoing?.bells ?? []).filter { !wakePoints.contains($0) } + wakePoints
    }

    /// La que está en las dos rutas se queda quieta.
    private func opacity(of bell: RouteCoordinate) -> Double {
        guard let outgoing else { return 1 }
        if !wakePoints.contains(bell) { return leaving }
        return outgoing.bells.contains(bell) ? 1 : entering
    }

    /// Las líneas del mapa no se animan solas: se les va cambiando la opacidad.
    private func crossfade() async {
        guard outgoing != nil else { return }
        var elapsed = 0.0, last = ContinuousClock.now
        while !Task.isCancelled, blend < 1 {
            try? await Task.sleep(for: .milliseconds(16))
            let now = ContinuousClock.now
            // Si el teléfono se atora un instante, el fundido sigue donde iba en vez de saltar.
            elapsed += min((now - last) / .seconds(1), 0.034)
            last = now
            let t = min(elapsed / Self.change, 1)
            blend = t * t * (3 - 2 * t)
        }
        if !Task.isCancelled { outgoing = nil }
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
        onReveal()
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
            accent: .mapAccent(colorScheme), halo: (.mapEdge(colorScheme), Self.edge), width: 5, pitch: 0)
    }

    private var flag: some View { pin("flag.fill", ink: .onChoice, fill: .choice) }
    private var bell: some View { pin("bell.fill", ink: .night, fill: .sunrise, size: 24) }

    private func pin(_ symbol: String, ink: Color, fill: Color, size: CGFloat = 30) -> some View {
        Image(systemName: symbol)
            .font(size < 30 ? .caption2.weight(.bold) : .footnote.weight(.bold))
            .foregroundStyle(ink)
            .fixedGlyph()
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
    }

    /// `settling`: el mismo encuadre otra vez; si no cambia nada, MapKit lo ignora.
    private func frame(settling: Bool = false) {
        let walked = journey.map { walks(of: $0).flatMap(\.self) } ?? []
        let points = routePath.count > 1 ? (routePath + walked).map(\.coordinate) : destination.map { [$0.coordinate] } ?? []
        guard !points.isEmpty else { return }
        let rect = points.reduce(MKMapRect.null) {
            $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 1, height: 1)))
        }
        guard size.width > 0, size.height > 0 else { return }
        // Según el tamaño del mapa: si cambia, el encuadre también, y la ruta sigue entera.
        let air = air
        let scale = max(rect.width / max(size.width - air.left - air.right, 1),
                        rect.height / max(size.height - air.top - air.bottom, 1),
                        6_000 / size.width) * (settling ? 1.001 : 1)
        position = .rect(MKMapRect(x: rect.midX - (size.width + air.left - air.right) / 2 * scale,
                                   y: rect.midY - (size.height + air.top - air.bottom) / 2 * scale,
                                   width: size.width * scale, height: size.height * scale))
    }

    /// Más aire arriba (en el incluido, el marcador es más alto), por el número de la ruta sobre su parada; a la derecha, por el botón.
    private var air: UIEdgeInsets {
        isExpanded ? UIEdgeInsets(top: 64, left: 32, bottom: 40, right: 32)
                   : UIEdgeInsets(top: usesOfflineMap ? 52 : 32, left: 24, bottom: 16, right: 56)
    }

    private var offline: some View {
        OfflineMapView(destination: destination, alarmRadius: alarmRadius, routePath: routePath, walks: journey.map(walks) ?? [], journey: journey,
                       isTripActive: false, vehicle: vehicle, simulatedUser: nil, followsUser: false,
                       showsStops: false, startRegion: nil, recenter: recenter, onTap: { _ in if !isExpanded { toggle() } }, onRegionChange: { _ in },
                       preview: .init(size: size, padding: air))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .overlay(alignment: .bottomLeading) { OfflineMapCredit().padding(Space.s) }
    }
}
