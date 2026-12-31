//
//  HomeView.swift
//  BusNap
//
//  Inicio responde una pregunta: ¿a dónde vas? Arriba, el viaje que toca
//  ahora, a un toque; debajo, tus lugares; y el buscador para todo lo demás.
//

import SwiftUI

struct HomeView: View {
    @Bindable var viewModel: MapDashboardViewModel
    let openMap: () -> Void

    @State private var isSearching = false
    @State private var showsAllRecents = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            List {
                Group {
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
                        if !isSearching {
                            if !viewModel.isEditingFavorites { LearnedRoutesSection(viewModel: viewModel) }
                            closing
                        }
                    } else {
                        results
                    }
                }
                .listRowBackground(Color.surface)
            }
            .onGround()
            .listStyle(.insetGrouped)
            .listSectionSpacing(Space.xl)
            .environment(\.editMode, .constant(viewModel.isEditingFavorites ? .active : .inactive))
            .navigationTitle(typeSize.isAccessibilitySize ? String(localized: "Inicio") : question)
            .navigationBarTitleDisplayMode(typeSize.isAccessibilitySize ? .inline : .large)
            .searchable(text: $viewModel.searchText, isPresented: $isSearching,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Busca una parada o un lugar")
            .toolbar { BrandToolbarItem() }
            .autocorrectionDisabled()
            .onSubmit(of: .search) { Task { await viewModel.performLocalSearch() } }
            .safeAreaInset(edge: .bottom) { toast }
            // Editar y borrar se mueven igual en toda la pantalla, venga el cambio de donde venga.
            .animation(.busnapSpring, value: viewModel.isEditingFavorites)
            .animation(.busnapSpring, value: viewModel.savedFavorites)
            .animation(.busnapSpring, value: viewModel.recentDestinations)
            .animation(.busnapSpring, value: viewModel.learning.routes.map(\.id))
            .animation(.busnapSpring, value: viewModel.undoableTrip)
            .animation(.busnapSpring, value: viewModel.deletedFavoriteName)
            .animation(.busnapSpring, value: viewModel.starredRecent)
            .animation(.busnapSpring, value: viewModel.clearedRecents)
        }
        .task(id: viewModel.recentDestinations) { await viewModel.loadRecentStops() }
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
        viewModel.pendingFavoriteSlot.map { String(localized: "¿Dónde queda \($0.label)?") } ?? String(localized: "¿A dónde vas?")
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
                SuggestedTrip(name: suggested.name ?? String(localized: "tu lugar"),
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
                .onDelete { offsets in delete(offsets.map { others[$0] }, with: viewModel.deleteFavorite) }
                if !isEditing {
                    ForEach(slotsToAdd) { slot in addRow(slot) }
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    ListHeader(String(localized: "Mis lugares"))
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

    /// Todo lo que se borra en Inicio sale con el mismo movimiento.
    private func delete(_ places: [Destination], with remove: (Destination) -> Void) {
        withAnimation(.busnapSpring) { places.forEach(remove) }
    }

    private func placeRow(_ favorite: Destination) -> some View {
        Button {
            viewModel.selectFavorite(favorite)
        } label: {
            DestinationRow(icon: favorite.icon ?? "star.fill", color: favorite.tripColor.color,
                           title: favorite.name ?? String(localized: "Lugar guardado")) {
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
            delete([favorite], with: viewModel.deleteFavorite)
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

    /// Los tres más nuevos bastan; el resto, con un toque.
    private static let shortList = 3

    @ViewBuilder
    private var recents: some View {
        let places = viewModel.recentPlaces
        if isSearching {
            Section {
                Button {
                    isSearching = false
                    openMap()
                } label: {
                    PlaceRow(icon: "map", title: String(localized: "Elegir en el mapa"), tint: .link)
                }
                .buttonStyle(.plain)
            }
        }
        if !viewModel.isEditingFavorites {
            // Al buscar es una sola lista: ahí se viene a repetir, no a organizar.
            let frequent = isSearching ? [] : Array(places.filter(\.isFrequent)
                .sorted { $0.visits > $1.visits }.prefix(Self.shortList))
            let others = places.filter { !frequent.contains($0) }
            if !frequent.isEmpty { frequentSection(frequent) }
            if !others.isEmpty {
                recentSection(others, title: frequent.isEmpty ? String(localized: "Recientes") : String(localized: "Otros recientes"),
                              keeping: frequent.map(\.destination))
            }
        }
    }

    private func frequentSection(_ places: [RecentPlace]) -> some View {
        Section {
            ForEach(places) { place in
                HStack(spacing: Space.s) {
                    placeButton(place, subtitle: place.visitsLine)
                    if viewModel.canAddFavorite {
                        Button {
                            withAnimation(.busnapSpring) { viewModel.starRecent(place.destination) }
                        } label: {
                            Image(systemName: "star")
                                .font(.title3)
                                .foregroundStyle(Color.link)
                                .fixedGlyph()
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Guardar \(place.title) en Mis lugares")
                    }
                }
            }
            .onDelete { offsets in delete(offsets.map { places[$0].destination }, with: viewModel.removeRecent) }
        } header: {
            ListHeader(String(localized: "Vas seguido"))
        } footer: {
            if viewModel.canAddFavorite { Text("La estrella lo guarda en Mis lugares.") }
        }
    }

    private func recentSection(_ places: [RecentPlace], title: String, keeping kept: [Destination]) -> some View {
        let showsAll = isSearching || showsAllRecents || places.count <= Self.shortList + 1
        let shown = showsAll ? places : Array(places.prefix(Self.shortList))
        return Section {
            ForEach(shown) { place in placeButton(place, subtitle: place.subtitle) }
                .onDelete { offsets in delete(offsets.map { shown[$0].destination }, with: viewModel.removeRecent) }
            if !showsAll {
                Button("Ver todos") { withAnimation(.busnapSpring) { showsAllRecents = true } }
                    .foregroundStyle(Color.link)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                ListHeader(title)
                Spacer()
                Button("Borrar") {
                    withAnimation(.busnapSpring) { viewModel.clearRecents(keeping: kept) }
                }
                .font(.body)
                .textCase(nil)
                .frame(minHeight: 44)
                .accessibilityLabel("Borrar \(title.lowercased())")
            }
        }
    }

    private func placeButton(_ place: RecentPlace, subtitle: String) -> some View {
        Button {
            isSearching = false
            viewModel.updateDestination(place.destination)
        } label: {
            PlaceRow(icon: place.icon, title: place.title, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }

    /// Lo que cierra la pantalla: el widget, una vez, y tu semana.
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
        if let week = viewModel.week, !viewModel.isEditingFavorites {
            Section {
                TripWeekCard(week: week)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } header: {
                ListHeader(week.title)
            }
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
                    Text("Toca Buscar para ver más lugares.")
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
            PlaceRow(icon: dest.icon ?? "star.fill", title: dest.name ?? String(localized: "Lugar guardado"),
                     subtitle: String(localized: "Mis lugares"), tint: .link)
        case .stop(let stop):
            PlaceRow(icon: "bus.fill", title: stop.displayName, subtitle: stop.detail, tint: .link,
                     highlight: viewModel.searchText)
        case .point(let dest):
            PlaceRow(icon: "scope", title: String(localized: "Bajar en este punto exacto"),
                     subtitle: "\(dest.latitude), \(dest.longitude)")
        }
    }

    // MARK: - Deshacer

    /// Abajo, donde ya está el pulgar.
    @ViewBuilder
    private var toast: some View {
        Group {
            if let name = viewModel.deletedFavoriteName {
                UndoToast(title: String(localized: "Borraste \(name)")) {
                    withAnimation(.busnapSpring) { viewModel.undoDeleteFavorite() }
                }
                .task(id: name) {
                    try? await Task.sleep(for: .seconds(MapDashboardViewModel.undoWindow))
                    guard !Task.isCancelled else { return }
                    withAnimation(.busnapSpring) { viewModel.dismissDeletedFavorite() }
                }
            } else if let starred = viewModel.starredRecent {
                UndoToast(title: String(localized: "\(starred.name ?? String(localized: "El lugar")) ya está en Mis lugares")) {
                    withAnimation(.busnapSpring) { viewModel.undoStarRecent() }
                }
                .task(id: starred) {
                    try? await Task.sleep(for: .seconds(MapDashboardViewModel.undoWindow))
                    guard !Task.isCancelled else { return }
                    withAnimation(.busnapSpring) { viewModel.dismissStarredRecent() }
                }
            } else if let cleared = viewModel.clearedRecents {
                UndoToast(title: String(localized: "Borraste tus recientes")) {
                    withAnimation(.busnapSpring) { viewModel.undoClearRecents() }
                }
                .task(id: cleared) {
                    try? await Task.sleep(for: .seconds(MapDashboardViewModel.undoWindow))
                    guard !Task.isCancelled else { return }
                    withAnimation(.busnapSpring) { viewModel.dismissClearedRecents() }
                }
            } else if viewModel.undoableTrip != nil {
                UndoToast(title: String(localized: "Viaje terminado"), message: String(localized: "La alarma está apagada.")) {
                    viewModel.undoEndTrip()
                }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }
}
