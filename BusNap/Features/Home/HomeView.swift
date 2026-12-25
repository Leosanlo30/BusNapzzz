//
//  HomeView.swift
//  BusNap
//
//  Inicio responde una pregunta: ¿dónde te bajas? Arriba, el viaje que toca
//  ahora, a un toque; debajo, tus lugares; y el buscador para todo lo demás.
//

import SwiftUI

struct HomeView: View {
    @Bindable var viewModel: MapDashboardViewModel
    let openMap: () -> Void

    @State private var isSearching = false
    @State private var editMode = EditMode.inactive
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            List {
                if typeSize.isAccessibilitySize {
                    // El título del sistema se corta con letra muy grande; aquí baja de renglón.
                    Text(question)
                        .font(.largeTitle.weight(.bold))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .accessibilityAddTraits(.isHeader)
                }
                if let message = viewModel.errorMessage {
                    ErrorBanner(message: message, needsSettings: viewModel.errorNeedsSettings)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if viewModel.searchText.isEmpty {
                    if !isSearching { places }
                    recents
                    if !isSearching { closing }
                } else {
                    results
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Space.xl)
            .environment(\.editMode, $editMode)
            .navigationTitle(typeSize.isAccessibilitySize ? "Inicio" : question)
            .navigationBarTitleDisplayMode(typeSize.isAccessibilitySize ? .inline : .large)
            .searchable(text: $viewModel.searchText, isPresented: $isSearching,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Busca una parada o un lugar")
            .autocorrectionDisabled()
            .onSubmit(of: .search) { Task { await viewModel.performLocalSearch() } }
            .safeAreaInset(edge: .bottom) { toast }
            .animation(.busnapSpring, value: viewModel.undoableTrip)
            .animation(.busnapSpring, value: viewModel.deletedFavoriteName)
        }
        .onChange(of: viewModel.isEditingFavorites, initial: true) { _, editing in
            withAnimation { editMode = editing ? .active : .inactive }
        }
        .onChange(of: viewModel.savedFavorites.isEmpty) { _, isEmpty in
            if isEmpty { viewModel.isEditingFavorites = false }
        }
        .onChange(of: isSearching) { _, searching in
            // B9: si se cierra el buscador sin elegir, la etiqueta no queda pendiente.
            if !searching, viewModel.selectedDestination == nil { viewModel.cancelPreparedFavorite() }
        }
        .onChange(of: viewModel.favoriteSetupCompleted) { _, done in
            if done { viewModel.finishFavoriteSetup() }
        }
    }

    private var question: String {
        viewModel.pendingFavoriteSlot.map { "¿Dónde queda \($0.label)?" } ?? "¿Dónde te bajas?"
    }

    // MARK: - Tus lugares

    /// El viaje que toca: el de esta hora (B13), el más frecuente (B5) o el primero.
    private var suggested: Destination? {
        viewModel.timelyFavorite() ?? viewModel.habitualFavorite ?? viewModel.savedFavorites.first
    }

    @ViewBuilder
    private var places: some View {
        let isEditing = viewModel.isEditingFavorites
        let suggested = isEditing ? nil : suggested
        let others = viewModel.savedFavorites.filter { favorite in
            suggested.map { !favorite.isSamePlace(as: $0) } ?? true
        }

        if let suggested {
            Section {
                SuggestedTrip(name: suggested.name ?? "tu lugar",
                              icon: suggested.icon ?? "star.fill",
                              asksNow: viewModel.timelyFavorite() != nil,
                              plan: viewModel.planSummary(for: suggested),
                              open: { viewModel.selectFavorite(suggested) },
                              start: { viewModel.quickStart(suggested) })
                    .contextMenu { placeMenu(suggested) }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }

        if !others.isEmpty || !slotsToAdd.isEmpty || suggested != nil {
            Section {
                ForEach(others, id: \.self) { favorite in
                    placeRow(favorite)
                }
                .onDelete { offsets in
                    let targets = offsets.map { others[$0] }
                    withAnimation(.busnapSpring) { targets.forEach(viewModel.deleteFavorite) }
                }
                if !isEditing {
                    ForEach(slotsToAdd) { slot in addRow(slot) }
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    ListHeader("Mis lugares")
                    Spacer()
                    if !viewModel.savedFavorites.isEmpty {
                        Button(isEditing ? "Listo" : "Editar") { viewModel.isEditingFavorites.toggle() }
                            .font(.body.weight(isEditing ? .semibold : .regular))
                            .textCase(nil)
                            .frame(minHeight: 44)
                            .accessibilityHint(isEditing ? "" : "Para borrar lugares guardados")
                    }
                }
            }
        }
    }

    private func placeRow(_ favorite: Destination) -> some View {
        Button {
            viewModel.selectFavorite(favorite)
        } label: {
            DestinationRow(icon: favorite.icon ?? "star.fill", color: favorite.tripColor.color,
                           title: favorite.name ?? "Lugar guardado") {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .contextMenu { placeMenu(favorite) }
    }

    @ViewBuilder
    private func placeMenu(_ favorite: Destination) -> some View {
        Button {
            viewModel.quickStart(favorite)
        } label: {
            Label("Iniciar viaje", systemImage: "bell.fill")
        }
        Button(role: .destructive) {
            withAnimation(.busnapSpring) { viewModel.deleteFavorite(favorite) }
        } label: {
            Label("Borrar lugar", systemImage: "trash")
        }
    }

    /// Casa, Trabajo y Escuela, hasta tener tres lugares o esconderlos (B9).
    private var slotsToAdd: [MapDashboardViewModel.FavoriteSlot] {
        guard !viewModel.settings.favoriteSetupDone else { return [] }
        return viewModel.favoriteSlots.filter { $0.favorite == nil }
    }

    private func addRow(_ slot: MapDashboardViewModel.FavoriteSlot) -> some View {
        Button {
            viewModel.prepareFavorite(slot)
            isSearching = true
        } label: {
            Label("Agregar \(slot.label)", systemImage: "plus")
                .foregroundStyle(Color.link)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button("Ocultar") { withAnimation(.busnapSpring) { viewModel.finishFavoriteSetup() } }
        }
    }

    // MARK: - Recientes

    /// Lo que ya está en "Mis lugares" no se repite.
    private var otherRecents: [Destination] {
        viewModel.recentDestinations.filter { recent in
            !viewModel.savedFavorites.contains { $0.isSamePlace(as: recent) }
        }
    }

    @ViewBuilder
    private var recents: some View {
        let recent = otherRecents
        if isSearching {
            Section {
                Button {
                    isSearching = false
                    openMap()
                } label: {
                    PlaceRow(icon: "map", title: "Elegir en el mapa", tint: .link)
                }
                .buttonStyle(.plain)
            }
        }
        if !recent.isEmpty, !viewModel.isEditingFavorites {
            Section {
                ForEach(recent, id: \.self) { place in
                    Button {
                        isSearching = false
                        viewModel.updateDestination(place)
                    } label: {
                        PlaceRow(icon: "clock", title: place.name ?? "Destino")
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    offsets.map { recent[$0] }.forEach(viewModel.removeRecent)
                }
            } header: {
                ListHeader("Recientes")
            }
        }
    }

    /// Lo que cierra la pantalla: el widget, una vez, y lo que ya viajaste tranquilo.
    @ViewBuilder
    private var closing: some View {
        if viewModel.showsWidgetTip, !viewModel.isEditingFavorites {
            Section {
                WidgetTipRow(favorites: viewModel.sharedFavorites) {
                    withAnimation(.busnapSpring) { viewModel.dismissWidgetTip() }
                }
                .listRowInsets(EdgeInsets())
            }
        }
        if viewModel.settings.calmMinutes > 0, !viewModel.isEditingFavorites {
            CalmMinutesSection(total: viewModel.settings.calmMinutes)
        }
    }

    // MARK: - Resultados

    @ViewBuilder
    private var results: some View {
        let suggestions = viewModel.searchSuggestions
        if suggestions.isEmpty {
            Section {
                if viewModel.isSearching {
                    HStack(spacing: Space.m) {
                        ProgressView()
                        Text("Buscando…").foregroundStyle(Color.muted)
                    }
                    .frame(minHeight: 44)
                } else {
                    Text("Nada todavía. Toca Buscar en el teclado para ver más lugares.")
                        .foregroundStyle(Color.muted)
                        .frame(minHeight: 44)
                }
            }
        } else {
            Section {
                ForEach(suggestions) { suggestion in
                    Button {
                        isSearching = false
                        Task { await viewModel.selectSuggestion(suggestion) }
                    } label: {
                        row(for: suggestion)
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                if suggestions.contains(where: { if case .stop = $0 { true } else { false } }) {
                    // Atribución requerida por la licencia ODbL de los datos de paradas.
                    Text("Paradas © colaboradores de OpenStreetMap")
                }
            }
        }
    }

    private func row(for suggestion: SearchSuggestion) -> PlaceRow {
        switch suggestion {
        case .completion(let item):
            PlaceRow(icon: "mappin", title: item.title, subtitle: item.subtitle)
        case .place(let place):
            PlaceRow(icon: "mappin", title: place.name, subtitle: place.subtitle)
        case .favorite(let dest):
            PlaceRow(icon: dest.icon ?? "star.fill", title: dest.name ?? "Lugar guardado",
                     subtitle: "Mis lugares", tint: .link)
        case .stop(let stop):
            PlaceRow(icon: "bus.fill", title: stop.displayName, subtitle: stop.detail, tint: .link,
                     highlight: viewModel.searchText)
        case .point(let dest):
            PlaceRow(icon: "scope", title: "Bajar en este punto exacto",
                     subtitle: "\(dest.latitude), \(dest.longitude)")
        }
    }

    // MARK: - Deshacer

    /// Abajo, donde ya está el pulgar.
    @ViewBuilder
    private var toast: some View {
        Group {
            if let name = viewModel.deletedFavoriteName {
                UndoToast(title: "Borraste \(name)") {
                    withAnimation(.busnapSpring) { viewModel.undoDeleteFavorite() }
                }
                .task(id: name) {
                    try? await Task.sleep(for: .seconds(MapDashboardViewModel.undoWindow))
                    guard !Task.isCancelled else { return }
                    withAnimation(.busnapSpring) { viewModel.dismissDeletedFavorite() }
                }
            } else if viewModel.undoableTrip != nil {
                UndoToast(title: "Viaje terminado", message: "La alarma está apagada.") {
                    viewModel.undoEndTrip()
                }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }
}
