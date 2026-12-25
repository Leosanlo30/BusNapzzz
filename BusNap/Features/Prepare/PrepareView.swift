//
//  PrepareView.swift
//  BusNap
//
//  Ya elegiste dónde bajas. Aquí se ve qué va a pasar, paso por paso, y se
//  inicia. Lo que se puede cambiar va en un renglón con el valor de siempre.
//

import SwiftUI

struct PrepareView: View {
    @Bindable var viewModel: MapDashboardViewModel
    let usesOfflineMap: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            List {
                if let message = viewModel.errorMessage {
                    ErrorBanner(message: message, needsSettings: viewModel.errorNeedsSettings)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section {
                    RoutePreview(destination: viewModel.selectedDestination,
                                 routePath: viewModel.routePath,
                                 journey: journey,
                                 alarmRadius: viewModel.alarmRadius,
                                 vehicle: VehicleKind(viewModel.settings.travelMode),
                                 usesOfflineMap: usesOfflineMap)
                        .frame(height: 140)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    steps
                        .padding(.vertical, Space.xs)
                    if viewModel.settings.travelMode == .transit { routeChoices }
                }
                options
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Space.l)
            .contentMargins(.top, Space.s, for: .scrollContent)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(isSaved ? "Editar" : "Guardar") { isSaving = true }
                        .accessibilityLabel(isSaved ? "Editar lugar" : "Guardar lugar")
                }
            }
            .navigationDestination(isPresented: $isSaving) {
                SavePlaceView(viewModel: viewModel)
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Iniciar viaje", icon: "bell.fill") {
                    viewModel.confirmDestinationName()
                    viewModel.activateTrip()
                }
                .disabled(viewModel.selectedDestination == nil)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
                .background(.bar)
            }
        }
        #if DEBUG
        .onAppear { if DemoLaunch.mode == "save" { isSaving = true } }
        #endif
    }

    private var title: String {
        viewModel.destinationName.isEmpty ? "Tu parada" : viewModel.destinationName
    }

    private var isSaved: Bool { viewModel.isCurrentDestinationFavorite() }

    private var journey: Journey? {
        viewModel.settings.travelMode == .transit ? viewModel.selectedJourney : nil
    }

    // MARK: - Qué va a pasar

    private var steps: some View {
        WakeTimeSummary(alarm: viewModel.estimatedAlarm,
                        arrival: viewModel.estimatedArrival,
                        leadText: viewModel.wakesByStops ? viewModel.alarmPlanLine : viewModel.alarmLeadShort,
                        place: journey.map { alightingLine($0.last) } ?? title,
                        // Sin horarios oficiales el tiempo sale de la distancia: "unos" lo dice.
                        journey: viewModel.simulatedETA.map {
                            "Viajas \(viewModel.isETAApproximate ? "unos " : "")\(minutes($0))"
                        },
                        distance: viewModel.routeDistance.map { viewModel.settings.formattedDistance($0) },
                        isLoading: viewModel.isLoadingETA,
                        vehicle: VehicleKind(viewModel.settings.travelMode),
                        buses: journey.map(busRows) ?? [])
    }

    /// Qué camión tomar y dónde: un renglón por camión, con su número y color.
    private func busRows(_ journey: Journey) -> [WakeTimeSummary.Bus] {
        journey.legs.enumerated().map { index, leg in
            .init(route: leg.route,
                  title: index == 0 ? "Toma la \(leg.route.name)" : "Cambia a la \(leg.route.name)",
                  subtitle: boardingLine(leg, first: index == 0))
        }
    }

    /// "En Parque de San Juan, a 4 min a pie"
    private func boardingLine(_ leg: RouteOption, first: Bool) -> String {
        let stop = leg.board.displayName
        if first { return "En \(stop), a \(leg.walkMinutesToBoard) min a pie" }
        return leg.walkToBoard < 40 ? "En \(stop)" : "Camina \(leg.walkMinutesToBoard) min a \(stop)"
    }

    /// "Walmart Paseo de Montejo, a 8 paradas"
    private func alightingLine(_ leg: RouteOption) -> String {
        "\(leg.alight.displayName), a \(leg.stopCount == 1 ? "1 parada" : "\(leg.stopCount) paradas")"
    }

    private func minutes(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(ceil(seconds / 60)))
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// Las rutas posibles, para cambiar con un toque; o por qué no hay ninguna.
    @ViewBuilder
    private var routeChoices: some View {
        if viewModel.journeys.count > 1 {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Rutas que te sirven")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(viewModel.journeys) { option in routeChoice(option) }
                    }
                    .padding(1)
                }
            }
            .padding(.vertical, Space.xs)
        } else if viewModel.hasSearchedJourneys, viewModel.journeys.isEmpty {
            Label("Ninguna ruta del Va y Ven pasa cerca de ti y de tu destino. Te aviso igual al llegar.",
                  systemImage: "info.circle")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
        }
    }

    private func routeChoice(_ option: Journey) -> some View {
        let isSelected = option == viewModel.selectedJourney
        return Button {
            viewModel.chooseJourney(option)
        } label: {
            HStack(spacing: Space.xs) {
                ForEach(option.legs) { leg in RouteBadge(route: leg.route) }
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.choice)
                }
            }
            .padding(.horizontal, Space.m)
            .frame(minHeight: 44)
            .background {
                Capsule().strokeBorder(isSelected ? Color.choice : Color.muted.opacity(0.4),
                                       lineWidth: isSelected ? 2 : 1)
            }
        }
        .buttonStyle(.hapticSelection)
        .accessibilityLabel("Tomar \(option.routeNames)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Lo que se puede cambiar

    private var options: some View {
        Section {
            Picker("Te aviso", selection: viewModel.wakesByStops ? stopsBefore : minutesBefore) {
                if viewModel.wakesByStops {
                    ForEach(RoutePlanner.stopsBeforeOptions, id: \.self) { count in
                        Text(count == 1 ? "1 parada antes" : "\(count) paradas antes").tag(count)
                    }
                } else {
                    ForEach(minuteChoices, id: \.self) { Text("\($0) min antes").tag($0) }
                }
            }
            AlarmModePicker(settings: viewModel.settings)
            TravelModePicker(viewModel: viewModel)
        }
        .pickerStyle(.menu)
        .tint(Color.link)
        .frame(minHeight: 36)
    }

    private var stopsBefore: Binding<Int> {
        Binding { viewModel.settings.stopsBefore } set: { viewModel.updateStopsBefore($0) }
    }

    private var minutesBefore: Binding<Int> {
        Binding { viewModel.leadTime.minutes } set: { viewModel.updateLeadTime(.from(minutes: $0)) }
    }

    /// Los de siempre, más el que ya tenías o el que la app aprendió de este lugar (B2).
    private var minuteChoices: [Int] {
        Set([3, 5, 10, 15, viewModel.leadTime.minutes]).sorted()
    }
}

/// "Alarma": dice qué va a pasar, no el nombre de un modo.
struct AlarmModePicker: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Picker("Alarma", selection: $settings.alarmMode) {
            ForEach(AlarmMode.allCases) { Text($0.detail).tag($0) }
        }
    }
}

struct TravelModePicker: View {
    let viewModel: MapDashboardViewModel

    var body: some View {
        Picker("Voy en", selection: Binding(get: { viewModel.settings.travelMode },
                                            set: { viewModel.updateTravelMode($0) })) {
            ForEach(TravelMode.allCases) { mode in
                Text(mode.spokenLabel).tag(mode)
            }
        }
    }
}
