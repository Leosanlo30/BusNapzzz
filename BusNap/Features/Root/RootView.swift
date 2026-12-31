//
//  RootView.swift
//  BusNap
//
//  La estructura de la app: tres pestañas para planear y una pantalla completa
//  para el viaje. Qué se ve lo decide el estado del viaje, no la navegación.
//

import MapKit
import StoreKit
import SwiftUI

struct RootView: View {
    enum Tab: Hashable { case home, map, settings }

    @Bindable var viewModel: MapDashboardViewModel
    @Environment(\.requestReview) private var requestReview
    @State private var tab: Tab
    /// El video de la primera vez tapa todo la primera vez; lo demás espera a que termine.
    @State private var showsGuide: Bool
    /// El mapa de Mérida incluido en la app, en lugar del de Apple.
    @State private var usesOfflineMap: Bool
    /// El usuario pidió ver el mapa vivo durante el viaje.
    @State private var showsLiveMap = false
    /// Movió el mapa del viaje con los dedos: aparece el botón para centrarlo.
    @State private var isExploringMap = false
    @State private var recenter = 0

    init(viewModel: MapDashboardViewModel) {
        self.viewModel = viewModel
        var shows = StartGuide.shouldShow(viewModel.settings)
        var first = Tab.home
        #if DEBUG
        if let mode = DemoLaunch.mode {
            shows = mode == "guide"
            first = mode == "map" ? .map : mode == "settings" ? .settings : .home
        }
        #endif
        _showsGuide = State(initialValue: shows)
        _tab = State(initialValue: first)
        _usesOfflineMap = State(initialValue: Self.wantsOfflineMap(viewModel))
    }

    var body: some View {
        ZStack {
            // "Cae la noche": planear se funde con la noche del viaje en 0.5 s.
            if isGuiding {
                Color.night.ignoresSafeArea()
            } else if viewModel.isPlanning {
                tabs.transition(nightfall)
            } else {
                trip.transition(nightfall)
            }
        }
        .sheet(isPresented: preparing) {
            PrepareView(viewModel: viewModel, usesOfflineMap: usesOfflineMap)
        }
        .sheet(item: learnedQuestion) { question in
            LearnedRouteQuestion(question: question, viewModel: viewModel)
        }
        .overlay {
            if isGuiding {
                StartGuideView(settings: viewModel.settings) {
                    withAnimation(.easeInOut(duration: 0.3)) { showsGuide = false }
                    // Los permisos se piden después de la guía, no encima de ella.
                    viewModel.onAppear()
                }
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
        .onAppear { if !showsGuide { viewModel.onAppear() } }
        .task(id: Self.wantsOfflineMap(viewModel)) { await chooseMap(wantsOffline: Self.wantsOfflineMap(viewModel)) }
        .onChange(of: viewModel.isTripActive) { _, isActive in
            // Al terminar se vuelve a Inicio, donde está "Deshacer", venga de donde venga.
            if isActive { tab = .home } else { showsLiveMap = false }
        }
        .onChange(of: viewModel.wantsReview) { _, wants in
            guard wants else { return }
            Task {
                // Que primero termine de cerrarse la llegada.
                try? await Task.sleep(for: .seconds(1))
                requestReview()
                viewModel.reviewRequested()
            }
        }
    }

    /// Un viaje iniciado desde Siri o el widget no espera a la guía.
    private var isGuiding: Bool { showsGuide && viewModel.isPlanning }

    private var nightfall: AnyTransition {
        .opacity.animation(.easeInOut(duration: 0.5))
    }

    // MARK: - Planear

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView(viewModel: viewModel) { tab = .map }
                .tabItem { Label("Inicio", systemImage: "house.fill") }
                .tag(Tab.home)
            MapTab(viewModel: viewModel, usesOfflineMap: usesOfflineMap)
                .tabItem { Label("Mapa", systemImage: "map.fill") }
                .tag(Tab.map)
            SettingsView(viewModel: viewModel)
                .tabItem { Label("Ajustes", systemImage: "gearshape.fill") }
                .tag(Tab.settings)
        }
    }

    /// Elegir un destino, desde donde sea, abre la misma hoja. Cerrarla lo quita.
    private var preparing: Binding<Bool> {
        Binding {
            viewModel.tripUIState == .configuring && viewModel.isPlanning && !showsGuide
        } set: { shown in
            if !shown, viewModel.tripUIState == .configuring { viewModel.clearDestination() }
        }
    }

    /// Después de la llegada, no encima de ella. Cerrar la hoja es "Ahora no".
    private var learnedQuestion: Binding<RouteLearning.Question?> {
        Binding {
            viewModel.isPlanning && viewModel.tripUIState != .configuring && !showsGuide ? viewModel.learning.question : nil
        } set: { if $0 == nil { viewModel.learning.answered() } }
    }

    // MARK: - Viaje

    /// Caminando a la parada o esperando en ella.
    private var isOnTheWay: Bool {
        viewModel.tripStage?.kind == .walk || viewModel.tripStage?.kind == .wait
    }

    /// Durante el viaje el mapa vivo no existe hasta que se pide: no gasta GPU.
    private var trip: some View {
        ZStack {
            if showsLiveMap, !viewModel.showsWakeScreen {
                LiveMap(viewModel: viewModel, usesOfflineMap: usesOfflineMap, coveredHeight: 260,
                        recenter: recenter) { isExploringMap = $0 }
                    .transition(nightfall)
            } else {
                TripBackdrop(destination: viewModel.selectedDestination,
                             routePath: viewModel.routePath,
                             walks: viewModel.walkPaths,
                             isOnFoot: viewModel.isOnFoot,
                             userCoordinate: viewModel.userCoordinate,
                             style: viewModel.settings.mapStyle,
                             trail: viewModel.learning.trail,
                             hasArrived: viewModel.showsWakeScreen,
                             usesOfflineMap: usesOfflineMap,
                             // A pie todavía no eres el camión.
                             vehicle: isOnTheWay ? .walker : VehicleKind(viewModel.settings.travelMode),
                             focus: viewModel.tripFocus,
                             tracesRoute: viewModel.tripStep == .wait,
                             isAsleep: viewModel.tripStep == .ride && viewModel.metersToWake == nil)
                    .transition(nightfall)
            }
            TripView(viewModel: viewModel, showsLiveMap: $showsLiveMap,
                     showsRecenter: isExploringMap || !viewModel.settings.followsUserDuringTrip) { recenter += 1 }
        }
        .onChange(of: showsLiveMap) { isExploringMap = false }
    }

    // MARK: - Mapa con o sin internet

    private static func wantsOfflineMap(_ viewModel: MapDashboardViewModel) -> Bool {
        let place = viewModel.userCoordinate ?? viewModel.mapVisibleRegion?.center
        return OfflineMapPolicy.shouldUse(isOffline: viewModel.isOffline,
                                          always: viewModel.settings.alwaysUsesOfflineMap,
                                          isInsideMerida: place.map(OfflineMap.covers) ?? true)
    }

    /// Sin internet el cambio es inmediato; de regreso se espera a que la señal aguante.
    private func chooseMap(wantsOffline: Bool) async {
        if !wantsOffline, usesOfflineMap {
            try? await Task.sleep(for: OfflineMapPolicy.steadyConnection)
            guard !Task.isCancelled else { return }
        }
        usesOfflineMap = wantsOffline
    }
}
