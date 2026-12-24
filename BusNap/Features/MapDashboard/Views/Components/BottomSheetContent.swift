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
                if let ended = viewModel.undoableTrip {
                    UndoToast(destinationName: ended.name ?? "tu parada") {
                        viewModel.undoEndTrip()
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
        .onChange(of: isSearchFocused) { _, focused in
            if focused { viewModel.selectedDetent = .large }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("¿Dónde te bajas?", text: $viewModel.searchText)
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
                                 subtitle: stop.detail, tint: AppConstants.Colors.primaryAccent)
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
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Mis viajes")

            LazyVStack(spacing: 0) {
                ForEach(Array(viewModel.savedFavorites.enumerated()), id: \.element) { index, favorite in
                    Button {
                        viewModel.selectFavorite(favorite)
                    } label: {
                        TimelineRow(icon: favorite.icon ?? "star.fill",
                                    color: favorite.tripColor.color,
                                    title: favorite.name ?? "Favorito",
                                    nextColor: viewModel.savedFavorites.indices.contains(index + 1)
                                        ? viewModel.savedFavorites[index + 1].tripColor.color : nil) {
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.hapticLight)
                    .contextMenu {
                        Picker("Color", selection: Binding(
                            get: { favorite.tripColor },
                            set: { viewModel.setColor($0, for: favorite) }
                        )) {
                            ForEach(TripColor.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Button(role: .destructive) {
                            viewModel.removeFavorite(favorite)
                        } label: {
                            Label("Eliminar favorito", systemImage: "trash")
                        }
                    }
                }
            }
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

        return VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                TimelineRow(icon: mode.icon, color: trip, title: travelTitle, subtitle: travelSubtitle,
                            capsuleHeight: 68, nextColor: alarm) {
                    if viewModel.isLoadingETA { ProgressView() }
                }
                TimelineRow(icon: "bell.fill", color: alarm, title: "Te despierto",
                            subtitle: "A unos \(viewModel.settings.formattedDistance(viewModel.alarmRadius)) de tu parada",
                            nextColor: arrival) {
                    TimelineTime(date: viewModel.estimatedAlarm)
                }
                TimelineRow(icon: "flag.fill", color: arrival, title: "Bajas",
                            subtitle: viewModel.destinationName) {
                    TimelineTime(date: viewModel.estimatedArrival)
                }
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
            Section("Guardar como favorito") {
                favoriteAction("Casa", icon: "house.fill")
                favoriteAction("Trabajo", icon: "briefcase.fill")
                favoriteAction("Escuela", icon: "graduationcap.fill")
                favoriteAction("Gimnasio", icon: "dumbbell.fill")
                favoriteAction("Compras", icon: "bag.fill")
                favoriteAction("Médico", icon: "cross.fill")
                favoriteAction("Otro", icon: "star.fill")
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

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint.gradient, in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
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
}

/// "Viaje terminado · Deshacer". Cuenta atrás visible para que se entienda
/// que la opción desaparece.
private struct UndoToast: View {
    let destinationName: String
    let undo: () -> Void

    @State private var start = Date.now

    var body: some View {
        HStack(spacing: 12) {
            TimelineView(.animation(minimumInterval: 0.1)) { context in
                let elapsed = context.date.timeIntervalSince(start)
                let remaining = max(0, 1 - elapsed / MapDashboardViewModel.undoWindow)
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 3)
                    Circle().trim(from: 0, to: remaining)
                        .stroke(Color.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int(ceil(remaining * MapDashboardViewModel.undoWindow)))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
                .frame(width: 30, height: 30)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("Viaje terminado")
                    .font(.subheadline.weight(.semibold))
                Text("Aquí estaré para el siguiente.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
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
