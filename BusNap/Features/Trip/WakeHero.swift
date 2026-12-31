//
//  WakeHero.swift
//  BusNap
//
//  Alarma y llegada en una sola pantalla, para que una se convierta en la otra
//  (A5, `Design/animaciones/A5-llega-la-alarma.mp4`). Al sonar, el punto del
//  arco se vuelve el sol y tu autobús rueda de amanecer; al deslizar, la campana
//  se vuelve la palomita de "Llegaste" y el autobús frena en la parada.
//
//  El deslizador responde desde el primer instante, aunque siga la animación.
//  Con "Reducir movimiento" todo son fundidos de 0.3 s.
//

import SwiftUI
import UIKit

struct WakeHero: View {
    let viewModel: MapDashboardViewModel
    /// Dónde estaba el punto ámbar del arco; `nil` si no se venía de un viaje.
    var dot: CGPoint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var alarmTitleSize: CGFloat = 44

    /// La pantalla del viaje, mientras la luz la borra.
    @State private var night: UIView?
    /// Reloj del amanecer, en segundos. Al final ya es de día en toda la pantalla.
    @State private var clock = Dawn.duration
    @State private var wake = WakeStage.shown
    @State private var stage = ArrivalStage()
    @State private var choreography: Task<Void, Never>?

    private static let medalSize = Dawn.sunRadius * 2
    private static let medalTop: CGFloat = 12

    private var arrival: Arrival? { viewModel.arrival }
    private var isMissed: Bool { viewModel.missedStop != nil }
    /// "Te pasaste" no enseña un autobús llegando a la parada. Con letra muy
    /// grande, el texto necesita ese lugar.
    private var showsStreet: Bool { !isMissed && !typeSize.isAccessibilitySize }

    /// En una pantalla corta (iPhone mini), el boleto con hito o con letra grande
    /// empujaría "Listo" fuera: ahí, como en un teléfono chico, se dice con texto.
    static func fitsTicket(height: CGFloat, typeSize: DynamicTypeSize, hasMilestone: Bool) -> Bool {
        height >= 750 || (height >= 700 && typeSize <= .xLarge && !hasMilestone)
    }

    var body: some View {
        GeometryReader { proxy in
            let slot = CGPoint(x: proxy.safeAreaInsets.leading + proxy.size.width / 2,
                               y: proxy.safeAreaInsets.top + Self.medalTop + Dawn.sunRadius)
            let start = dot ?? slot
            ZStack {
                scenery(from: start, to: slot)
                content(from: start, to: slot, printsTicket: showsStreet && Self.fitsTicket(
                    height: proxy.size.height, typeSize: typeSize, hasMilestone: arrival?.milestone != nil))
            }
        }
        .onAppear(perform: appear)
        .onChange(of: arrival != nil) { _, arrived in
            if arrived { arrive() } else { settle() }
        }
        .onDisappear { choreography?.cancel() }
        // B3: éxito al llegar; nada mientras suena la alarma.
        .sensoryFeedback(trigger: arrival != nil) { _, arrived in arrived ? .success : nil }
    }

    // MARK: - Cielo y calle

    private func scenery(from dot: CGPoint, to slot: CGPoint) -> some View {
        ZStack {
            if let night {
                NightShot(shot: night)
                if !reduceMotion { SunGlow(time: clock, dot: dot, slot: slot) }
            }
            ZStack {
                DawnSky(daylight: arrival != nil)
                if showsStreet {
                    DawnStreet(isArriving: arrival != nil, isStill: reduceMotion, enters: !wake.streetUp) {
                        showSheet(after: 0.45)
                    }
                    .offset(y: (wake.streetUp ? 0 : 260) - (stage.streetRaised ? 23 : 0))
                }
            }
            .clipShape(Daylight(time: clock, dot: dot, slot: slot))
            .opacity(wake.skyIn ? 1 : 0)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // MARK: - Texto y controles

    /// En un teléfono chico no cabe el boleto: la llegada dice lo mismo con texto.
    private func content(from dot: CGPoint, to slot: CGPoint, printsTicket: Bool) -> some View {
        VStack(spacing: 0) {
            if isMissed { Spacer(minLength: 0) }
            VStack(spacing: 0) {
                medal
                    .modifier(SunRise(time: clock, dot: dot, slot: slot))
                    .padding(.top, Self.medalTop)
                textSlot(printsTicket: printsTicket)
                    .padding(.top, Space.l)
            }
            .padding(.horizontal, Space.l)
            Spacer(minLength: 16)
            bottomSlot(printsTicket: printsTicket)
        }
    }

    private var medal: some View {
        ZStack {
            Circle()
                .fill(stage.logoIn ? Color.brand : stage.medalGreen ? Color.safe : wake.sunIsCream ? Color.moonCream : Color.sunrise)
            RingingBell(isStill: reduceMotion)
                .scaleEffect(wake.bellIn ? (stage.bellGone && !reduceMotion ? 0.5 : 1) : 0.01)
                .opacity(stage.bellGone || !wake.bellIn ? 0 : 1)
            CheckShape()
                .trim(from: 0, to: stage.checkDrawn ? 1 : 0)
                .stroke(Color.night, style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
                .opacity(stage.logoIn ? 0 : 1)
            // La palomita se vuelve el logo: quien te cuidó firma la llegada.
            Image(.busNapFront)
                .resizable()
                .frame(width: Self.medalSize * 0.76, height: Self.medalSize * 0.76)
                .scaleEffect(stage.logoIn || reduceMotion ? 1 : 0.8)
                .opacity(stage.logoIn ? 1 : 0)
        }
        .frame(width: Self.medalSize, height: Self.medalSize)
        .keyframeAnimator(initialValue: 1.0, trigger: stage.popped) { content, scale in
            content.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.08, duration: 0.1)
            CubicKeyframe(1.0, duration: 0.1)
        }
        .accessibilityHidden(true)
    }

    /// Los dos textos ocupan el mismo lugar: uno se va mientras llega el otro,
    /// sin que el resto de la pantalla salte.
    private func textSlot(printsTicket: Bool) -> some View {
        ZStack(alignment: .top) {
            alarmText
                .opacity(stage.oldTitleGone ? 0 : 1)
                .offset(y: stage.oldTitleGone && !reduceMotion ? -10 : 0)
                .accessibilityHidden(stage.oldTitleGone)
            if let arrival {
                arrivalText(arrival, printsTicket: printsTicket)
                    .opacity(stage.titleIn ? 1 : 0)
                    .offset(y: stage.titleIn || reduceMotion ? 0 : 14)
            }
        }
    }

    /// Por paradas se sabe cuántas faltan. Por minutos no: "bájate en la
    /// siguiente" solo es cierto cuando ya te pasaste.
    private var alarmTitle: String {
        if isMissed { return String(localized: "Bájate en la siguiente") }
        if viewModel.wakesOnRoute { return viewModel.wakeTitle }
        return viewModel.isOnFoot ? String(localized: "Ya casi llegas") : String(localized: "Despierta,\nya casi llegas")
    }

    private var alarmText: some View {
        VStack(spacing: 0) {
            Text(alarmTitle)
                .font(.system(size: alarmTitleSize, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .accessibilityLabel(alarmTitle.replacing("\n", with: " "))
                .modifier(Rise(isShown: wake.titleIn, distance: 14))

            Text(viewModel.missedStop.map { String(localized: "Te pasaste de \($0.name ?? String(localized: "tu parada"))") }
                 ?? viewModel.ringingTransfer?.from.alight.displayName
                 ?? arrival?.placeName ?? viewModel.selectedDestination?.name ?? String(localized: "tu parada"))
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.top, Space.s)
                .modifier(Rise(isShown: wake.placeIn, distance: 14))

            if let transfer = viewModel.ringingTransfer {
                // Cambio de camión: qué hacer al bajarte.
                Text(transfer.instruction)
                    .font(.body)
                    .foregroundStyle(Color.night.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.top, Space.xs)
                    .modifier(Rise(isShown: wake.placeIn, distance: 14))
            }
        }
    }

    private func arrivalText(_ arrival: Arrival, printsTicket: Bool) -> some View {
        VStack(spacing: Space.s) {
            Text("Llegaste a \(arrival.placeName)")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            // El boleto ya dice cuánto viajaste.
            if !printsTicket || arrival.ticket == nil, let traveled = Self.traveledLine(minutes: arrival.minutesTraveled) {
                Text(traveled)
                    .font(.body)
                    .foregroundStyle(Color.night.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .modifier(Rise(isShown: stage.detailIn, distance: 8))
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Un dato real del viaje, no un elogio. Menos de un minuto no dice nada.
    static func traveledLine(minutes: Int) -> String? {
        guard minutes >= 1 else { return nil }
        return String(localized: "Viajaste \(CalmMinutes.duration(minutes)) tranquilo.")
    }

    // MARK: - Abajo: deslizar → hoja con "Listo"

    private func bottomSlot(printsTicket: Bool) -> some View {
        ZStack(alignment: .bottom) {
            if !stage.sheetIn {
                slider
            }
            if stage.sheetIn, let arrival {
                ArrivalSheet(arrival: arrival, ticket: printsTicket ? arrival.ticket : nil,
                             print: { viewModel.playTicketPrint() },
                             answer: { viewModel.answerArrival($0) },
                             finish: { viewModel.finishArrival() })
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var slider: some View {
        SlideToStop(title: viewModel.isOnFoot ? String(localized: "Entendido") : String(localized: "Ya desperté")) {
            if isMissed {
                viewModel.dismissMissedStop()
            } else {
                viewModel.completeArrival()
            }
        }
        // "Te pasaste" necesita la perilla otra vez al inicio.
        .id(isMissed)
        .modifier(Rise(isShown: wake.sliderIn, distance: 30))
        .opacity(stage.sliderGone ? 0 : 1)
        .offset(y: stage.sliderGone && !reduceMotion ? 30 : 0)
        // Mientras aparece ya se puede deslizar: apagarla no espera.
        .allowsHitTesting(!stage.sliderGone)
        .accessibilityHidden(stage.sliderGone)
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    // MARK: - Coreografía

    private func appear() {
        if arrival != nil {
            stage = .finished
            return
        }
        guard dot != nil, !isMissed, let shot = NightShot.take() else { return }
        night = shot
        wake = WakeStage()
        if reduceMotion {
            wake = .shown
            wake.skyIn = false
            choreography = Choreography.play([
                .init(at: Choreography.frame, .easeInOut(duration: 0.3)) { wake.skyIn = true },
                .init(at: 0.4, .linear(duration: 0)) { night = nil },
            ])
            return
        }
        clock = 0
        choreography = Choreography.play([
            .init(at: Choreography.frame, .linear(duration: Dawn.duration)) { clock = Dawn.duration },
            .init(at: 0.02, .easeOut(duration: 0.2)) { wake.sunIsCream = true },
            .init(at: 0.20, .easeOut(duration: 0.95)) { wake.streetUp = true },
            .init(at: 0.52, .easeOut(duration: 0.15)) { wake.sliderIn = true },
            .init(at: 0.55, .spring(duration: 0.45, bounce: 0.35)) { wake.bellIn = true },
            .init(at: 0.62, .easeOut(duration: 0.32)) { wake.titleIn = true },
            .init(at: 0.78, .easeOut(duration: 0.32)) { wake.placeIn = true },
            .init(at: 1.05, .linear(duration: 0)) { night = nil },
        ])
    }

    /// Tiempos desde que se suelta el deslizador. El autobús frena por su
    /// cuenta y avisa al detenerse; entonces sube la hoja.
    private func arrive() {
        choreography?.cancel()
        // Si se deslizó antes de terminar el amanecer, se completa de una vez.
        withAnimation(.easeOut(duration: 0.2)) {
            clock = Dawn.duration
            wake = .shown
        }
        night = nil
        if reduceMotion || voiceOver || !showsStreet { showSheet(after: 0.3) }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.3)) {
                let hasSheet = stage.sheetIn
                stage = .finished
                stage.sheetIn = hasSheet
            }
            return
        }
        choreography = Choreography.play([
            .init(at: 0, .easeInOut(duration: 0.25)) { stage.sliderGone = true },
            .init(at: Choreography.frame, .easeOut(duration: 0.15)) {
                stage.bellGone = true
                stage.oldTitleGone = true
            },
            .init(at: 0.05, .easeInOut(duration: 0.25)) { stage.medalGreen = true },
            .init(at: 0.10, .easeInOut(duration: 1.8)) { stage.streetRaised = true },
            .init(at: 0.18, .easeOut(duration: 0.24)) { stage.checkDrawn = true },
            .init(at: 0.22, .easeOut(duration: 0.25)) { stage.titleIn = true },
            .init(at: 0.30, .easeOut(duration: 0.25)) { stage.detailIn = true },
            .init(at: 0.32, .linear(duration: 0)) { stage.popped = true },
            .init(at: 1.40, .easeInOut(duration: 0.3)) { stage.logoIn = true },
        ])
    }

    private func showSheet(after seconds: Double) {
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard arrival != nil else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.3 : 0.45)) { stage.sheetIn = true }
        }
    }

    /// La llegada terminó, o la alarma volvió a sonar por "Te pasaste".
    private func settle() {
        choreography?.cancel()
        stage = ArrivalStage()
        wake = .shown
        clock = Dawn.duration
        night = nil
    }
}

/// Cada parte de la alarma, encendida en su momento.
private struct WakeStage {
    var skyIn = true
    var sunIsCream = false
    var streetUp = false
    var sliderIn = false
    var bellIn = false
    var titleIn = false
    var placeIn = false

    static let shown = WakeStage(sunIsCream: true, streetUp: true, sliderIn: true,
                                 bellIn: true, titleIn: true, placeIn: true)
}

/// Cada parte de la llegada, encendida en su momento.
private struct ArrivalStage {
    var sliderGone = false
    var bellGone = false
    var medalGreen = false
    var checkDrawn = false
    var logoIn = false
    var popped = false
    var oldTitleGone = false
    var titleIn = false
    var detailIn = false
    var streetRaised = false
    var sheetIn = false

    static let finished = ArrivalStage(sliderGone: true, bellGone: true, medalGreen: true, checkDrawn: true, logoIn: true,
                                       oldTitleGone: true, titleIn: true, detailIn: true, streetRaised: true,
                                       sheetIn: true)
}

/// Aparece subiendo un poco. Con "Reducir movimiento" solo aparece.
private struct Rise: ViewModifier {
    let isShown: Bool
    let distance: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown || reduceMotion ? 0 : distance)
    }
}

// MARK: - Cielo

/// Amanecer: despierta sin alarmar. Al llegar, el cielo se aclara a día desde
/// abajo (0.6 s). Texto azul noche encima en los dos (≥ 8.9:1).
private struct DawnSky: View {
    let daylight: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.sunrise, Color.sunriseDeep],
                           startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: [.init(color: .sunrise, location: 0),
                                   .init(color: .sunrise, location: 0.12),
                                   .init(color: .morning, location: 0.4),
                                   .init(color: .day, location: 0.72),
                                   .init(color: .day, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(daylight ? 1 : 0)
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.3 : 0.6), value: daylight)
    }
}

// MARK: - Campana

/// Suena a compás de un segundo, como el tono "Clásica": se sacude, suelta una
/// onda y descansa.
private struct RingingBell: View {
    let isStill: Bool

    private struct Beat {
        var angle = 0.0
        var wave = 0.0
    }

    var body: some View {
        if isStill {
            bell
        } else {
            Color.clear
                .keyframeAnimator(initialValue: Beat(), repeating: true) { content, beat in
                    content
                        .overlay {
                            Circle()
                                .stroke(Color.moonCream, lineWidth: 2.5)
                                .scaleEffect(1 + beat.wave)
                                .opacity(0.5 * pow(1 - beat.wave, 1.6))
                        }
                        .overlay { bell.rotationEffect(.degrees(beat.angle), anchor: .top) }
                } keyframes: { _ in
                    KeyframeTrack(\.angle) {
                        CubicKeyframe(9, duration: 0.07)
                        CubicKeyframe(-12, duration: 0.09)
                        CubicKeyframe(12, duration: 0.09)
                        CubicKeyframe(-11, duration: 0.09)
                        CubicKeyframe(8, duration: 0.09)
                        CubicKeyframe(-4, duration: 0.09)
                        CubicKeyframe(0, duration: 0.09)
                        LinearKeyframe(0, duration: 0.39)
                    }
                    KeyframeTrack(\.wave) {
                        LinearKeyframe(1, duration: 1)
                    }
                }
        }
    }

    private var bell: some View {
        Image(systemName: "bell.fill")
            .font(.system(size: 34, weight: .semibold))
            .foregroundStyle(Color.night)
    }
}

// MARK: - Hoja de llegada

/// Sube cuando el autobús ya se detuvo e imprime tu boleto; debajo, la pregunta y "Listo".
private struct ArrivalSheet: View {
    let arrival: Arrival
    let ticket: TripTicket?
    let print: () -> Void
    let answer: (WakeFeedback) -> Void
    let finish: () -> Void

    var body: some View {
        VStack(spacing: -TicketPrinter.slotDepth) {
            if let ticket {
                TicketPrinter(ticket: ticket, onPrint: print)
                    .padding(.horizontal, Space.m)
                    .zIndex(1)
            }
            sheet
        }
    }

    private var sheet: some View {
        VStack(spacing: 18) {
            if ticket == nil, let milestone = arrival.milestone {
                // B10: sin boleto a la vista, el hito se dice aquí.
                Text(CalmMinutes.milestoneLine(milestone))
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            if arrival.asksFeedback {
                FeedbackBand(arrival: arrival, answer: answer)
            }
            // Con un hito no se cierra sola: da tiempo de leerlo.
            DoneButton(seconds: arrival.feedback == nil ? (ticket == nil ? 6 : 8) : 4,
                       restartToken: arrival.feedback,
                       autoCloses: arrival.milestone == nil, action: finish)
        }
        .padding(.horizontal, Space.l)
        .padding(.top, ticket == nil ? 24 : TicketPrinter.slotDepth + 20)
        .padding(.bottom, Space.s)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: Radius.floating, topTrailingRadius: Radius.floating, style: .continuous)
                .fill(Color.paper)
                .shadow(color: Color.sunriseDeep.opacity(0.25), radius: 20)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: - ¿Te desperté a tiempo?

/// Tres respuestas en una sola banda de 56 pt, al alcance del pulgar. Al
/// responder, la app dice en el mismo lugar qué cambió para la próxima vez.
private struct FeedbackBand: View {
    let arrival: Arrival
    let answer: (WakeFeedback) -> Void

    var body: some View {
        VStack(spacing: Space.m) {
            Text("¿Te desperté a tiempo?")
                .font(.headline)

            HStack(spacing: 4) {
                ForEach(WakeFeedback.allCases) { option in
                    choice(option)
                }
            }
            .padding(4)
            .background(Color.night.opacity(0.08), in: Capsule())
            .sensoryFeedback(.selection, trigger: arrival.feedback)
            .animation(.busnapSnap, value: arrival.feedback)

            // Primero, para qué sirve contestar; después, qué cambió. En el mismo lugar.
            Text(reply ?? String(localized: "Así ajusto tu próxima alarma."))
                .font(.subheadline)
                .foregroundStyle(Color.night.opacity(0.8))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(minHeight: 40, alignment: .top)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: reply)
        }
    }

    private var reply: String? {
        guard let feedback = arrival.feedback, let learned = arrival.learnedLeadTimeMinutes else { return nil }
        return ArrivalFeedbackPolicy.reply(to: feedback, from: arrival.leadTimeMinutes, to: learned)
    }

    private func choice(_ option: WakeFeedback) -> some View {
        let isChosen = arrival.feedback == option
        return Button {
            answer(option)
        } label: {
            Text(option.label)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .foregroundStyle(isChosen ? Color.white : Color.night)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background {
                    if isChosen { Capsule().fill(Color.night) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(FeedbackChoiceStyle())
        .disabled(arrival.feedback != nil)
        .opacity(arrival.feedback == nil || isChosen ? 1 : 0.4)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Al responder, la banda se desactiva. `.plain` atenúa todo botón desactivado y
/// la respuesta elegida quedaba gris; aquí conserva su color, que es la confirmación.
private struct FeedbackChoiceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Listo

/// "Listo" que se vacía mientras cuenta: la llegada se cierra sola y el
/// tiempo se ve donde está la acción. Con VoiceOver no se cierra sola.
///
/// El relleno sale del reloj (falta / total), no de una animación: así no lo
/// alcanza la transacción con la que aparece el botón.
private struct DoneButton: View {
    let seconds: Double
    let restartToken: WakeFeedback?
    var autoCloses = true
    let action: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var deadline: Date?
    @State private var timer: Task<Void, Never>?

    var body: some View {
        Button(action: action) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: deadline == nil)) { context in
                label(remaining: remaining(at: context.date))
            }
        }
        .buttonStyle(.plain)
        .onAppear(perform: start)
        .onChange(of: restartToken) { start() }
        .onDisappear { timer?.cancel() }
        .accessibilityHint(voiceOver || !autoCloses ? "" : "Se cierra sola en unos segundos")
    }

    private func label(remaining: CGFloat) -> some View {
        Text("Listo")
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Color.night
                        Color.moonlight.opacity(0.28)
                            .frame(width: proxy.size.width * remaining)
                    }
                }
            }
            .clipShape(Capsule())
            .contentShape(Capsule())
    }

    private func remaining(at date: Date) -> CGFloat {
        guard let deadline else { return 0 }
        return CGFloat(min(1, max(0, deadline.timeIntervalSince(date) / seconds)))
    }

    private func start() {
        timer?.cancel()
        guard !voiceOver, autoCloses else {
            deadline = nil
            return
        }
        deadline = Date.now.addingTimeInterval(seconds)
        timer = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            action()
        }
    }
}

// MARK: - Palomita

struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.28, y: rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.width * 0.44, y: rect.height * 0.67))
        path.addLine(to: CGPoint(x: rect.width * 0.73, y: rect.height * 0.36))
        return path
    }
}
