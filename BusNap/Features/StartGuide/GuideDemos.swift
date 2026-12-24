//
//  GuideDemos.swift
//  BusNap
//
//  B6: las dos primeras páginas de la guía se aprenden haciendo, sobre una
//  copia pequeña de la app: el buscador escribe un ejemplo y se toca el
//  resultado; luego se inicia un viaje de muestra que llega a la alarma.
//

import SwiftUI

/// Lugar de ejemplo de la guía: una parada real de Mérida.
private let examplePlace = "Walmart Paseo de Montejo"

/// Marco de "pantalla de ejemplo": se distingue de los botones de la guía.
private struct DemoScreen<Content: View>: View {
    var tint: Color = .white.opacity(0.06)
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

/// Aro que late alrededor de lo que hay que tocar. Quieto con "Reducir movimiento".
private struct TapHint: ViewModifier {
    let active: Bool
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.moonlight, lineWidth: 2)
                        .opacity(reduceMotion ? 1 : (pulse ? 0.25 : 1))
                        .scaleEffect(reduceMotion ? 1 : (pulse ? 1.04 : 1))
                        .allowsHitTesting(false)
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
                        }
                }
            }
    }
}

private extension View {
    func tapHint(_ active: Bool, cornerRadius: CGFloat) -> some View {
        modifier(TapHint(active: active, cornerRadius: cornerRadius))
    }
}

private func guideTitle(_ title: String, _ line: String) -> some View {
    VStack(spacing: 10) {
        Text(title)
            .font(.largeTitle.weight(.bold))
            .multilineTextAlignment(.center)
        Text(line)
            .font(.title3)
            .foregroundStyle(.white.opacity(0.75))
            .multilineTextAlignment(.center)
            .contentTransition(.opacity)
    }
}

// MARK: - 1. Buscar

struct GuideSearchDemo: View {
    /// La página está a la vista: empieza a escribir.
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typed = ""
    @State private var chosen = false

    private let query = "Paseo de Mon"
    private var showsResult: Bool { typed == query || chosen }

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            guideTitle("Busca dónde te bajas", chosen ? "Listo, ahí te bajas." : "Toca el resultado.")
                .animation(.easeOut(duration: 0.2), value: chosen)

            DemoScreen {
                VStack(alignment: .leading, spacing: 12) {
                    searchField
                    if showsResult {
                        result
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .animation(.busnapSpring, value: showsResult)
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .sensoryFeedback(.success, trigger: chosen)
        .task(id: isActive) {
            guard isActive, typed.isEmpty, !chosen else { return }
            try? await Task.sleep(for: .milliseconds(500))
            if reduceMotion { typed = query; return }
            for character in query {
                guard !Task.isCancelled else { return }
                typed.append(character)
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.6))
            Text(chosen ? examplePlace : (typed.isEmpty ? "¿Dónde te bajas?" : typed))
                .foregroundStyle(typed.isEmpty && !chosen ? .white.opacity(0.5) : .white)
                .lineLimit(1)
            if !chosen && !typed.isEmpty && typed != query {
                // Cursor mientras "escribe".
                Capsule().fill(Color.moonlight).frame(width: 2, height: 20)
            }
            Spacer(minLength: 0)
        }
        .font(.body)
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Buscador de ejemplo: \(chosen ? examplePlace : typed)")
    }

    private var result: some View {
        Button {
            withAnimation(.busnapSpring) { chosen = true }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bus.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(TripColor.azul.color, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(examplePlace)
                        .font(.subheadline.weight(.semibold))
                    Text("Parada de camión")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 8)
                if chosen {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.safe)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 56)
            .background(Color.white.opacity(chosen ? 0.1 : 0.04),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.hapticLight)
        .tapHint(!chosen, cornerRadius: 14)
        .disabled(chosen)
        .accessibilityLabel(examplePlace)
    }
}

// MARK: - 2. Iniciar y dormir

struct GuideTripDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = false
    @State private var progress = 0.12
    @State private var ringing = false

    private let alarmMark = 0.8
    private let alarmAt = Date.now.addingTimeInterval(18 * 60)

    private var line: String {
        if ringing { return "Suena antes de tu parada, no en ella." }
        return started ? "Duerme. Yo vigilo el camino." : "Toca Iniciar viaje."
    }

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            guideTitle("Inicia y duérmete", line)
                .animation(.easeOut(duration: 0.2), value: line)

            DemoScreen(tint: ringing ? .sunrise : .white.opacity(0.06)) {
                if ringing {
                    alarm
                        .transition(.opacity)
                } else if started {
                    riding
                        .transition(.opacity)
                } else {
                    ready
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: started)
            .animation(.easeInOut(duration: 0.35), value: ringing)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .sensoryFeedback(.impact(weight: .heavy), trigger: ringing)
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(examplePlace)
                    .font(.headline)
                Text("Te aviso 5 min antes")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Button(action: start) {
                Text("Iniciar viaje")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(TripColor.azul.color, in: Capsule())
            }
            .buttonStyle(.hapticLight)
            .tapHint(true, cornerRadius: 25)
        }
    }

    private var riding: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Te despierto")
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.6))
            Text(alarmAt.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 30, weight: .semibold))
                .monospacedDigit()
            TripStripView(progress: progress, alarmMark: alarmMark)
            Text("Rumbo a \(examplePlace)")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
        }
    }

    private var alarm: some View {
        HStack(spacing: 14) {
            Image(systemName: "bell.and.waves.left.and.right.fill")
                .font(.system(size: 34, weight: .bold))
                .symbolEffect(.bounce, options: .repeat(reduceMotion ? 0 : 3), value: ringing)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Bájate en la siguiente")
                    .font(.title3.weight(.bold))
                Text("Ya casi llegas a \(examplePlace).")
                    .font(.subheadline.weight(.medium))
            }
        }
        .foregroundStyle(Color.night)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private func start() {
        started = true
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            // El camión avanza hasta la campana: ahí suena, antes de la bandera.
            withAnimation(reduceMotion ? nil : .linear(duration: 2.6)) { progress = alarmMark }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 800 : 2800))
            ringing = true
        }
    }
}
