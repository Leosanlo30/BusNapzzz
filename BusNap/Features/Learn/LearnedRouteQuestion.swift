//
//  LearnedRouteQuestion.swift
//  BusNap
//
//  Al terminar el viaje: "Ya me sé tu ruta" la primera vez, y "Encontré N
//  paradas" cuando ya las conoce. Cerrar la hoja también vale: nada se pierde.
//

import SwiftUI

struct LearnedRouteQuestion: View {
    let question: RouteLearning.Question
    @Bindable var viewModel: MapDashboardViewModel

    @State private var name = ""
    @State private var color = LearnedColor.verde
    /// Con el teclado arriba, el mapa se encoge para que se vea lo que escribes.
    @State private var isTyping = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var learning: RouteLearning { viewModel.learning }

    var body: some View {
        switch question {
        case .name(let id): if let route = learning.route(id) { naming(route) }
        case .stops(let id): if let route = learning.route(id) { stops(route) }
        }
    }

    private func naming(_ route: LearnedRoute) -> some View {
        page(route, showsStops: false) {
            heading(String(localized: "Ya me sé tu ruta"), isTyping ? nil : String(localized: "La próxima vez la uso para avisarte."))
            LearnedRouteFields(name: $name, color: $color) { typing in
                withAnimation(.busnapSpring) { isTyping = typing }
            }
        } actions: {
            PrimaryButton(title: String(localized: "Guardar ruta")) {
                learning.rename(route.id, to: name, color: color)
                learning.answered()
            }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            if !isTyping { quiet(String(localized: "Ahora no")) { learning.answered() } }
        }
        .onAppear { color = route.color }
    }

    private func stops(_ route: LearnedRoute) -> some View {
        let count = route.stopAlongs.count
        return page(route, showsStops: true) {
            RouteBadge(route: route.sign)
            heading(count == 1 ? String(localized: "Encontré 1 parada") : String(localized: "Encontré \(count) paradas"),
                    String(localized: "Tu camión se detuvo ahí casi siempre."))
        } actions: {
            PrimaryButton(title: String(localized: "Avisarme por paradas")) {
                viewModel.useLearnedStops(route.id, true)
                learning.answered()
            }
            quiet(String(localized: "Seguir con minutos")) {
                viewModel.useLearnedStops(route.id, false)
                learning.answered()
            }
        }
    }

    private func page(_ route: LearnedRoute, showsStops: Bool, @ViewBuilder content: () -> some View,
                      @ViewBuilder actions: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                LearnedRouteMap(route: LearnedRoute(id: route.id, name: route.name, color: showsStops ? route.color : color,
                                                    destination: route.destination, path: route.path, rides: route.rides),
                                showsStops: showsStops)
                    .frame(height: isTyping ? 120 : typeSize.isAccessibilitySize ? 180 : 300)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.floating, style: .continuous))
                content()
            }
            .padding(Space.l)
            .padding(.top, Space.s)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ground)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.xs) { actions() }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
                .background(Color.ground)
        }
    }

    private func heading(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).foregroundStyle(Color.muted) }
        }
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .foregroundStyle(Color.link)
            .frame(maxWidth: .infinity, minHeight: 44)
    }
}
