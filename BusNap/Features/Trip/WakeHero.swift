//
//  WakeHero.swift
//  BusNap
//
//  Alarma y llegada en una sola pieza, para que una se convierta en la otra
//  (A2, `Design/animaciones/A2-amanecer-llegaste.mp4`): la campana que te
//  despertó sube y se vuelve la palomita de "Llegaste". Todo dura 0.6 s;
//  con "Reducir movimiento" es un fundido de 0.3 s.
//

import SwiftUI

struct WakeHero: View {
    let viewModel: MapDashboardViewModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = ArrivalStage()
    @State private var choreography: Task<Void, Never>?

    private var arrival: Arrival? { viewModel.arrival }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            medal
            textSlot
                .padding(.top, 26)
            if let milestone = arrival?.milestone {
                // B10/B14: el hito se dice una vez, con la opción de compartirlo.
                VStack(spacing: 12) {
                    Text(CalmMinutes.milestoneLine(milestone))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    CalmShareButton(milestone: milestone)
                }
                .padding(.top, 18)
                .opacity(stage.detailIn ? 1 : 0)
                .offset(y: stage.detailIn || reduceMotion ? 0 : 8)
            }
            if stage.medalUp, let arrival, arrival.asksFeedback {
                FeedbackBand(arrival: arrival) { viewModel.answerArrival($0) }
                    .padding(.top, 30)
                    .opacity(stage.questionIn ? 1 : 0)
                    .offset(y: stage.questionIn || reduceMotion ? 0 : 24)
            }
            Spacer(minLength: 40)
            bottomSlot
        }
        .frame(maxHeight: .infinity)
        .onAppear {
            if arrival != nil { stage = .finished }
        }
        .onChange(of: arrival != nil) { _, arrived in
            if arrived { play() } else { stage = ArrivalStage() }
        }
        .onDisappear { choreography?.cancel() }
        // B3: éxito al llegar; nada mientras suena la alarma.
        .sensoryFeedback(trigger: arrival != nil) { _, arrived in arrived ? .success : nil }
    }

    // MARK: - Campana → palomita

    private var medal: some View {
        let size: CGFloat = stage.medalUp ? 88 : 104
        return ZStack {
            Circle()
                .fill(stage.medalGreen ? Color.safe : Color.night.opacity(0.1))
                .frame(width: size, height: size)
            Image(systemName: "bell.and.waves.left.and.right.fill")
                .font(.system(size: 44, weight: .semibold))
                .modifier(RingingBellEffect())
                .scaleEffect(stage.bellGone && !reduceMotion ? 0.5 : 1)
                .opacity(stage.bellGone ? 0 : 1)
            CheckShape()
                .trim(from: 0, to: stage.checkDrawn ? 1 : 0)
                .stroke(Color.night, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                .frame(width: 88, height: 88)
        }
        .frame(width: 104, height: size)
        .keyframeAnimator(initialValue: 1.0, trigger: stage.popped) { content, scale in
            content.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.08, duration: 0.1)
            CubicKeyframe(1.0, duration: 0.1)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Textos

    /// Los dos textos ocupan el mismo lugar: uno se va mientras llega el otro,
    /// sin que el resto de la pantalla salte.
    private var textSlot: some View {
        ZStack(alignment: .top) {
            alarmText
                .opacity(stage.oldTitleGone ? 0 : 1)
                .offset(y: stage.oldTitleGone && !reduceMotion ? -10 : 0)
                .accessibilityHidden(stage.oldTitleGone)
            if let arrival {
                arrivalText(arrival)
                    .opacity(stage.titleIn ? 1 : 0)
                    .offset(y: stage.titleIn || reduceMotion ? 0 : 14)
            }
        }
    }

    private var alarmText: some View {
        VStack(spacing: 0) {
            Text(viewModel.missedStop == nil ? viewModel.wakeTitle : "Bájate en la siguiente")
                .font(.system(size: 44, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)

            Text(viewModel.missedStop.map { "Te pasaste de \($0.name ?? "tu parada")" }
                 ?? viewModel.ringingTransfer?.from.alight.displayName
                 ?? arrival?.placeName ?? viewModel.selectedDestination?.name ?? "tu parada")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.top, 10)

            if let transfer = viewModel.ringingTransfer {
                // La distancia sería a tu destino, no a esta parada: mejor qué hacer al bajarte.
                Text(transfer.instruction)
                    .font(.body)
                    .foregroundStyle(Color.night.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            } else if arrival == nil, let distance = viewModel.distanceToStop {
                Text("A \(viewModel.settings.formattedDistance(distance)) de tu parada")
                    .font(.body)
                    .foregroundStyle(Color.night.opacity(0.8))
                    .padding(.top, 4)
            }
        }
    }

    private func arrivalText(_ arrival: Arrival) -> some View {
        VStack(spacing: 10) {
            Text("Llegaste a \(arrival.placeName)")
                .font(.system(size: 34, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            if let traveled = Self.traveledLine(minutes: arrival.minutesTraveled) {
                Text(traveled)
                    .font(.body)
                    .foregroundStyle(Color.night.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .opacity(stage.detailIn ? 1 : 0)
                    .offset(y: stage.detailIn || reduceMotion ? 0 : 8)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Un dato real del viaje, no un elogio. Menos de un minuto no dice nada.
    static func traveledLine(minutes: Int) -> String? {
        guard minutes >= 1 else { return nil }
        let hours = minutes / 60, rest = minutes % 60
        let span = switch (hours, rest) {
        case (0, _): "\(minutes) min"
        case (_, 0): "\(hours) h"
        default: "\(hours) h \(rest) min"
        }
        return "Viajaste \(span) sin vigilar tu parada."
    }

    // MARK: - Abajo: deslizar → Listo

    private var bottomSlot: some View {
        ZStack {
            SlideToStop(title: "Desliza: ya me bajé") {
                if viewModel.missedStop != nil {
                    viewModel.dismissMissedStop()
                } else {
                    viewModel.completeArrival()
                }
            }
                .opacity(stage.sliderGone ? 0 : 1)
                .offset(y: stage.sliderGone && !reduceMotion ? 30 : 0)
                .allowsHitTesting(!stage.sliderGone)
                .accessibilityHidden(stage.sliderGone)
            if let arrival {
                // Con un hito no se cierra sola: da tiempo de leerlo o compartirlo.
                DoneButton(seconds: arrival.feedback == nil ? 6 : 4,
                           restartToken: arrival.feedback,
                           autoCloses: arrival.milestone == nil) { viewModel.finishArrival() }
                    .opacity(stage.doneIn ? 1 : 0)
                    .offset(y: stage.doneIn || reduceMotion ? 0 : 16)
            }
        }
    }

    // MARK: - Coreografía

    /// Tiempos de A2: el deslizador se va (0–0.25 s), la campana sube y se
    /// vuelve verde (0–0.3 s), la palomita se dibuja (0.18–0.4 s) y late
    /// (0.32 s); "Llegaste…" (0.22–0.45 s), el dato (0.3–0.5 s), la pregunta
    /// (0.32–0.6 s) y "Listo" (0.38–0.6 s). El cielo se aclara en `TripView`.
    private func play() {
        choreography?.cancel()
        if reduceMotion {
            choreography = Choreography.play([
                .init(at: 0, .easeInOut(duration: 0.3)) { stage = .finished }
            ])
            return
        }
        choreography = Choreography.play([
            .init(at: 0, .easeInOut(duration: 0.3)) {
                stage.sliderGone = true
                stage.medalUp = true
            },
            .init(at: Choreography.frame, .easeOut(duration: 0.15)) {
                stage.bellGone = true
                stage.oldTitleGone = true
            },
            .init(at: 0.05, .easeInOut(duration: 0.2)) { stage.medalGreen = true },
            .init(at: 0.18, .easeOut(duration: 0.22)) { stage.checkDrawn = true },
            .init(at: 0.22, .easeOut(duration: 0.23)) { stage.titleIn = true },
            .init(at: 0.30, .easeOut(duration: 0.2)) { stage.detailIn = true },
            .init(at: 0.32, .easeOut(duration: 0.28)) {
                stage.questionIn = true
                stage.popped = true
            },
            .init(at: 0.38, .easeOut(duration: 0.22)) { stage.doneIn = true },
        ])
    }
}

/// Cada parte de la llegada, encendida en su momento.
private struct ArrivalStage {
    var sliderGone = false
    var medalUp = false
    var bellGone = false
    var medalGreen = false
    var checkDrawn = false
    var popped = false
    var oldTitleGone = false
    var titleIn = false
    var detailIn = false
    var questionIn = false
    var doneIn = false

    static let finished = ArrivalStage(sliderGone: true, medalUp: true, bellGone: true, medalGreen: true,
                                       checkDrawn: true, popped: false, oldTitleGone: true, titleIn: true,
                                       detailIn: true, questionIn: true, doneIn: true)
}

// MARK: - ¿Te desperté a tiempo?

/// Tres respuestas en una sola banda de 56 pt, al alcance del pulgar. Al
/// responder, la app dice en el mismo lugar qué cambió para la próxima vez.
private struct FeedbackBand: View {
    let arrival: Arrival
    let answer: (WakeFeedback) -> Void

    var body: some View {
        VStack(spacing: 14) {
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

            // Lugar fijo para la respuesta: que aparezca no mueve nada.
            Text(reply ?? " ")
                .font(.subheadline)
                .foregroundStyle(Color.night.opacity(0.8))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(minHeight: 40, alignment: .top)
                .opacity(reply == nil ? 0 : 1)
                .animation(.easeOut(duration: 0.2), value: reply)
                .accessibilityHidden(reply == nil)
        }
    }

    private var reply: String? {
        guard let feedback = arrival.feedback, let learned = arrival.learnedLeadTimeMinutes else { return nil }
        return ArrivalFeedbackPolicy.reply(to: feedback, placeName: arrival.placeName,
                                           from: arrival.leadTimeMinutes, to: learned)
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
        .buttonStyle(.plain)
        .disabled(arrival.feedback != nil)
        .opacity(arrival.feedback == nil || isChosen ? 1 : 0.4)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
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
