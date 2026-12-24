//
//  FavoriteSetupRow.swift
//  BusNap
//
//  B9: "Tus viajes de siempre", 1 de 3. Progreso real (lo ya guardado), el
//  siguiente paso a un toque y una salida igual de fácil. Al completar, se va.
//

import SwiftUI

struct FavoriteSetupRow: View {
    let slots: [MapDashboardViewModel.FavoriteSlot]
    let completed: Bool
    let choose: (MapDashboardViewModel.FavoriteSlot) -> Void
    let finish: () -> Void

    private var saved: Int { slots.filter { $0.favorite != nil }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ring
                Text(completed ? "Listo: tus viajes de siempre, a un toque" : "Tus viajes de siempre")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
                if !completed {
                    Button(action: finish) {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Ocultar")
                }
            }
            if !completed {
                HStack(spacing: 8) {
                    ForEach(slots) { slot in chip(slot) }
                }
                .padding(.trailing, 12)
            }
        }
        .padding(.leading, 12)
        .padding(.top, completed ? 12 : 4)
        .padding(.bottom, 12)
        .themeCard(cornerRadius: 18)
        .sensoryFeedback(.success, trigger: completed) { _, done in done }
        .task(id: completed) {
            guard completed else { return }
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.busnapSpring) { finish() }
        }
        .animation(.busnapSpring, value: saved)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: completed ? 1 : Double(saved) / 3)
                .stroke(completed ? Color.green : Color.accentColor,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if completed {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.green)
            } else {
                Text("\(saved)/3")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityElement()
        .accessibilityLabel(completed ? "Completo" : "\(saved) de 3 guardados")
    }

    @ViewBuilder
    private func chip(_ slot: MapDashboardViewModel.FavoriteSlot) -> some View {
        let isSaved = slot.favorite != nil
        let label = HStack(spacing: 5) {
            Image(systemName: isSaved ? "checkmark" : "plus")
                .font(.caption.weight(.bold))
            Text(slot.label)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)

        if isSaved {
            label
                .foregroundStyle(.secondary)
                .background(Color.secondary.opacity(0.12), in: Capsule())
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(slot.label), guardado")
        } else {
            Button { choose(slot) } label: {
                label
                    .foregroundStyle(Color.accentColor)
                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.6),
                                                    style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                    .contentShape(Capsule())
            }
            .buttonStyle(.hapticLight)
            .accessibilityLabel("Guardar \(slot.label)")
        }
    }
}
