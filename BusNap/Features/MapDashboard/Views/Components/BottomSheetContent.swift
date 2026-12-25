import SwiftUI

/// Apple Maps-inspired bottom sheet.
///
/// Elegir destino y preparar el viaje. Una vez iniciado, lo sustituye `TripView`.
struct BottomSheetContent: View {
    @Bindable var viewModel: MapDashboardViewModel
    @Environment(ThemeManager.self) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isSearchFocused: Bool
    @FocusState private var isNameFocused: Bool
    @State private var isSaved = false

    var body: some View {
        Group {
            switch viewModel.tripUIState {
            case .initial:
                initialState
            case .configuring:
                configuringState
            case .active, .paused, .finished:
                EmptyView()
            }
        }
        .padding(AppConstants.Layout.standardPadding)
        .animation(.busnapSpring, value: viewModel.tripUIState)
        .modifier(SheetBackgroundModifier())
        .onChange(of: typeSize.isAccessibilitySize, initial: true) { _, isLarge in
            viewModel.usesLargeText = isLarge
        }
        .fullScreenCover(isPresented: $viewModel.showSettings) {
            SettingsView(viewModel: viewModel)
                .environment(theme)
        }
    }

    // MARK: - Initial State (Search)

    private var initialState: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: Space.xl) {
                if viewModel.undoableTrip != nil {
                    UndoToast(title: "Viaje terminado", message: "Aquí estaré para el siguiente.") {
                        viewModel.undoEndTrip()
                    }
                }

                if let name = viewModel.deletedFavoriteName {
                    UndoToast(title: "Borraste \(name)") {
                        withAnimation(.busnapSpring) { viewModel.undoDeleteFavorite() }
                    }
                    .task(id: name) {
                        try? await Task.sleep(for: .seconds(MapDashboardViewModel.undoWindow))
                        withAnimation(.busnapSpring) { viewModel.dismissDeletedFavorite() }
                    }
                }

                searchBar

                if let message = viewModel.errorMessage {
                    ErrorBanner(message: message, needsSettings: viewModel.errorNeedsSettings)
                }

                if viewModel.searchText.isEmpty {
                    if !viewModel.savedFavorites.isEmpty {
                        favoritesSection
                    }
                    if !viewModel.recentDestinations.isEmpty {
                        recentsSection
                    }
                    if viewModel.savedFavorites.isEmpty && viewModel.recentDestinations.isEmpty {
                        emptyHint
                    }
                } else if !viewModel.searchSuggestions.isEmpty {
                    searchSuggestionsList
                        .transition(.opacity)
                } else if !viewModel.isSearching {
                    Text("Pulsa Buscar para ver más resultados")
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .animation(.busnapSpring, value: viewModel.searchSuggestions.isEmpty)
        .animation(.busnapSpring, value: viewModel.undoableTrip)
        .animation(.busnapSpring, value: viewModel.deletedFavoriteName)
        .onChange(of: viewModel.savedFavorites.isEmpty) { _, isEmpty in
            if isEmpty { viewModel.isEditingFavorites = false }
        }
        .onChange(of: isSearchFocused) { _, focused in
            if focused { viewModel.selectedDetent = .large }
            // B9: si se cierra el buscador sin elegir, la etiqueta no queda pendiente.
            if !focused, viewModel.searchText.isEmpty { viewModel.cancelPreparedFavorite() }
        }
    }

    private var searchHint: String {
        viewModel.pendingFavoriteSlot.map { "¿Dónde queda \($0.label)?" } ?? "¿Dónde te bajas?"
    }

    private var searchBar: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.muted)

            // El gris propio del sistema para la pista casi no se lee en claro.
            TextField(searchHint, text: $viewModel.searchText,
                      prompt: Text(searchHint).foregroundStyle(Color.muted))
                .font(.body)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit {
                    Task { await viewModel.performLocalSearch() }
                }

            if viewModel.isSearching {
                ProgressView()
                    .controlSize(.small)
            } else if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.clearSearch()
                    viewModel.cancelPreparedFavorite()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.muted)
                }
                .accessibilityLabel("Borrar búsqueda")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(Space.m)
        .themeCard()
        .animation(.busnapSnap, value: viewModel.searchText.isEmpty)
    }

    private var searchSuggestionsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(viewModel.searchSuggestions) { suggestion in
                Button {
                    isSearchFocused = false
                    Task { await viewModel.selectSuggestion(suggestion) }
                } label: {
                    switch suggestion {
                    case .completion(let item):
                        PlaceRow(icon: "mappin", title: item.title,
                                 subtitle: item.subtitle.isEmpty ? nil : item.subtitle)
                    case .place(let place):
                        PlaceRow(icon: "mappin", title: place.name,
                                 subtitle: place.subtitle.isEmpty ? nil : place.subtitle)
                    case .favorite(let dest):
                        PlaceRow(icon: dest.icon ?? "star.fill", title: dest.name ?? "Favorito",
                                 subtitle: "Favorito", badge: dest.tripColor.color)
                    case .stop(let stop):
                        PlaceRow(icon: "bus.fill", title: stop.displayName,
                                 subtitle: stop.detail, badge: TripColor.azul.color,
                                 highlight: viewModel.searchText)
                    case .point(let dest):
                        PlaceRow(icon: "scope", title: "Bajar en este punto exacto",
                                 subtitle: "\(dest.latitude), \(dest.longitude)")
                    }
                }
                .buttonStyle(.hapticLight)

                if suggestion.id != viewModel.searchSuggestions.last?.id {
                    Divider().padding(.leading, 56)
                }
            }
        }
        .padding(.vertical, 4)
        .themeCard()
        .overlay(alignment: .bottomLeading) {
            if hasStopSuggestions {
                // Atribución requerida por la licencia ODbL de los datos de paradas.
                Text("Paradas © colaboradores de OpenStreetMap")
                    .font(.caption2)
                    .foregroundStyle(Color.muted)
                    .offset(x: 4, y: 20)
            }
        }
        .padding(.bottom, hasStopSuggestions ? 20 : 0)
    }

    private var hasStopSuggestions: Bool {
        viewModel.searchSuggestions.contains { if case .stop = $0 { true } else { false } }
    }

    private var favoritesSection: some View {
        // B13: el de esta hora gana; si no, el más frecuente (B5).
        let timely = viewModel.timelyFavorite()
        let habitual = timely ?? viewModel.habitualFavorite
        let others = viewModel.savedFavorites.filter { favorite in
            habitual.map { !favorite.isSamePlace(as: $0) } ?? true
        }
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                SectionHeader(title: "Mis viajes")
                Spacer()
                Button(viewModel.isEditingFavorites ? "Listo" : "Editar") {
                    withAnimation(.busnapSpring) { viewModel.isEditingFavorites.toggle() }
                }
                .font(.subheadline.weight(viewModel.isEditingFavorites ? .semibold : .regular))
                .frame(minHeight: 44)
                .accessibilityHint(viewModel.isEditingFavorites ? "" : "Para borrar viajes guardados")
            }

            if viewModel.isEditingFavorites {
                editableFavorites
            } else {
                favoritesContent(habitual: habitual, asksNow: timely != nil, others: others)
            }
        }
    }

    /// "Editar": todos los viajes en una lista simple, cada uno con su botón de borrar.
    private var editableFavorites: some View {
        VStack(spacing: 0) {
            ForEach(viewModel.savedFavorites, id: \.self) { favorite in
                let name = favorite.name ?? "Viaje guardado"
                HStack(spacing: Space.m) {
                    Image(systemName: favorite.icon ?? "star.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(favorite.tripColor.color, in: Capsule())
                        .accessibilityHidden(true)
                    Text(name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(role: .destructive) {
                        withAnimation(.busnapSpring) { viewModel.deleteFavorite(favorite) }
                    } label: {
                        Text("Borrar")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.danger)
                            .padding(.horizontal, Space.l)
                            .frame(height: 44)
                            .background(Color.danger.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.hapticLight)
                    .accessibilityLabel("Borrar \(name)")
                }
                .padding(.vertical, 6)
                .transition(.opacity.combined(with: .move(edge: .leading)))

                if favorite != viewModel.savedFavorites.last {
                    Divider().padding(.leading, 58)
                }
            }
        }
    }

    @ViewBuilder
    private func favoritesContent(habitual: Destination?, asksNow: Bool, others: [Destination]) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if let habitual {
                habitualTrip(habitual, asksNow: asksNow)
                    .padding(.bottom, others.isEmpty ? 0 : 8)
            }

            LazyVStack(spacing: Space.m) {
                ForEach(others, id: \.self) { favorite in
                    Button {
                        viewModel.selectFavorite(favorite)
                    } label: {
                        DestinationRow(icon: favorite.icon ?? "star.fill",
                                    color: favorite.tripColor.color,
                                    title: favorite.name ?? "Favorito",
                                    subtitle: viewModel.planSummary(for: favorite)) {
                            // Lugar de "Iniciar", que va encima para no anidar botones.
                            Color.clear.frame(width: 84, height: 44)
                        }
                    }
                    .buttonStyle(.hapticLight)
                    .overlay(alignment: .topTrailing) {
                        startButton(for: favorite)
                    }
                    .contextMenu { favoriteMenu(favorite) }
                }
            }

            if viewModel.showsFavoriteSetup {
                FavoriteSetupRow(slots: viewModel.favoriteSlots,
                                 completed: viewModel.favoriteSetupCompleted) { slot in
                    viewModel.prepareFavorite(slot)
                    isSearchFocused = true
                } finish: {
                    withAnimation(.busnapSpring) { viewModel.finishFavoriteSetup() }
                }
                .transition(.opacity)
            }

            if viewModel.showsWidgetTip {
                WidgetTipRow(favorites: viewModel.sharedFavorites) {
                    withAnimation(.busnapSpring) { viewModel.dismissWidgetTip() }
                }
                .transition(.opacity)
            }
        }
    }

    /// B5: el destino al que más se viaja va primero, con un solo botón dominante.
    private func habitualTrip(_ favorite: Destination, asksNow: Bool = false) -> some View {
        let name = favorite.name ?? "Favorito"
        return VStack(alignment: .leading, spacing: Space.m) {
            Button {
                viewModel.selectFavorite(favorite)
            } label: {
                DestinationRow(icon: favorite.icon ?? "star.fill", color: favorite.tripColor.color,
                            title: asksNow ? "¿Vas a \(name)?" : name, subtitle: viewModel.planSummary(for: favorite)) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("Cambiar el viaje a \(name)")
                }
            }
            .buttonStyle(.hapticLight)
            .contextMenu { favoriteMenu(favorite) }

            PrimaryButton(title: "Iniciar viaje a \(name)") { viewModel.quickStart(favorite) }
        }
    }

    /// "Iniciar": arranca con lo que la app recuerda de ese lugar (B5).
    private func startButton(for favorite: Destination) -> some View {
        Button {
            viewModel.quickStart(favorite)
        } label: {
            Text("Iniciar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(minWidth: 56)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color.primary.opacity(0.12), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.hapticLight)
        .accessibilityLabel("Iniciar viaje a \(favorite.name ?? "este favorito")")
    }

    @ViewBuilder
    private func favoriteMenu(_ favorite: Destination) -> some View {
        Picker("Color", selection: Binding(
            get: { favorite.tripColor },
            set: { viewModel.setColor($0, for: favorite) }
        )) {
            ForEach(TripColor.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.menu)
        Button(role: .destructive) {
            withAnimation(.busnapSpring) { viewModel.deleteFavorite(favorite) }
        } label: {
            Label("Borrar viaje", systemImage: "trash")
        }
    }

    private var recentsSection: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                SectionHeader(title: "Viajes recientes")
                Spacer()
                Button("Borrar") { viewModel.clearRecents() }
                    .font(.subheadline)
            }

            VStack(spacing: 0) {
                ForEach(viewModel.recentDestinations, id: \.self) { recent in
                    Button {
                        viewModel.updateDestination(recent)
                    } label: {
                        PlaceRow(icon: "clock.arrow.circlepath", title: recent.name ?? "Destino",
                                 subtitle: nil)
                    }
                    .buttonStyle(.hapticLight)
                    .contextMenu {
                        Button(role: .destructive) {
                            viewModel.removeRecent(recent)
                        } label: {
                            Label("Quitar de recientes", systemImage: "trash")
                        }
                    }

                    if recent != viewModel.recentDestinations.last {
                        Divider().padding(.leading, 56)
                    }
                }
            }
            .padding(.vertical, 4)
            .themeCard()
        }
    }

    private var emptyHint: some View {
        HStack(spacing: Space.m) {
            Image(systemName: "hand.tap")
                .font(.title2)
                .foregroundStyle(AppConstants.Colors.primaryAccent)
            Text("Busca tu parada o toca el mapa en el punto donde quieres bajar.")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    // MARK: - Configuring State

    private var configuringState: some View {
        // El aviso y el botón van fuera del scroll: siempre visibles.
        VStack(spacing: Space.m) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    HStack(spacing: 8) {
                        destinationNameField
                        starMenu
                        cancelPinButton
                    }

                    if let message = viewModel.errorMessage {
                        ErrorBanner(message: message, needsSettings: viewModel.errorNeedsSettings)
                    }

                    travelModePicker

                    routeSummary

                    // Con letra muy grande no caben fijos: taparían a qué hora despiertas.
                    if typeSize.isAccessibilitySize { alarmPickers }
                }
            }

            if !typeSize.isAccessibilitySize { alarmPickers }

            PrimaryButton(title: "Iniciar viaje", icon: "bell.and.waves.left.and.right.fill") {
                isNameFocused = false
                viewModel.confirmDestinationName()
                viewModel.activateTrip()
            }
            .disabled(viewModel.selectedDestination == nil)
        }
        .onAppear { isSaved = viewModel.isCurrentDestinationFavorite() }
        .onChange(of: viewModel.selectedDestination) { _, _ in
            isSaved = viewModel.isCurrentDestinationFavorite()
        }
    }

    @ViewBuilder private var alarmPickers: some View {
        LeadTimePickerView(viewModel: viewModel)
        AlarmModePickerView(settings: viewModel.settings)
    }

    /// Selector "¿Cómo viajas?": recalcula la ruta y el radio de alarma.
    private var travelModePicker: some View {
        HStack(spacing: 4) {
            ForEach(TravelMode.allCases) { mode in
                let isSelected = viewModel.settings.travelMode == mode
                Button {
                    viewModel.updateTravelMode(mode)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: mode.icon)
                            .font(.body.weight(.semibold))
                        Text(mode.shortLabel)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(.vertical, 6)
                    .choiceSegment(isSelected: isSelected)
                }
                .buttonStyle(.hapticLight)
                .accessibilityLabel(mode.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .animation(.busnapSpring, value: isSelected)
            }
        }
        .choiceBand()
    }

    private var routeSummary: some View {
        let journey = viewModel.settings.travelMode == .transit ? viewModel.selectedJourney : nil
        // Cada minuto: el próximo camión programado y la hora de llegada cambian.
        // Sin ruta del Va y Ven el tiempo sale de la distancia: "unos" lo dice sin otra línea.
        return TimelineView(.everyMinute) { now in
            routeSummary(journey, at: now.date)
        }
    }

    private func routeSummary(_ journey: Journey?, at date: Date) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            WakeTimeSummary(alarm: viewModel.estimatedAlarm,
                            arrival: viewModel.estimatedArrival,
                            leadText: viewModel.wakesByStops ? viewModel.alarmPlanLine : viewModel.alarmLeadShort,
                            place: journey.map { alightingLine($0.last) }
                                ?? (viewModel.destinationName.isEmpty ? "En tu parada" : viewModel.destinationName),
                            journey: viewModel.simulatedETA.map {
                                "Viajas \(viewModel.isETAApproximate ? "unos " : "")\(formattedMinutes($0))"
                            },
                            distance: viewModel.routeDistance.map { viewModel.settings.formattedDistance($0) },
                            isLoading: viewModel.isLoadingETA || viewModel.isSearchingJourneys,
                            loadingText: viewModel.isSearchingJourneys ? "Buscando tu camión…" : "Calculando ruta…",
                            vehicle: VehicleKind(viewModel.settings.travelMode),
                            buses: journey.map { busRows($0, at: date) } ?? [])
            if viewModel.settings.travelMode == .transit {
                if let summary = viewModel.searchSummary(at: date) {
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                journeyChoices
            }
        }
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

    /// Las otras rutas posibles, para cambiar con un toque; o por qué no hay ninguna.
    @ViewBuilder
    private var journeyChoices: some View {
        if viewModel.journeys.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    Text("Otras rutas")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                    ForEach(viewModel.journeys) { option in
                        let isSelected = option == viewModel.selectedJourney
                        Button {
                            viewModel.chooseJourney(option)
                        } label: {
                            HStack(spacing: Space.xs) {
                                ForEach(option.legs) { leg in
                                    RouteBadge(route: leg.route, font: .footnote.weight(.heavy))
                                }
                            }
                            .padding(.horizontal, Space.s)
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
                }
            }
        } else if viewModel.hasSearchedJourneys, viewModel.journeys.isEmpty {
            Label("No hay ruta del Va y Ven con paradas a menos de 500 m de ti y de tu destino. Te aviso igual al llegar.",
                  systemImage: "bus")
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
    }

    private var cancelPinButton: some View {
        Button {
            viewModel.clearDestination()
        } label: {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.muted)
                .sheetCircleControl()
        }
        .buttonStyle(.hapticLight)
        .accessibilityLabel("Quitar destino")
    }

    private var destinationNameField: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "mappin.and.ellipse")
                .foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            TextField("Nombre del destino", text: $viewModel.destinationName)
                .fontWeight(.semibold)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit { viewModel.confirmDestinationName() }
        }
        .padding(Space.m)
        .themeCard()
        .frame(maxWidth: .infinity)
    }

    private var starMenu: some View {
        Menu {
            if viewModel.canSaveFavorite {
                Section("Guardar como favorito") {
                    favoriteAction("Casa", icon: "house.fill")
                    favoriteAction("Trabajo", icon: "briefcase.fill")
                    favoriteAction("Escuela", icon: "graduationcap.fill")
                    favoriteAction("Gimnasio", icon: "dumbbell.fill")
                    favoriteAction("Compras", icon: "bag.fill")
                    favoriteAction("Médico", icon: "cross.fill")
                    favoriteAction("Otro", icon: "star.fill")
                }
            } else {
                // Tope de 5: se dice qué pasa y cómo hacer lugar.
                Section("Ya tienes \(MapDashboardViewModel.maxFavorites) viajes guardados") {
                    Text("Borra uno en Mis viajes para guardar este.")
                }
            }
            if isSaved {
                Button(role: .destructive) {
                    viewModel.removeFavorite()
                    isSaved = false
                } label: {
                    Label("Eliminar favorito", systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: isSaved ? "star.fill" : "star")
                .font(.title3)
                .foregroundStyle(isSaved ? Color.link : .muted)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isSaved)
                .sheetCircleControl()
        }
        .accessibilityLabel(isSaved ? "Favorito guardado" : "Guardar favorito")
        .animation(.busnapSnap, value: isSaved)
    }

    private func favoriteAction(_ label: String, icon: String) -> some View {
        Button {
            viewModel.confirmDestinationName()
            viewModel.saveFavorite(icon: icon)
            isSaved = true
        } label: {
            Label(label, systemImage: icon)
        }
    }

    // MARK: - Helpers

    private func formattedMinutes(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(ceil(seconds / 60)))
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }
}

// MARK: - Sheet Background

/// Noche usa el vidrio nativo de iOS 26 (o material en iOS 17–25); claro y
/// oscuro, el fondo del sistema.
private struct SheetBackgroundModifier: ViewModifier {
    @Environment(ThemeManager.self) private var theme

    func body(content: Content) -> some View {
        if theme.mode != .liquidGlass {
            content.presentationBackground(Color(uiColor: .systemBackground))
        } else if #available(iOS 26.0, *) {
            content
        } else {
            content.presentationBackground(.regularMaterial)
        }
    }
}

// MARK: - Reusable Pieces

private struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
    }
}

private struct PlaceRow: View {
    let icon: String
    let title: String
    let subtitle: String?
    /// Fondo del icono. Solo lo llevan tus paradas y favoritos: si todo resalta, nada resalta.
    var badge: Color?
    /// Lo que se buscó: se resalta en el nombre y en las rutas (B5).
    var highlight = ""

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(badge == nil ? Color.muted : .white)
                .fixedGlyph()
                .frame(width: 32, height: 32)
                .background(badge ?? .clear, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(Self.marked(title, highlight))
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let subtitle {
                    Text(Self.marked(subtitle, highlight))
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, Space.m)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    /// Pone en negritas cada palabra buscada, sin importar acentos ni mayúsculas.
    static func marked(_ text: String, _ query: String) -> AttributedString {
        var result = AttributedString(text)
        for word in query.split(separator: " ") where word.count >= 2 {
            var searchStart = text.startIndex
            while let range = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive],
                                         range: searchStart..<text.endIndex) {
                if let attributed = Range(range, in: result) {
                    result[attributed].inlinePresentationIntent = .stronglyEmphasized
                }
                searchStart = range.upperBound
            }
        }
        return result
    }
}

/// "Viaje terminado · Deshacer". Cuenta atrás visible para que se entienda
/// que la opción desaparece.
struct UndoToast: View {
    let title: String
    var message: String?
    var window: Double = MapDashboardViewModel.undoWindow
    let undo: () -> Void

    @State private var start = Date.now

    var body: some View {
        HStack(spacing: Space.m) {
            TimelineView(.animation(minimumInterval: 0.1)) { context in
                let elapsed = context.date.timeIntervalSince(start)
                let remaining = max(0, 1 - elapsed / window)
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 3)
                    Circle().trim(from: 0, to: remaining)
                        .stroke(Color.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int(ceil(remaining * window)))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
                .fixedGlyph()
                .frame(width: 30, height: 30)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button("Deshacer", action: undo)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
        .padding(Space.m)
        .themeCard()
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
