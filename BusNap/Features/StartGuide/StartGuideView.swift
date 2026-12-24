//
//  StartGuideView.swift
//  BusNap
//
//  B6: guía rápida la primera vez. Cuatro páginas, una idea cada una, casi sin
//  texto: se aprende haciendo (elegir el modo, deslizar "ya me bajé").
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
                step(icon: "magnifyingglass", title: "Elige dónde te bajas",
                     line: "Busca la parada o toca el mapa.").tag(0)
                step(icon: "moon.zzz.fill", title: "Duerme tranquilo",
                     line: "Te despierto antes de tu parada.").tag(1)
                modeStep.tag(2)
                slideStep.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: page)

            primaryButton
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

    private func step(icon: String, title: String, line: String) -> some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 76, weight: .semibold))
                .foregroundStyle(Color.moonlight)
                .symbolEffect(.bounce, value: page)
                .frame(height: 110)
                .accessibilityHidden(true)
            Text(title)
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
            Text(line)
                .font(.title3)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
    }

    /// Página 3: se elige tocando, no leyendo.
    private var modeStep: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("¿Te duermes o te distraes?")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
            Text(answer == .distracted ? "Solo vibra." : answer == .asleep ? "Suena y vibra." : "Así elijo cómo despertarte.")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.75))
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: answer)
            HStack(spacing: 12) {
                modeChoice(.asleep, icon: "speaker.wave.2.fill", label: "Me duermo")
                modeChoice(.distracted, icon: "iphone.radiowaves.left.and.right", label: "Me distraigo")
            }
            .padding(.top, 10)
            .sensoryFeedback(.selection, trigger: answer)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private func modeChoice(_ option: StartGuide.Answer, icon: String, label: String) -> some View {
        let isChosen = answer == option
        return Button {
            answer = option
            StartGuide.choose(option, in: settings)
        } label: {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .semibold))
                Text(label)
                    .font(.headline)
            }
            .foregroundStyle(isChosen ? Color.night : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 112)
            .background(isChosen ? Color.moonlight : Color.white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.busnapSnap, value: isChosen)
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
            Text(isLast ? "Empezar" : "Siguiente")
                .font(.headline)
                .foregroundStyle(Color.night)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Color.moonlight, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.hapticLight)
        // En la prueba, "Empezar" espera a que se deslice; "Saltar" sigue arriba.
        .opacity(isLast && !triedSlide ? 0.35 : 1)
        .disabled(isLast && !triedSlide)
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
