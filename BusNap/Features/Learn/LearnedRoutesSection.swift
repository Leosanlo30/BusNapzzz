//
//  LearnedRoutesSection.swift
//  BusNap
//
//  "Tus rutas" en Inicio, y la pantalla de cada una.
//

import SwiftUI

struct LearnedRoutesSection: View {
    let viewModel: MapDashboardViewModel

    var body: some View {
        if !viewModel.learning.routes.isEmpty {
            Section {
                ForEach(viewModel.learning.routes) { route in
                    NavigationLink {
                        LearnedRouteView(viewModel: viewModel, id: route.id)
                    } label: {
                        HStack(spacing: Space.m) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(viewModel.learnedTitle(route)).font(.body.weight(.medium))
                                Text(route.status).font(.subheadline).foregroundStyle(Color.muted)
                            }
                            Spacer(minLength: Space.s)
                            RouteBadge(route: route.sign)
                        }
                        .frame(minHeight: 44)
                    }
                }
            } header: {
                ListHeader(String(localized: "Tus rutas"))
            } footer: {
                Text("Solo están en tu iPhone.")
            }
        }
    }
}

extension LearnedRoute {
    /// Cómo va: lo que falta por aprender o cómo te avisa.
    var status: String {
        if isLearning { return String(localized: "Lleva \(rides.count) de \(Self.ridesToLearnStops) viajes") }
        return usesStops ? String(localized: "Te avisa por paradas") : String(localized: "Te avisa por minutos")
    }
}

struct LearnedRouteView: View {
    @Bindable var viewModel: MapDashboardViewModel
    let id: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = LearnedColor.verde
    @State private var asksDelete = false

    private var learning: RouteLearning { viewModel.learning }

    var body: some View {
        Form {
            Group {
                if let route = learning.route(id) {
                    Section {
                        LearnedRouteMap(route: route, showsStops: true)
                            .frame(height: 220)
                            .listRowInsets(EdgeInsets())
                    }
                    Section { LearnedRouteFields(name: $name, color: $color).padding(.vertical, Space.s) }
                    Section {
                        LabeledContent("Tarda", value: String(localized: "unos \(route.minutes) min"))
                        if route.isLearning {
                            LearningProgress(route: route)
                        } else if !route.stopAlongs.isEmpty {
                            Toggle("Avisarme por paradas", isOn: Binding(get: { route.usesStops },
                                                                         set: { viewModel.useLearnedStops(id, $0) }))
                        }
                    }
                    Section {
                        Button("Borrar ruta", role: .destructive) { asksDelete = true }
                            .confirmationDialog("¿Borrar esta ruta?", isPresented: $asksDelete, titleVisibility: .visible) {
                                Button("Borrar ruta", role: .destructive) {
                                    dismiss()
                                    learning.delete(id)
                                }
                            } message: {
                                Text("Tendrías que enseñármela otra vez.")
                            }
                    }
                }
            }
            .listRowBackground(Color.surface)
        }
        .onGround()
        .navigationTitle("Tu ruta")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard let route = learning.route(id) else { return }
            name = route.name
            color = route.color
        }
        .onDisappear { learning.rename(id, to: name, color: color) }
    }
}

/// "Aprendo tus paradas", con cuánto falta.
struct LearningProgress: View {
    let route: LearnedRoute

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text("Aprendo tus paradas")
                Spacer()
                Text("\(route.rides.count) de \(LearnedRoute.ridesToLearnStops) viajes")
                    .foregroundStyle(Color.muted)
                    .monospacedDigit()
            }
            HStack(spacing: 6) {
                ForEach(0..<LearnedRoute.ridesToLearnStops, id: \.self) { index in
                    Capsule()
                        .fill(index < route.rides.count ? Color.choice : Color.muted.opacity(0.3))
                        .frame(height: 6)
                }
            }
            .accessibilityHidden(true)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
