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
    /// El mapa llena la hoja: los pasos y la alarma esperan a que se reduzca.
    @State private var isMapExpanded = false
    /// Cuántas veces se ha dibujado la ruta en el mapa.
    @State private var reveals = 0
    /// El paso que se está encendiendo; `nil` casi siempre.
    @State private var lit: Int?
    /// Cuántos pasos ya se llenaron con los datos del viaje.
    @State private var filled = Int.max
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                // Con letra muy grande o en una pantalla chica, todo se desliza junto.
                if !isMapExpanded, typeSize.isAccessibilitySize || proxy.size.height < 380 { list } else { fixed }
            }
            .background(Color.ground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    // Llena si ya es tu favorito: ahí mismo se cambian su nombre, ícono y color.
                    Button { isSaving = true } label: {
                        Image(systemName: isSaved ? "star.fill" : "star")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .accessibilityLabel(isSaved ? "Editar favorito" : "Guardar en favoritos")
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
                        .background(Color.ground)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Space.s) {
                    if !typeSize.isAccessibilitySize, !isMapExpanded { alarmPickers.transition(.opacity) }
                    PrimaryButton(title: String(localized: "Iniciar viaje"), icon: "bell.fill") {
                        viewModel.confirmDestinationName()
                        viewModel.activateTrip()
                    }
                    .disabled(viewModel.selectedDestination == nil)
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
                .background(Color.ground)
            }
        }
        // Mover el mapa no debe cerrar la hoja.
        .interactiveDismissDisabled(isMapExpanded)
        #if DEBUG
        .onAppear { if DemoLaunch.mode == "save" { isSaving = true } }
        #endif
    }

    /// El mapa y las rutas siempre a la vista; si el viaje tiene muchos pasos, se
    /// deslizan solo ellos.
    private var fixed: some View {
        VStack(spacing: Space.s) {
            banner
            VStack(spacing: 0) {
                preview.frame(minHeight: 156, maxHeight: .infinity)
                if !isMapExpanded {
                    FittingScroll {
                        steps
                            .padding(.horizontal, Space.l)
                            .padding(.vertical, Space.xs)
                    }
                    .layoutPriority(1)
                    .transition(.opacity)
                }
                if viewModel.settings.travelMode == .transit {
                    VStack(alignment: .leading, spacing: Space.xs) { routeChoices }
                        .padding(.horizontal, Space.l)
                        .padding(.top, isMapExpanded ? Space.s : 0)
                        .padding(.bottom, Space.s)
                }
            }
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.floating, style: .continuous))
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    private var list: some View {
        List {
            Group {
                banner
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                if typeSize.isAccessibilitySize { bare(TravelModeBand(viewModel: viewModel)) }
                Section {
                    preview
                        .frame(height: 180)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    steps
                        .listRowInsets(EdgeInsets(top: Space.s, leading: Space.l, bottom: Space.s, trailing: Space.l))
                    if viewModel.settings.travelMode == .transit {
                        VStack(alignment: .leading, spacing: Space.xs) { routeChoices }
                            .listRowInsets(EdgeInsets(top: Space.s, leading: Space.l, bottom: Space.s, trailing: Space.l))
                    }
                }
                // Con letra muy grande no caben fijos: taparían el viaje.
                if typeSize.isAccessibilitySize { bare(alarmPickers) }
            }
            .listRowBackground(Color.surface)
        }
        .onGround()
        .listStyle(.insetGrouped)
        .listSectionSpacing(Space.l)
        .contentMargins(.vertical, Space.s, for: .scrollContent)
    }

    @ViewBuilder private var banner: some View {
        if let message = viewModel.errorMessage {
            ErrorBanner(message: message, needsSettings: viewModel.errorNeedsSettings)
        }
    }

    /// Más bajo que 112, MapKit esconde el logo de Apple, que debe verse.
    private var preview: some View {
        RoutePreview(destination: viewModel.selectedDestination,
                     routePath: viewModel.routePath,
                     journey: journey,
                     search: viewModel.routeSearch,
                     shownSearch: $shownSearch,
                     wakePoints: viewModel.wakePoints,
                     alarmRadius: viewModel.alarmRadius,
                     vehicle: VehicleKind(viewModel.settings.travelMode),
                     usesOfflineMap: usesOfflineMap,
                     status: viewModel.searchStatus,
                     isExpanded: $isMapExpanded) { reveals += 1 }
    }

    private var title: String {
        viewModel.destinationName.isEmpty ? String(localized: "Tu parada") : viewModel.destinationName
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
        TimelineView(.everyMinute) { now in
            JourneyTimeline(steps: steps(at: now.date), filled: isSearching ? 0 : filled, lit: lit)
        }
        // Los datos caen en su hueco, uno por uno.
        .task(id: isSearching) {
            if isSearching { filled = reduceMotion ? .max : 0; return }
            guard filled != .max else { return }
            for index in 1...5 {
                filled = index
                try? await Task.sleep(for: .milliseconds(110))
                if Task.isCancelled { return }
            }
            filled = .max
        }
        // Al paso del camión que dibuja la ruta en el mapa.
        .task(id: reveals) {
            guard reveals > 0, !reduceMotion, let journey else { return }
            let count = journey.legs.count + 3
            for index in 0..<count {
                lit = index
                try? await Task.sleep(for: .seconds(RouteReveal.duration / Double(count)))
                if Task.isCancelled { break }
            }
            lit = nil
        }
    }

    private var isSearching: Bool { viewModel.searchStatus != nil }

    private func steps(at date: Date) -> [JourneyStep] {
        if let journey {
            return JourneyStep.steps(for: journey, leavingAt: date, alarm: viewModel.estimatedAlarm,
                                     arrival: viewModel.estimatedArrival, verb: viewModel.wakeVerb,
                                     lead: viewModel.alarmLeadShort)
        }
        if viewModel.isSearchingJourneys { return JourneyStep.searching }
        // Sin ruta del Va y Ven el tiempo sale de la distancia: "unos" lo dice.
        let ride = viewModel.simulatedETA.map { eta in
            let time = minutes(eta)
            return switch (viewModel.isOnFoot, viewModel.isETAApproximate) {
            case (true, true): String(localized: "Caminas unos \(time)")
            case (true, false): String(localized: "Caminas \(time)")
            case (false, true): String(localized: "Viajas unos \(time)")
            case (false, false): String(localized: "Viajas \(time)")
            }
        }
        return [
            .init(id: 0, kind: viewModel.isOnFoot ? .walk : .ride(VehicleKind(viewModel.settings.travelMode)),
                  title: ride ?? String(localized: "Sin ruta todavía"),
                  subtitle: viewModel.routeDistance.map { viewModel.settings.formattedDistance($0) }
                      ?? (isSearching ? "10 km" : nil)),
            .init(id: 1, kind: .alarm, time: viewModel.estimatedAlarm, title: viewModel.wakeVerb,
                  subtitle: viewModel.alarmLeadShort),
            .init(id: 2, kind: .arrive, time: viewModel.estimatedArrival, title: String(localized: "Llegas"), subtitle: title),
        ]
    }

    private func minutes(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(ceil(seconds / 60)))
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// Las rutas posibles, para cambiar con un toque; o por qué no hay ninguna.
    @ViewBuilder
    private var routeChoices: some View {
        if viewModel.isSearchingJourneys {
            HStack(spacing: Space.s) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().strokeBorder(Color.muted.opacity(0.4)).frame(width: 72, height: 44)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        } else if viewModel.journeys.count > 1 {
            HStack(spacing: Space.m) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(viewModel.journeys) { option in routeChoice(option) }
                    }
                }
                routeAdvantage
            }
        } else if viewModel.hasSearchedJourneys, viewModel.journeys.isEmpty {
            LearnRow(settings: viewModel.settings)
        }
        if let route = viewModel.learningRoute { LearningProgress(route: route).padding(.vertical, Space.xs) }
    }

    /// "Más rápida", "Caminas menos"
    private var routeAdvantage: some View {
        TimelineView(.everyMinute) { now in
            if let advantage = viewModel.advantage(at: now.date) {
                Text(advantage)
                    .font(.footnote.weight(.semibold))
                    .fixedSize()
                    .foregroundStyle(Color.link)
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
            }
            .padding(.horizontal, Space.m)
            .frame(minHeight: 44)
            .background {
                Capsule().fill(isSelected ? Color.ground : .clear)
                Capsule().strokeBorder(isSelected ? Color.choice : Color.muted.opacity(0.4),
                                       lineWidth: isSelected ? 2 : 1)
            }
        }
        .buttonStyle(.hapticSelection)
        .accessibilityLabel("Tomar \(option.hasTransfer ? option.routeNames : option.first.route.called)")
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
