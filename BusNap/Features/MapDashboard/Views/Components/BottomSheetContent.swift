import SwiftUI

/// Apple Maps-inspired bottom sheet.
///
/// Elegir destino y preparar el viaje. Una vez iniciado, lo sustituye `TripView`.
struct BottomSheetContent: View {
    @Bindable var viewModel: MapDashboardViewModel
    @Environment(ThemeManager.self) private var theme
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
        .fullScreenCover(isPresented: $viewModel.showSettings) {
            SettingsView(viewModel: viewModel)
                .environment(theme)
        }
    }

    // MARK: - Initial State (Search)

    private var initialState: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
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
                        .foregroundStyle(.secondary)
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

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField(viewModel.pendingFavoriteSlot.map { "¿Dónde queda \($0.label)?" } ?? "¿Dónde te bajas?",
                      text: $viewModel.searchText)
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
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Borrar búsqueda")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(12)
        .themeCard(cornerRadius: 14)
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
                        PlaceRow(icon: "mappin.circle.fill", title: item.title,
                                 subtitle: item.subtitle.isEmpty ? nil : item.subtitle, tint: .red)
                    case .place(let place):
                        PlaceRow(icon: "mappin.circle.fill", title: place.name,
                                 subtitle: place.subtitle.isEmpty ? nil : place.subtitle, tint: .red)
                    case .favorite(let dest):
                        PlaceRow(icon: dest.icon ?? "star.fill", title: dest.name ?? "Favorito",
                                 subtitle: "Favorito", tint: .yellow)
                    case .stop(let stop):
                        PlaceRow(icon: "bus.fill", title: stop.displayName,
                                 subtitle: stop.detail, tint: AppConstants.Colors.primaryAccent,
                                 highlight: viewModel.searchText)
                    case .point(let dest):
                        PlaceRow(icon: "scope", title: "Bajar en este punto exacto",
                                 subtitle: "\(dest.latitude), \(dest.longitude)", tint: .red)
                    }
                }
                .buttonStyle(.hapticLight)

                if suggestion.id != viewModel.searchSuggestions.last?.id {
                    Divider().padding(.leading, 52)
                }
            }
        }
        .padding(.vertical, 4)
        .themeCard(cornerRadius: 14)
        .overlay(alignment: .bottomLeading) {
            if hasStopSuggestions {
                // Atribución requerida por la licencia ODbL de los datos de paradas.
                Text("Paradas © colaboradores de OpenStreetMap")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
        return VStack(alignment: .leading, spacing: 14) {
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
                HStack(spacing: 14) {
                    Image(systemName: favorite.icon ?? "star.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 32)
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
                            .foregroundStyle(.red)
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Color.red.opacity(0.12), in: Capsule())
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
        VStack(alignment: .leading, spacing: 14) {
            if let habitual {
                habitualTrip(habitual, asksNow: asksNow)
                    .padding(.bottom, others.isEmpty ? 0 : 8)
            }

            LazyVStack(spacing: 0) {
                ForEach(Array(others.enumerated()), id: \.element) { index, favorite in
                    Button {
                        viewModel.selectFavorite(favorite)
                    } label: {
                        TimelineRow(icon: favorite.icon ?? "star.fill",
                                    color: favorite.tripColor.color,
                                    title: favorite.name ?? "Favorito",
                                    subtitle: viewModel.planSummary(for: favorite),
                                    nextColor: others.indices.contains(index + 1)
                                        ? others[index + 1].tripColor.color : nil) {
                            // Lugar de "Iniciar", que va encima para no anidar botones.
                            Color.clear.frame(width: 84, height: 44)
                        }
                    }
                    .buttonStyle(.hapticLight)
                    .overlay(alignment: .topTrailing) {
                        startButton(for: favorite)
                            .padding(.top, 4)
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
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                viewModel.selectFavorite(favorite)
            } label: {
                TimelineRow(icon: favorite.icon ?? "star.fill", color: favorite.tripColor.color,
                            title: asksNow ? "¿Vas a \(name)?" : name, subtitle: viewModel.planSummary(for: favorite)) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("Cambiar el viaje a \(name)")
                }
            }
            .buttonStyle(.hapticLight)
            .contextMenu { favoriteMenu(favorite) }

            Button {
                viewModel.quickStart(favorite)
            } label: {
                Text("Iniciar viaje a \(name)")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(favorite.tripColor.color, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.hapticLight)
        }
    }

    /// "Iniciar": arranca con lo que la app recuerda de ese lugar (B5).
    private func startButton(for favorite: Destination) -> some View {
        Button {
            viewModel.quickStart(favorite)
        } label: {
            Text("Iniciar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 56)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(favorite.tripColor.color, in: Capsule())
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
        VStack(alignment: .leading, spacing: 12) {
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
                                 subtitle: nil, tint: .secondary)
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
                        Divider().padding(.leading, 52)
                    }
                }
            }
            .padding(.vertical, 4)
            .themeCard(cornerRadius: 14)
        }
    }

    private var emptyHint: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.tap")
                .font(.title2)
                .foregroundStyle(AppConstants.Colors.primaryAccent)
            Text("Busca tu parada o toca el mapa en el punto donde quieres bajar.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard(cornerRadius: 14)
    }

    // MARK: - Configuring State

    private var configuringState: some View {
        // El aviso y el botón van fuera del scroll: siempre visibles.
        VStack(spacing: 12) {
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
                }
            }

            LeadTimePickerView(viewModel: viewModel)

            AlarmModePickerView(settings: viewModel.settings)

            PrimaryButton(title: "Iniciar viaje", icon: "bell.and.waves.left.and.right.fill") {
                isNameFocused = false
                viewModel.confirmDestinationName()
                viewModel.activateTrip()
            }
            .disabled(viewModel.selectedDestination == nil)
            .opacity(viewModel.selectedDestination == nil ? 0.5 : 1.0)
        }
        .onAppear { isSaved = viewModel.isCurrentDestinationFavorite() }
        .onChange(of: viewModel.selectedDestination) { _, _ in
            isSaved = viewModel.isCurrentDestinationFavorite()
        }
    }

    /// Selector "¿Cómo viajas?": recalcula la ruta y el radio de alarma.
    private var travelModePicker: some View {
        HStack(spacing: 8) {
            ForEach(TravelMode.allCases) { mode in
                let isSelected = viewModel.settings.travelMode == mode
                Button {
                    viewModel.updateTravelMode(mode)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: mode.icon)
                            .font(.body.weight(.semibold))
                        Text(mode.shortLabel)
                            .font(.caption.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Color(UIColor.systemBackground) : Color.primary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(Color(UIColor.label)) : AnyShapeStyle(Color.clear))
                    }
                    .innerClearContainer(cornerRadius: 12)
                }
                .buttonStyle(.hapticLight)
                .accessibilityLabel(mode.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .animation(.busnapSpring, value: isSelected)
            }
        }
    }

    /// El viaje como línea de tiempo: viajas, te despierto y bajas.
    private var routeSummary: some View {
        let mode = viewModel.settings.travelMode
        let trip = TripColor.coral.color, alarm = TripColor.ambar.color, arrival = TripColor.verde.color

        let journey = mode == .transit ? viewModel.selectedJourney : nil

        return VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                if let journey {
                    // Qué camión tomar y dónde: una fila por camión, con su número y color.
                    ForEach(Array(journey.legs.enumerated()), id: \.element.id) { index, leg in
                        let next = index + 1 < journey.legs.count ? Color(routeHex: journey.legs[index + 1].route.color) : alarm
                        TimelineRow(icon: mode.icon, color: Color(routeHex: leg.route.color),
                                    title: index == 0 ? "Toma la \(leg.route.name)" : "Cambia a la \(leg.route.name)",
                                    subtitle: boardingLine(leg, first: index == 0),
                                    capsuleHeight: 60, nextColor: next,
                                    label: leg.route.name, labelColor: Color(routeHex: leg.route.textColor)) {
                            if index == 0, viewModel.isLoadingETA { ProgressView() }
                        }
                    }
                } else {
                    TimelineRow(icon: mode.icon, color: trip, title: travelTitle, subtitle: travelSubtitle,
                                capsuleHeight: 68, nextColor: alarm) {
                        if viewModel.isLoadingETA { ProgressView() }
                    }
                }
                TimelineRow(icon: "bell.fill", color: alarm, title: "Te despierto",
                            subtitle: "A unos \(viewModel.settings.formattedDistance(viewModel.alarmRadius)) de tu parada",
                            nextColor: arrival) {
                    TimelineTime(date: viewModel.estimatedAlarm)
                }
                TimelineRow(icon: "flag.fill", color: arrival, title: "Bajas",
                            subtitle: journey.map { alightingLine($0.last) } ?? viewModel.destinationName) {
                    TimelineTime(date: viewModel.estimatedArrival)
                }
            }

            if mode == .transit {
                journeyChoices
            }

            if viewModel.isETAApproximate, viewModel.simulatedETA != nil {
                Label("Tiempo estimado por distancia: aquí no hay horarios.",
                      systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                HStack(spacing: 8) {
                    Text("Otras rutas")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(viewModel.journeys) { option in
                        let isSelected = option == viewModel.selectedJourney
                        Button {
                            viewModel.chooseJourney(option)
                        } label: {
                            HStack(spacing: 4) {
                                ForEach(option.legs) { leg in
                                    RouteBadge(route: leg.route, font: .footnote.weight(.heavy))
                                }
                            }
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .background {
                                Capsule().strokeBorder(isSelected ? Color.primary : Color.secondary.opacity(0.3),
                                                       lineWidth: isSelected ? 2 : 1)
                            }
                        }
                        .buttonStyle(.hapticLight)
                        .accessibilityLabel("Tomar \(option.routeNames)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        } else if viewModel.hasSearchedJourneys, viewModel.journeys.isEmpty {
            Label("No hay ruta del Va y Ven con paradas a menos de 500 m de ti y de tu destino. Te aviso igual al llegar.",
                  systemImage: "bus")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var travelTitle: String {
        if let eta = viewModel.simulatedETA { return "Viajas \(formattedMinutes(eta))" }
        return viewModel.isLoadingETA ? "Calculando ruta…" : "Tu viaje"
    }

    private var travelSubtitle: String? {
        viewModel.routeDistance.map { "\(viewModel.settings.formattedDistance($0)) desde aquí" }
    }

    private var cancelPinButton: some View {
        Button {
            viewModel.clearDestination()
        } label: {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .sheetCircleControl()
        }
        .buttonStyle(.hapticLight)
        .accessibilityLabel("Quitar destino")
    }

    private var destinationNameField: some View {
        HStack(spacing: 10) {
            Image(systemName: "mappin.and.ellipse")
                .foregroundStyle(.red)
            TextField("Nombre del destino", text: $viewModel.destinationName)
                .fontWeight(.semibold)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit { viewModel.confirmDestinationName() }
        }
        .padding(12)
        .themeCard(cornerRadius: 14)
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
                .foregroundStyle(isSaved ? .yellow : AppConstants.Colors.primaryAccent)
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

/// En Liquid Glass no se pone fondo propio: iOS 26 ya dibuja la hoja con su
/// vidrio nativo; en iOS 17–25 se usa material translúcido. En Claro y Oscuro
/// se usa un color sólido, sin desenfoque.
private struct SheetBackgroundModifier: ViewModifier {
    @Environment(ThemeManager.self) private var theme

    func body(content: Content) -> some View {
        if theme.mode == .liquidGlass {
            if #available(iOS 26.0, *) {
                content
            } else {
                content.presentationBackground(.regularMaterial)
            }
        } else {
            content.presentationBackground(Color(UIColor.systemBackground))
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
    let tint: Color
    /// Lo que se buscó: se resalta en el nombre y en las rutas (B5).
    var highlight = ""

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint.gradient, in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(Self.marked(title, highlight))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let subtitle {
                    Text(Self.marked(subtitle, highlight))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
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
        HStack(spacing: 12) {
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
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button("Deshacer", action: undo)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
        .padding(12)
        .themeCard(cornerRadius: 18)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
