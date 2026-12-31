//
//  TripView.swift
//  BusNap
//

import SwiftUI

/// Pantalla del viaje y de la alarma.
///
/// El mapa vivo no existe mientras se muestra: el fondo es una imagen fija
/// (`TripBackdrop`) y solo cambian el arco, el texto y la posición del autobús.
struct TripView: View {
    let viewModel: MapDashboardViewModel
    @Binding var showsLiveMap: Bool
    var showsRecenter = false
    var recenter: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// "Cae la noche" (A1): cada parte del viaje entra en su momento.
    @State private var entrance = TripEntrance()
    /// Háptica de inicio: solo cuando el viaje empieza, no al reabrir con la alarma sonando.
    @State private var startHaptic = false
    @State private var choreography: Task<Void, Never>?
    @State private var appearedAt = Date.now
    /// Lo último que se vio del arco: al sonar, la app ya borró la distancia.
    @State private var gaugeFrame: CGRect?
    @State private var alarmMark = 0.5
    /// Lo último que se vio fue la barra de tramos, no el arco.
    @State private var showedBar = false
    /// Los primeros segundos del viaje: la única ventana para la háptica del GPS.
    private var isJustStarted: Bool { Date.now.timeIntervalSince(appearedAt) < 30 }

    /// Crece con el tamaño de letra del sistema; el arco pone el límite.
    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 96
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Alarma sonando o llegada en pantalla.
    private var hasArrived: Bool { viewModel.showsWakeScreen }

    var body: some View {
        screen
        // Siempre de noche, también con el iPhone en claro.
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.start, trigger: startHaptic)
        // B3: un toque leve cuando el GPS te encuentra al empezar. Después,
        // silencio hasta la alarma.
        .sensoryFeedback(trigger: viewModel.trackingStatus) { old, new in
            old == .searching && new == .following && isJustStarted ? .selection : nil
        }
        .onAppear {
            if hasArrived { entrance = .shown } else { playEntrance() }
        }
        .onDisappear { choreography?.cancel() }
    }

    /// Al sonar, el cambio lo hace el amanecer, no una transición de SwiftUI. Si
    /// fue para cambiar de camión, al deslizar se desvanece y sigue el viaje.
    private var screen: some View {
        ZStack {
            if hasArrived {
                WakeHero(viewModel: viewModel, dot: alarmDot)
                    .foregroundStyle(Color.night)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    .zIndex(1)
            } else {
                trip.transition(.identity)
            }
        }
    }

    private var trip: some View {
        VStack(spacing: 0) {
            topBar
            banners
            if !(typeSize.isAccessibilitySize && !showsLiveMap) { Spacer(minLength: 0) }
            if showsLiveMap {
                liveMapCard
            } else {
                tripHero
                    .animation(.busnapSpring, value: viewModel.distanceToStop)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
        .foregroundStyle(.white)
        .onChange(of: viewModel.alarmProgressMark, initial: true) { _, mark in
            alarmMark = mark
        }
        .onChange(of: viewModel.tripStage != nil, initial: true) { _, hasBar in
            // Al sonar se borra el tramo, pero el sol sale de donde estaba el punto.
            if !viewModel.showsWakeScreen { showedBar = hasBar }
        }
    }

    /// Dónde se ve el punto que marca la alarma; con el mapa vivo o con letra muy
    /// grande no hay arco: la orilla de la tarjeta o de la cifra. De ahí sale el
    /// sol. `nil` si nunca se vio el viaje.
    private var alarmDot: CGPoint? {
        guard let gaugeFrame else { return nil }
        if !showsLiveMap, showedBar { return TripStageBar.alarmPoint(in: gaugeFrame) }
        guard !showsLiveMap, !typeSize.isAccessibilitySize else { return CGPoint(x: gaugeFrame.midX, y: gaugeFrame.minY) }
        return ArcGauge<EmptyView>.markPosition(alarmMark, in: gaugeFrame)
    }

    /// Tiempos de A1 (`Design/animaciones/A1-cae-la-noche.mp4`): se dibuja el
    /// arco (0.25–0.8 s) y entran la distancia, la frase y la tira (0.45–0.8 s).
    /// La luna del video no pasó a la app: tapaba el autobús del mapa. El mapa se vuelve noche en
    /// `RootView`. Con "Reducir movimiento", un fundido de 0.3 s.
    private func playEntrance() {
        guard !entrance.started else { return }
        entrance.started = true
        startHaptic.toggle()
        if reduceMotion {
            choreography = Choreography.play([
                .init(at: 0, .easeInOut(duration: 0.3)) { entrance = .shown }
            ])
            return
        }
        choreography = Choreography.play([
            .init(at: 0.25, .easeOut(duration: 0.2)) { entrance.trackShown = true },
            .init(at: 0.30, .easeOut(duration: 0.5)) { entrance.arcDrawn = true },
            .init(at: 0.45, .easeOut(duration: 0.3)) { entrance.figureIn = true },
            .init(at: 0.50, .easeOut(duration: 0.3)) { entrance.headlineIn = true },
            .init(at: 0.55, .easeOut(duration: 0.25)) { entrance.stripIn = true },
            .init(at: 0.58, .easeOut(duration: 0.22)) { entrance.detailIn = true },
        ])
    }

    /// Mueve al lugar final solo si hay animación; con "Reducir movimiento", nada se desplaza.
    private func rise(_ shown: Bool, _ distance: CGFloat) -> CGFloat {
        shown || reduceMotion ? 0 : distance
    }

    // MARK: - Barra superior

    private var topBar: some View {
        HStack {
            Button {
                withAnimation(.busnapSpring) { showsLiveMap.toggle() }
            } label: {
                Image(systemName: showsLiveMap ? "moon.zzz.fill" : "map.fill")
                    .font(.body.weight(.medium))
                    .fixedGlyph()
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .nightGlass(in: .circle, interactive: true)
            .accessibilityLabel(showsLiveMap ? "Volver al descanso" : "Ver mapa en vivo")

            Spacer()

            TripStatusCapsule(status: viewModel.trackingStatus)
                .nightGlass(in: .capsule)
                .animation(.busnapSpring, value: viewModel.trackingStatus)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var banners: some View {
        if viewModel.notificationPermission == .denied {
            ErrorBanner(message: String(localized: "Activa las notificaciones para ver el aviso."),
                        needsSettings: true, style: .warning, surface: .trip)
                .padding(.top, 12)
        }
        if let place = viewModel.quickStartNotice {
            // B5: se inició con un toque; por si fue sin querer.
            UndoToast(title: String(localized: "Viaje a \(place) iniciado"), window: 5) {
                viewModel.undoQuickStart()
            }
            .padding(.top, 12)
            .task {
                try? await Task.sleep(for: .seconds(5))
                viewModel.dismissQuickStartNotice()
            }
        }
        if viewModel.isOffline {
            NoticeBanner(kind: .info, icon: "wifi.slash", title: String(localized: "Sin conexión"),
                         message: String(localized: "La alarma funciona igual."),
                         surface: .trip)
                .padding(.top, 12)
        }
    }

    // MARK: - Arco y frase

    @ViewBuilder private var tripHero: some View {
        if typeSize.isAccessibilitySize {
            // Letra muy grande: sin arco, que encimaría la cifra, y los botones siempre a la vista.
            VStack(spacing: Space.m) {
                ScrollView(.vertical, showsIndicators: false) {
                    tripSummary.padding(.top, Space.xl)
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.bottom)
                tripActions
            }
        } else {
            VStack(spacing: Space.m) {
                tripSummary
                tripActions
            }
        }
    }

    /// Cada minuto: mientras esperas, lo que falta para tu camión cambia.
    private var tripSummary: some View {
        TimelineView(.everyMinute) { now in summary(at: now.date) }
    }

    private func summary(at date: Date) -> some View {
        let step = viewModel.tripInstruction(at: date)
        let stage = viewModel.tripStage(at: date)
        return VStack(spacing: 0) {
            // Con ruta del Va y Ven, la barra de tramos; sin ella, el arco.
            if stage != nil {
                distance(at: date).accessibilityElement(children: .combine)
            } else {
                Group {
                    if typeSize.isAccessibilitySize {
                        distance(at: date)
                    } else {
                        ArcGauge(progress: viewModel.tripProgress,
                                 mark: viewModel.alarmProgressMark,
                                 reveal: entrance.arcDrawn ? 1 : 0,
                                 trackOpacity: entrance.trackShown ? 1 : 0) { distance(at: date) }
                    }
                }
                .accessibilityElement(children: .combine)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gaugeFrame = $0 }
            }

            VStack(spacing: Space.s) {
                Text(headline(step?.title))
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                    .opacity(entrance.headlineIn ? 1 : 0)
                    .offset(y: rise(entrance.headlineIn, 12))
                Text(detail(step?.detail))
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.85))
                    .contentTransition(.opacity)
                    .opacity(entrance.detailIn ? 1 : 0)
                    .offset(y: rise(entrance.detailIn, 8))
            }
            .multilineTextAlignment(.center)
            .animation(.busnapSnap, value: step?.title)
            .padding(.top, Space.m)

            if viewModel.learning.isRecording, !viewModel.isGPSLost {
                Label(stage == nil ? "Aprendiendo tu ruta" : "Aprendiendo tus paradas", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.learned)
                    .padding(.top, Space.m)
                    .opacity(entrance.detailIn ? 1 : 0)
            }

            if let stage {
                TripStageBar(stage: stage, changesBus: viewModel.changesBus || stage.kind == .getOff,
                             reveal: entrance.arcDrawn ? 1 : 0)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gaugeFrame = $0 }
                    .padding(.top, Space.xl)
            }

            // Sin GPS estas horas ya no valen: el detalle dice cuándo suena el respaldo.
            if !viewModel.isGPSLost {
                TripFacts(viewModel: viewModel)
                    .padding(.top, Space.xl)
                    .opacity(entrance.stripIn ? 1 : 0)
                    .offset(y: rise(entrance.stripIn, 20))
            }
        }
    }

    /// Lo que falta: en paradas si se sabe con certeza; si no, en distancia.
    private func distance(at date: Date) -> some View {
        let figure = figure(at: date)
        return VStack(spacing: -2) {
            Text(figure.value)
                .font(.system(size: min(figureSize, 120), weight: .bold).width(.condensed))
                .foregroundStyle(viewModel.metersToWake == nil ? .white : Color.sunrise)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(figure.unit)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
        .opacity(entrance.figureIn ? 1 : 0)
        .scaleEffect(entrance.figureIn || reduceMotion ? 1 : 0.92)
    }

    private var tripActions: some View {
        finishButton
            .opacity(entrance.stripIn ? 1 : 0)
            .offset(y: rise(entrance.stripIn, 20))
    }

    private var liveMapCard: some View {
        VStack(spacing: Space.m) {
            if showsRecenter {
                recenterButton
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity)
            }
            VStack(spacing: Space.m) {
                TimelineView(.everyMinute) { now in
                    let figure = figure(at: now.date)
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text(figure.value)
                            .font(.largeTitle.weight(.bold).width(.condensed))
                            .monospacedDigit()
                        Text(figure.unit)
                            .font(.headline)
                    }
                }
                .accessibilityElement(children: .combine)
                TripFacts(viewModel: viewModel)
            }
            .frame(maxWidth: .infinity)
            .padding(Space.l)
            .nightGlass(in: .rect(cornerRadius: Radius.floating))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gaugeFrame = $0 }
            finishButton
        }
        .animation(.easeOut(duration: 0.2), value: showsRecenter)
    }

    /// Solo mientras exploras; junto al pulgar, sobre la tarjeta.
    private var recenterButton: some View {
        Button(action: recenter) {
            Image(systemName: "location.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.choice)
                .fixedGlyph()
                .frame(width: 52, height: 52)
                .contentShape(Circle())
        }
        .nightGlass(in: .circle, interactive: true)
        .accessibilityLabel("Centrar mapa")
    }

    private var finishButton: some View {
        Button {
            viewModel.endTripWithUndo()
        } label: {
            Text("Terminar viaje")
                .font(.headline)
                .foregroundStyle(Color.danger)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .contentShape(Capsule())
        }
        .nightGlass(in: .capsule, interactive: true)
        .accessibilityHint("Apaga la alarma. Podrás deshacerlo unos segundos.")
    }

    // MARK: - Textos

    private var destinationName: String {
        viewModel.selectedDestination?.name ?? String(localized: "tu parada")
    }

    /// Lo que haces ahora ("4" y "min a pie"), "4" y "paradas para bajar", o "2.4" y "km".
    private func figure(at date: Date) -> (value: String, unit: String) {
        if let figure = viewModel.tripFigure(at: date) { return figure }
        if viewModel.isStopCountExact, let count = viewModel.stopsAhead?.count, count > 0 {
            let changes = viewModel.currentLegIndex.map { $0 + 1 < viewModel.selectedJourney?.legs.count ?? 0 } ?? false
            return ("\(count)", MapDashboardViewModel.stopsUnit(count, changes: changes))
        }
        guard let distance = viewModel.distanceToStop ?? viewModel.routeDistance else { return ("···", String(localized: "ubicando")) }
        let parts = viewModel.settings.formattedDistance(distance).split(whereSeparator: \.isWhitespace)
        let unit = parts.dropFirst().joined(separator: " ")
        return (parts.first.map(String.init) ?? "",
                viewModel.isOnFoot ? String(localized: "\(unit) para llegar") : String(localized: "\(unit) a tu parada"))
    }

    /// Con ruta del Va y Ven, el paso que toca; sin ella, que todo va bien.
    private func headline(_ step: String?) -> String {
        if viewModel.isGPSLost { return String(localized: "Perdí el GPS") }
        if viewModel.metersToWake != nil {
            return viewModel.isOnFoot ? String(localized: "Ya casi te aviso") : String(localized: "Ya casi te despierto")
        }
        if let step, viewModel.tripStep != .ride || !viewModel.isApproachingStop { return step }
        return TripStep.calmTitle(onFoot: viewModel.isOnFoot, isApproaching: viewModel.isApproachingStop)
    }

    private func detail(_ step: String?) -> String {
        if viewModel.isGPSLost {
            return TripEngine.gpsLostMessage(backupAt: viewModel.safetyNetDate)
        }
        return step ?? (viewModel.isOnFoot ? String(localized: "Llegas a \(destinationName)") : String(localized: "Bajas en \(destinationName)"))
    }
}

// MARK: - Las dos horas

/// A qué hora te despierto y a qué hora llegas. El sol es solo para la alarma.
private struct TripFacts: View {
    let viewModel: MapDashboardViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.m)) : AnyLayout(HStackLayout(spacing: Space.l))
        layout {
            fact(viewModel.wakeVerb, viewModel.estimatedAlarm.map(time) ?? viewModel.alarmLeadShort,
                 icon: "bell.fill", tint: .sunrise)
            if let arrival = viewModel.estimatedArrival {
                fact(String(localized: "Llegas"), time(arrival), icon: "flag.fill", tint: .white)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func fact(_ title: String, _ value: String, icon: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Arc Gauge

/// Medio círculo que se llena al acercarse. `mark` señala dónde suena la alarma.
struct ArcGauge<Content: View>: View {
    let progress: Double
    let mark: Double?
    /// 0 → 1 dibuja el arco desde la izquierda (entrada "Cae la noche").
    var reveal: Double = 1
    var trackOpacity: Double = 1
    @ViewBuilder var content: Content

    private let width: CGFloat = 300

    /// Centro del punto ámbar, con `frame` como el marco de todo el arco.
    static func markPosition(_ mark: Double, in frame: CGRect) -> CGPoint {
        let radius: CGFloat = 150
        return CGPoint(x: frame.midX - radius * cos(.pi * mark), y: frame.minY + radius - radius * sin(.pi * mark))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                Circle().trim(from: 0.5, to: 1)
                    .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .opacity(trackOpacity)
                Circle().trim(from: 0.5, to: 0.5 + 0.5 * min(max(progress, 0.01), 1) * reveal)
                    .stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .opacity(min(1, reveal * 4))
                if let mark {
                    Circle()
                        .fill(Color.sunrise)
                        .frame(width: 16, height: 16)
                        .offset(x: -width / 2)
                        .rotationEffect(.degrees(180 * mark))
                        .opacity(reveal)
                }
            }
            .frame(width: width, height: width)
            .frame(height: width / 2, alignment: .top)

            content.frame(width: width - 70)
        }
        .frame(height: width / 2 + 8, alignment: .top)
    }
}

// MARK: - Slide To Stop

/// Deslizar evita apagar la alarma medio dormido. Se arrastra desde cualquier
/// parte del riel, con el mismo recorrido, y avisa cuando ya se puede soltar. Con VoiceOver es un botón normal.
struct SlideToStop: View {
    var title = String(localized: "Ya desperté")
    let action: () -> Void

    @State private var offset: CGFloat = 0
    @State private var isDone = false
    private let knob: CGFloat = 64

    var body: some View {
        GeometryReader { proxy in
            let travel = proxy.size.width - knob - 14
            let isArmed = offset > travel * 0.75
            ZStack(alignment: .leading) {
                Text(title)
                    .font(.title3.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    // Nunca debajo de la perilla.
                    .padding(.leading, knob + 14)
                    .padding(.trailing, Space.xl)
                    .opacity(1 - offset / max(travel, 1) * 1.5)

                Image(systemName: isArmed ? "checkmark" : "chevron.right.2")
                    .font(.title2.weight(.bold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Color.night)
                    .fixedGlyph()
                    .frame(width: knob, height: knob)
                    .background(Color.moonCream, in: Circle())
                    .animation(.easeOut(duration: 0.15), value: isArmed)
                    .offset(x: offset)
                    .padding(7)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Capsule())
            .gesture(
                DragGesture()
                    .onChanged { offset = min(max(0, $0.translation.width), travel) }
                    .onEnded { _ in
                        if isArmed {
                            isDone = true
                            action()
                        } else {
                            withAnimation(.busnapSnap) { offset = 0 }
                        }
                    }
            )
            // Quien lo toca como botón ve la perilla avanzar y volver: se desliza.
            .onTapGesture { nudge() }
            .sensoryFeedback(trigger: isArmed) { _, armed in armed ? .impact(weight: .medium) : nil }
        }
        .frame(height: knob + 14)
        .background(Color.night.opacity(0.92), in: Capsule())
        .foregroundStyle(.white)
        .sensoryFeedback(.success, trigger: isDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Detener alarma: ya desperté")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }

    private func nudge() {
        guard offset == 0 else { return }
        withAnimation(.busnapSnap) { offset = 56 }
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard offset == 56 else { return }
            withAnimation(.busnapSnap) { offset = 0 }
        }
    }
}

// MARK: - Entrada

/// Cada parte del viaje, encendida en su momento (A1).
private struct TripEntrance {
    var started = false
    var trackShown = false
    var arcDrawn = false
    var figureIn = false
    var headlineIn = false
    var detailIn = false
    var stripIn = false

    static let shown = TripEntrance(started: true, trackShown: true, arcDrawn: true,
                                    figureIn: true, headlineIn: true, detailIn: true, stripIn: true)
}
