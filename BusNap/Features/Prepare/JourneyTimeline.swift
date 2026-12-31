//
//  JourneyTimeline.swift
//  BusNap
//
//  Tu viaje como un horario: una línea del color de la ruta con sus íconos, lo
//  que toca hacer y, a la derecha, la hora. Al dibujarse la ruta en el mapa, los pasos se
//  encienden uno tras otro, una sola vez.
//

import SwiftUI

/// Un renglón del viaje.
nonisolated struct JourneyStep: Equatable, Identifiable {
    enum Kind: Equatable {
        case walk
        case ride(VehicleKind)
        case bus(TransitNetwork.Route)
        case alarm
        case arrive
    }

    let id: Int
    let kind: Kind
    var time: Date?
    let title: String
    var subtitle: String?
    /// La hora es la programada, no dónde viene el camión.
    var isScheduled = false
}

extension JourneyStep {
    /// Camina, toma, cambia, te despierto, bajas. A qué hora salir no se dice: el
    /// horario es el programado y no se puede asegurar.
    static func steps(for journey: Journey, leavingAt date: Date, alarm: Date?, arrival: Date?,
                      verb: String, lead: String) -> [JourneyStep] {
        let plan = journey.plan(leavingAt: date), notes = journey.notes(leavingAt: date)
        var steps = [JourneyStep(id: 0, kind: .walk, title: String(localized: "Camina"),
                                 subtitle: String(localized: "\(journey.first.walkMinutesToBoard) min a pie"))]
        for (index, leg) in journey.legs.enumerated() {
            var place = leg.board.displayName
            if index > 0, leg.walkToBoard >= 40 { place += " · " + String(localized: "\(leg.walkMinutesToBoard) min a pie") }
            // Del segundo camión no hay hora: depende de a cuál te subiste primero.
            let board = index == 0 ? plan[0].pass?.board : nil
            var note = notes[index]
            if board != nil { note = leg.times?.headway(at: plan[0].reach).map { String(localized: "Cada \($0) min") } }
            steps.append(.init(id: steps.count, kind: .bus(leg.route), time: board,
                               title: index == 0 ? String(localized: "Toma \(leg.route.called)")
                                   : String(localized: "Cambia a \(leg.route.called)"),
                               subtitle: [place, note].compactMap(\.self).joined(separator: "\n"),
                               isScheduled: board != nil))
        }
        // Con cambio de camión suena más de una vez: una sola hora confundiría.
        steps.append(.init(id: steps.count, kind: .alarm, time: journey.hasTransfer ? nil : alarm, title: verb,
                           subtitle: journey.hasTransfer ? String(localized: "\(lead) de cada bajada") : lead))
        steps.append(.init(id: steps.count, kind: .arrive, time: arrival, title: String(localized: "Bajas"),
                           subtitle: journey.learned.map { String(localized: "Unos \($0.minutes) min de viaje") }
                               ?? journey.last.alight.displayName))
        return steps
    }

    /// Si el tramo que sale de ese paso se camina: manda lo último que tomaste, así
    /// que a pie todo el camino es punteado, también después de la campana.
    static func isWalked(after index: Int, in steps: [JourneyStep]) -> Bool {
        for step in steps[...index].reversed() {
            switch step.kind {
            case .walk: return true
            case .ride, .bus: return false
            case .alarm, .arrive: continue
            }
        }
        return false
    }

    /// La forma de lo que viene, mientras se busca: al llegar los datos nada cambia de lugar.
    static let searching: [JourneyStep] = [
        .init(id: 0, kind: .walk, title: "Camina", subtitle: "4 min a pie"),
        .init(id: 1, kind: .ride(.bus), title: "Toma la R100", subtitle: "Parada de subida\nCada 15 min"),
        .init(id: 2, kind: .alarm, title: "Te despierto", subtitle: "1 parada antes"),
        .init(id: 3, kind: .arrive, title: "Bajas", subtitle: "Tu parada"),
    ]
}

struct JourneyTimeline: View {
    let steps: [JourneyStep]
    /// Cuántos pasos ya se saben; los demás son solo su hueco.
    var filled = Int.max
    /// El último paso encendido; `nil` cuando ya están todos.
    var lit: Int?

    @Environment(\.dynamicTypeSize) private var typeSize
    private static let node: CGFloat = 32

    var body: some View {
        VStack(spacing: 0) {
            ForEach(steps) { step in row(step) }
        }
        .animation(.busnapSnap, value: steps)
        .animation(.busnapSpring, value: lit)
        .animation(.easeOut(duration: 0.2), value: filled)
    }

    private func row(_ step: JourneyStep) -> some View {
        let isKnown = step.id < filled
        return row(step, isKnown: isKnown)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(step))
            .accessibilityAddTraits(.isStaticText)
            // Un hueco no se lee: lo que se busca ya lo dice el mapa.
            .accessibilityHidden(!isKnown)
    }

    private func row(_ step: JourneyStep, isKnown: Bool) -> some View {
        // Con letra muy grande la hora va arriba del título: al lado no cabe.
        let large = typeSize.isAccessibilitySize
        return HStack(spacing: Space.m) {
            node(step, isKnown: isKnown)
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    if large { time(step, alignment: .leading) }
                    Text(step.title).font(.body.weight(.semibold))
                    if let subtitle = step.subtitle {
                        Text(noted(subtitle))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Color.muted)
                            .contentTransition(.numericText())
                    }
                }
                .redacted(reason: isKnown ? [] : .placeholder)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Si algo no cabe, baja de renglón el texto, no la hora.
                if !large, isKnown { time(step, alignment: .trailing).fixedSize().transition(.opacity) }
            }
        }
        .padding(.vertical, 5)
        .frame(minHeight: 50)
        .background(alignment: .leading) {
            VStack(spacing: 0) {
                line(from: step.id - 1, isOn: isLit(step.id))
                line(from: step.id, isOn: isLit(step.id + 1))
            }
            .frame(width: Self.node)
        }
    }

    /// Que el camión ya no pase es lo que más importa del renglón: se ve antes de leerlo.
    private func noted(_ subtitle: String) -> AttributedString {
        var text = AttributedString(subtitle)
        for alert in [StopTimes.overToday, StopTimes.overByThen] {
            if let range = text.range(of: alert) { text[range].foregroundColor = .danger }
        }
        return text
    }

    private func isLit(_ index: Int) -> Bool { index < filled && lit.map { index <= $0 } ?? true }

    // MARK: Hora

    @ViewBuilder private func time(_ step: JourneyStep, alignment: HorizontalAlignment) -> some View {
        if let time = step.time {
            VStack(alignment: alignment, spacing: 0) {
                Text(time.clockTime())
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(step.kind == .alarm ? Color.wake : .primary)
                if step.isScheduled {
                    Text("horario").font(.caption2).foregroundStyle(Color.muted)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    // MARK: Línea

    /// El camino que sale del paso `index`: punteado a pie, del color de la ruta en camión.
    @ViewBuilder private func line(from index: Int, isOn: Bool) -> some View {
        if steps.indices.contains(index), index < steps.count - 1 {
            if JourneyStep.isWalked(after: index, in: steps) {
                VerticalLine().stroke(Color.muted, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 8]))
            } else {
                Rectangle()
                    .fill(Color.muted.opacity(0.4))
                    .overlay { Rectangle().fill(rideColor(at: index)).scaleEffect(y: isOn ? 1 : 0, anchor: .top) }
                    .frame(width: 8)
            }
        } else {
            Color.clear
        }
    }

    private func rideColor(at index: Int) -> Color {
        for step in steps[...index].reversed() {
            if case .bus(let route) = step.kind { return Color(routeHex: route.color) }
        }
        return .choice
    }

    private struct VerticalLine: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.midX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) }
        }
    }

    // MARK: Ícono

    private func node(_ step: JourneyStep, isKnown: Bool) -> some View {
        let look = isKnown ? look(step.kind) : (symbol: look(step.kind).symbol, fill: Color.card, ink: Color.muted)
        return Image(systemName: look.symbol)
            .font(.footnote.weight(.bold))
            .foregroundStyle(look.ink)
            .fixedGlyph()
            .frame(width: Self.node, height: Self.node)
            // Un fondo sólido debajo: la línea pasa por detrás.
            .background(look.fill, in: Circle())
            .background(Color.surface, in: Circle())
            .scaleEffect(lit == step.id ? 1.2 : 1)
    }

    private func look(_ kind: JourneyStep.Kind) -> (symbol: String, fill: Color, ink: Color) {
        switch kind {
        case .walk: ("figure.walk", .card, .primary)
        case .ride(let vehicle): (vehicle.symbol, .card, .primary)
        case .bus(let route): ("bus.fill", Color(routeHex: route.color), Color(routeHex: route.textColor))
        case .alarm: ("bell.fill", .sunrise, .night)
        case .arrive: ("flag.fill", .choice, .onChoice)
        }
    }

    private func spoken(_ step: JourneyStep) -> String {
        let time = step.time.map { ", \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
        return step.title + time + (step.subtitle.map { ", " + $0.replacing("\n", with: ", ") } ?? "")
    }
}

/// Mide lo que mide su contenido y no más: si no cabe, solo él se desliza y la
/// orilla de abajo se desvanece para que se note que hay más.
struct FittingScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var contentHeight: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var isAtEnd = false

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGSize.self) { $0.size } action: { contentHeight = $0.height }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("steps")).maxY } action: { bottom in
                    let end = bottom <= height + 4
                    if end != isAtEnd { isAtEnd = end }
                }
        }
        .coordinateSpace(.named("steps"))
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicatorsFlash(onAppear: true)
        .frame(maxHeight: contentHeight)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(hasMore ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 28)
            }
        }
        .animation(.easeOut(duration: 0.15), value: hasMore)
    }

    private var hasMore: Bool { contentHeight > height + 4 && !isAtEnd }
}
