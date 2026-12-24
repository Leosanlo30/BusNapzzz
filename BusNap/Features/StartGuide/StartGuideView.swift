//
//  StartGuideView.swift
//  BusNap
//
//  B6: guía rápida la primera vez. Cuatro páginas, una idea cada una, casi sin
//  texto: se aprende haciendo (buscar, iniciar, elegir el modo, deslizar).
//

import SwiftUI

/// Reglas de la guía, separadas de la vista para probarlas.
enum StartGuide {
    enum Answer { case asleep, distracted }

    static func shouldShow(_ settings: AppSettings) -> Bool {
        !settings.hasSeenStartGuide
    }

    static func finish(_ settings: AppSettings) {
        settings.hasSeenStartGuide = true
    }

    /// "¿Te duermes o te distraes?" elige el modo de alarma (B16).
    static func choose(_ answer: Answer, in settings: AppSettings) {
        settings.alarmMode = answer == .asleep ? .normal : .silent
    }
}

struct StartGuideView: View {
    let settings: AppSettings
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = Self.firstPage
    @State private var answer: StartGuide.Answer?
    @State private var triedSlide = false
    /// Pasos ya hechos: solo entonces aparece "Siguiente". Un botón por pantalla.
    @State private var completed: Set<Int> = []

    private let pageCount = 4

    /// En depuración, `-guidePage 2` abre la guía en esa página (capturas).
    private static var firstPage: Int {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "guidePage")
        #else
        return 0
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            TabView(selection: $page) {
                GuideSearchDemo(isActive: page == 0) { complete(0) }.tag(0)
                GuideTripDemo { complete(1) }.tag(1)
                modeStep.tag(2)
                slideStep.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: page)

            // El alto queda reservado: al aparecer, nada de lo de arriba salta.
            ZStack {
                if completed.contains(page) {
                    primaryButton
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(height: 58)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .background(background)
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Partes

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Color.moonlight : Color.white.opacity(0.25))
                        .frame(width: index == page ? 18 : 6, height: 6)
                }
            }
            .animation(.busnapSnap, value: page)
            .accessibilityElement()
            .accessibilityLabel("Paso \(page + 1) de \(pageCount)")

            Spacer()

            Button("Saltar", action: finish)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    /// Página 3: se elige tocando, no leyendo.
    private var modeStep: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("¿Te duermes o te distraes?")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Así elijo cómo despertarte.")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.75))
            VStack(spacing: 0) {
                modeChoice(.asleep, label: "Me duermo", detail: "Suena y vibra")
                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 1)
                    .opacity(answer == nil ? 1 : 0)
                modeChoice(.distracted, label: "Me distraigo", detail: "Solo vibra")
            }
            .background(Color.guidePanel)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.top, 10)
            .sensoryFeedback(.selection, trigger: answer)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    /// Cada opción enseña su alarma: el sonido como onda, la vibración como pulsos.
    private func modeChoice(_ option: StartGuide.Answer, label: String, detail: String) -> some View {
        let isChosen = answer == option
        return Button {
            answer = option
            StartGuide.choose(option, in: settings)
            complete(2)
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.title3.weight(.semibold))
                    Text(detail)
                        .font(.subheadline)
                        .opacity(0.75)
                }
                Spacer(minLength: 8)
                AlarmPattern(sounds: option == .asleep)
            }
            .foregroundStyle(isChosen ? Color.night : .white)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(minHeight: 88)
            .background(isChosen ? Color.moonCream : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.busnapSnap, value: isChosen)
        .accessibilityLabel(label)
        .accessibilityValue(detail)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// Página 4: la prueba. Deslizar es lo mismo que al llegar de verdad.
    private var slideStep: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                Circle()
                    .fill(triedSlide ? Color.safe : Color.white.opacity(0.08))
                    .frame(width: 110, height: 110)
                Image(systemName: triedSlide ? "checkmark" : "bell.and.waves.left.and.right.fill")
                    .font(.system(size: triedSlide ? 48 : 44, weight: .bold))
                    .foregroundStyle(triedSlide ? Color.night : Color.sunrise)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityHidden(true)
            Text(triedSlide ? "Así se siente llegar" : "Al llegar, desliza")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
            Text(triedSlide ? "Ya sabes todo." : "Pruébalo aquí.")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            if !triedSlide {
                SlideToStop(title: "Desliza: ya me bajé") {
                    withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .busnapSpring) { triedSlide = true }
                    complete(3)
                }
                // Sobre la noche, el riel necesita un borde para verse.
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                .padding(.bottom, 8)
                .transition(.opacity)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .sensoryFeedback(.success, trigger: triedSlide)
    }

    private var primaryButton: some View {
        let isLast = page == pageCount - 1
        return Button {
            if isLast { finish() } else { page += 1 }
        } label: {
            HStack {
                Text(isLast ? "Empezar" : "Siguiente")
                Spacer()
                Image(systemName: "arrow.right")
                    .accessibilityHidden(true)
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.night)
            .padding(.horizontal, 20)
            .frame(height: 58)
            .background(Color.moonCream, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.hapticLight)
        .accessibilityLabel(isLast ? "Empezar" : "Siguiente")
    }

    private func complete(_ step: Int) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .busnapSpring) { _ = completed.insert(step) }
    }

    private var background: some View {
        LinearGradient(colors: [Color.night, Color(red: 0.03, green: 0.06, blue: 0.16)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    private func finish() {
        StartGuide.finish(settings)
        done()
    }
}

/// Dibujo de la alarma: barras de sonido o pulsos iguales de vibración.
private struct AlarmPattern: View {
    let sounds: Bool
    private var heights: [CGFloat] { sounds ? [10, 22, 36, 18, 30, 12] : [8, 8, 0, 8, 8, 0] }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, height in
                Capsule().frame(width: 5, height: height)
            }
        }
        .frame(height: 36)
        .accessibilityHidden(true)
    }
}

extension Color {
    /// Crema de la luna del ícono: el botón que avanza.
    static let moonCream = Color(red: 0.992, green: 0.965, blue: 0.878)
    /// Panel sólido sobre la noche, sin transparencias.
    static let guidePanel = Color(red: 0.094, green: 0.137, blue: 0.298)
}
