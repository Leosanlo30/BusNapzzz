//
//  PrepareView.swift
//  BusNap
//
//  Ya elegiste dónde bajas. Aquí se ve qué va a pasar, paso por paso, y se
//  inicia. Cada opción está a la vista y se cambia con un toque.
//

import SwiftUI

struct PrepareView: View {
    @Bindable var viewModel: MapDashboardViewModel
    let usesOfflineMap: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isSaving = false
    /// La búsqueda que el mapa ya enseñó: no se repite al volver a la hoja.
    @State private var shownSearch: RouteSearch?

    var body: some View {
        NavigationStack {
            List {
                if let message = viewModel.errorMessage {
                    ErrorBanner(message: message, needsSettings: viewModel.errorNeedsSettings)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if typeSize.isAccessibilitySize { bare(TravelModeBand(viewModel: viewModel)) }
                Section {
                    RoutePreview(destination: viewModel.selectedDestination,
                                 routePath: viewModel.routePath,
                                 journey: journey,
                                 search: viewModel.routeSearch,
                                 shownSearch: $shownSearch,
                                 alarmRadius: viewModel.alarmRadius,
                                 vehicle: VehicleKind(viewModel.settings.travelMode),
                                 usesOfflineMap: usesOfflineMap)
                        // Más bajo, MapKit esconde el logo de Apple, que debe verse.
                        .frame(height: 112)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    steps
                        .listRowInsets(EdgeInsets(top: Space.s, leading: Space.l, bottom: Space.s, trailing: Space.l))
                    if viewModel.settings.travelMode == .transit {
                        routeChoices
                            .listRowInsets(EdgeInsets(top: Space.xs, leading: Space.l, bottom: Space.s, trailing: Space.l))
                    }
                }
                // Con letra muy grande no caben fijos: taparían el viaje.
                if typeSize.isAccessibilitySize { bare(alarmPickers) }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Space.l)
            .contentMargins(.vertical, Space.s, for: .scrollContent)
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
            .safeAreaInset(edge: .top, spacing: 0) {
                if !typeSize.isAccessibilitySize {
                    TravelModeBand(viewModel: viewModel)
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.s)
                        .background(Color(uiColor: .systemGroupedBackground))
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Space.s) {
                    if !typeSize.isAccessibilitySize { alarmPickers }
                    PrimaryButton(title: "Iniciar viaje", icon: "bell.fill") {
                        viewModel.confirmDestinationName()
                        viewModel.activateTrip()
                    }
                    .disabled(viewModel.selectedDestination == nil)
                }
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

    /// Un control solo, sin la tarjeta de la lista.
    private func bare(_ content: some View) -> some View {
        Section { content }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
    }

    private var isSaved: Bool { viewModel.isCurrentDestinationFavorite() }

    private var journey: Journey? {
        viewModel.settings.travelMode == .transit ? viewModel.selectedJourney : nil
    }

    // MARK: - Qué va a pasar

    /// Cada minuto: el próximo camión programado y la hora de llegada cambian.
    private var steps: some View {
        TimelineView(.everyMinute) { now in steps(at: now.date) }
    }

    private func steps(at date: Date) -> some View {
        WakeTimeSummary(alarm: viewModel.estimatedAlarm,
                        arrival: viewModel.estimatedArrival,
                        leadText: viewModel.alarmLeadShort,
                        place: journey?.last.alight.displayName ?? title,
                        // Sin ruta del Va y Ven el tiempo sale de la distancia: "unos" lo dice.
                        journey: viewModel.simulatedETA.map {
                            "Viajas \(viewModel.isETAApproximate ? "unos " : "")\(minutes($0))"
                        },
                        distance: viewModel.routeDistance.map { viewModel.settings.formattedDistance($0) },
                        isLoading: viewModel.isLoadingETA || viewModel.isSearchingJourneys,
                        loadingText: viewModel.isSearchingJourneys ? "Buscando camión…" : "Calculando ruta…",
                        vehicle: VehicleKind(viewModel.settings.travelMode),
                        buses: journey.map { busRows($0, at: date) } ?? [])
    }

    /// Qué camión tomar y dónde: un renglón por camión, con su número y color.
    private func busRows(_ journey: Journey, at date: Date) -> [WakeTimeSummary.Bus] {
        let notes = journey.notes(leavingAt: date)
        return journey.legs.enumerated().map { index, leg in
            .init(route: leg.route,
                  title: index == 0 ? "Toma la \(leg.route.name)" : "Cambia a la \(leg.route.name)",
                  subtitle: boardingLine(leg, first: index == 0),
                  note: notes[index])
        }
    }

    /// "Parque de San Juan · 4 min a pie"
    private func boardingLine(_ leg: RouteOption, first: Bool) -> String {
        let stop = leg.board.displayName
        if first || leg.walkToBoard >= 40 { return "\(stop) · \(leg.walkMinutesToBoard) min a pie" }
        return stop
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
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        Text("Rutas")
                            .font(.subheadline)
                            .foregroundStyle(Color.muted)
                        ForEach(viewModel.journeys) { option in routeChoice(option) }
                    }
                    .padding(1)
                }
                routeAdvantage
            }
        } else if viewModel.hasSearchedJourneys, viewModel.journeys.isEmpty {
            Label("No hay ruta cerca. Te aviso igual al llegar.",
                  systemImage: "info.circle")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
        }
    }

    /// "Con esta caminas menos"
    private var routeAdvantage: some View {
        TimelineView(.everyMinute) { now in
            if let advantage = viewModel.advantage(at: now.date) {
                Text("Con esta \(advantage)")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            }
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

    // MARK: - Lo que se elige

    /// Todo a la vista: cada opción es un toque, sin abrir menús.
    private var alarmPickers: some View {
        VStack(spacing: Space.s) {
            LeadTimePickerView(viewModel: viewModel)
            AlarmModePickerView(settings: viewModel.settings)
        }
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
