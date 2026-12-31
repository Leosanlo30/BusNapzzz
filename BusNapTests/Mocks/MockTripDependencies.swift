//
//  MockTripDependencies.swift
//  BusNapTests
//

import Foundation
import CoreLocation
import MapKit
@testable import BusNap

@MainActor
final class MockGeofenceMonitor: GeofenceMonitoring {
    var onRegionEntered: ((String) -> Void)?
    private(set) var monitoredIdentifier: String?
    private(set) var monitoredRadius: CLLocationDistance?
    private(set) var stopCount = 0

    func startMonitoring(destination: Destination, radius: CLLocationDistance, identifier: String) {
        monitoredIdentifier = identifier
        monitoredRadius = radius
    }

    func stopMonitoring() {
        monitoredIdentifier = nil
        stopCount += 1
    }

    /// Simula que el sistema operativo avisa de la entrada en la región.
    func simulateEntry(identifier: String? = nil) {
        guard let id = identifier ?? monitoredIdentifier else { return }
        onRegionEntered?(id)
    }
}

final class MockNotificationScheduler: NotificationScheduling, @unchecked Sendable {
    var status: NotificationPermission = .notDetermined
    var grantOnRequest = true
    private(set) var requestCount = 0
    private(set) var scheduledCount = 0
    /// Tono del último aviso; `nil` = aviso sin sonido.
    private(set) var lastSoundName: String?
    private(set) var stopRequestCount = 0
    private(set) var lastStopRequestPlaysSound: Bool?
    private(set) var backupPending = false
    private(set) var lastBackupDelay: TimeInterval?
    private(set) var lastBackupSoundName: String?
    private(set) var gpsLostNoticeCount = 0

    func requestAuthorization() async throws -> Bool {
        requestCount += 1
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }

    func authorizationStatus() async -> NotificationPermission { status }

    func scheduleWakeUpAlarm(title: String, body: String, soundName: String?) async throws {
        scheduledCount += 1
        lastSoundName = soundName
    }

    func scheduleStopRequest(title: String, body: String, playsSound: Bool) async throws {
        stopRequestCount += 1
        lastStopRequestPlaysSound = playsSound
    }

    func scheduleBackupAlarm(title: String, body: String, soundName: String?, after delay: TimeInterval) async throws {
        backupPending = true
        lastBackupDelay = delay
        lastBackupSoundName = soundName
    }

    func cancelBackupAlarm() {
        backupPending = false
    }

    func scheduleGPSLostNotice(title: String, body: String) async throws {
        gpsLostNoticeCount += 1
    }

    func removeGPSLostNotice() {}

    func cancelPendingAlarms() {}
}

/// Situación del teléfono al llegar. Por defecto bloqueado: alarma completa,
/// como antes de B17.
@MainActor
final class MockAlarmSituation: AlarmSituationProviding {
    var current: AlarmSituation = .phoneLocked
    func currentSituation() -> AlarmSituation { current }
}

@MainActor
final class MockAlarmPlayer: AlarmPlaying {
    private(set) var playCount = 0
    private(set) var vibrateOnlyCount = 0
    private(set) var nudgeCount = 0
    private(set) var lastVibrate: Bool?
    private(set) var lastSound: String?
    private(set) var isPlaying = false

    func prepare() {}

    func playAlarm(soundName: String, vibrate: Bool) {
        playCount += 1
        lastSound = soundName
        lastVibrate = vibrate
        isPlaying = true
    }

    func nudge() {
        nudgeCount += 1
    }

    private(set) var chimeCount = 0
    func playArrivalChime() {
        chimeCount += 1
    }

    private(set) var ticketPrintCount = 0
    func playTicketPrint() {
        ticketPrintCount += 1
    }

    func vibrateOnly() {
        vibrateOnlyCount += 1
        isPlaying = true
    }

    func stopAlarm() {
        isPlaying = false
    }
}

final class InMemoryActiveTripStore: ActiveTripStoring {
    var trip: ActiveTrip?

    init(trip: ActiveTrip? = nil) {
        self.trip = trip
    }

    func load() -> ActiveTrip? { trip }
    func save(_ trip: ActiveTrip) { self.trip = trip }
    func clear() { trip = nil }
}

final class InMemoryArrivalFeedbackStore: ArrivalFeedbackStoring {
    private var records: [String: PlaceFeedback] = [:]

    func record(for destination: Destination) -> PlaceFeedback {
        records[PlaceFeedback.key(for: destination)] ?? PlaceFeedback()
    }

    func save(_ record: PlaceFeedback, for destination: Destination) {
        records[PlaceFeedback.key(for: destination)] = record
    }
}

final class InMemoryTripHistory: TripHistoryStoring {
    private var starts: [String: [Date]] = [:]

    func starts(for destination: Destination) -> [Date] {
        starts[PlaceFeedback.key(for: destination)] ?? []
    }

    func recordStart(_ date: Date, for destination: Destination) {
        starts[PlaceFeedback.key(for: destination), default: []].append(date)
    }
}

final class InMemoryTripLog: TripLogStoring {
    var trips: [FinishedTrip] = []
    func load() -> [FinishedTrip] { trips }
    func save(_ trips: [FinishedTrip]) { self.trips = trips }
}

final class InMemoryLearnedRoutes: LearnedRouteStoring {
    var routes: [LearnedRoute] = []
    var trace: TraceInProgress?
    func loadRoutes() -> [LearnedRoute] { routes }
    func saveRoutes(_ routes: [LearnedRoute]) { self.routes = routes }
    func loadTrace() -> TraceInProgress? { trace }
    func saveTrace(_ trace: TraceInProgress?) { self.trace = trace }
}

@MainActor
final class MockPlaceSearch: PlaceSearching {
    var suggestions: [PlaceSuggestion] = []
    var results: [PlaceResult] = []

    func updateQuery(_ query: String, region: MKCoordinateRegion?) {}
    func search(_ query: String, region: MKCoordinateRegion?) async throws -> [PlaceResult] { results }
    func resolve(_ suggestion: PlaceSuggestion) async throws -> PlaceResult? { nil }
    func name(for coordinate: CLLocationCoordinate2D) async -> String? { nil }
}

final class MockStopDirectory: StopSearching, @unchecked Sendable {
    var results: [BusStop] = []
    var nearest: BusStop?
    var regionResults: [BusStop] = []

    func stops(inLatitudes latitudes: ClosedRange<Double>, longitudes: ClosedRange<Double>) async -> [BusStop] {
        regionResults.filter { latitudes.contains($0.latitude) && longitudes.contains($0.longitude) }
    }

    func stops(matching query: String, near latitude: Double?, _ longitude: Double?, limit: Int) async -> [BusStop] { results }
    func nearestStop(toLatitude latitude: Double, longitude: Double, within meters: Double) async -> BusStop? { nearest }
}

final class MockPreferencesStore: UserPreferencesStoring, @unchecked Sendable {
    var memoryStorage: AlertLeadTime = .fiveMinutes
    var favoriteStorage: [Destination] = []
    var recentStorage: [Destination] = []

    func saveLeadTime(_ time: AlertLeadTime) { memoryStorage = time }
    func loadLeadTime() -> AlertLeadTime { memoryStorage }
    func saveFavorites(_ favorites: [Destination]) { favoriteStorage = favorites }
    func loadFavorites() -> [Destination] { favoriteStorage }
    func saveRecents(_ recents: [Destination]) { recentStorage = recents }
    func loadRecents() -> [Destination] { recentStorage }
}

// MARK: - Factory

/// Construye objetos bajo prueba sin tocar hardware, UserDefaults reales ni audio.
@MainActor
struct TestEnvironment {
    let location: MockLocationManager
    let geofence = MockGeofenceMonitor()
    let notifications = MockNotificationScheduler()
    let alarm = MockAlarmPlayer()
    let situation = MockAlarmSituation()
    let tripStore: InMemoryActiveTripStore
    let preferences = MockPreferencesStore()
    let network = MockNetworkMonitor()
    let search = MockPlaceSearch()
    let stops = MockStopDirectory()
    let arrivalFeedback = InMemoryArrivalFeedbackStore()
    let tripHistory = InMemoryTripHistory()
    let tripLog = InMemoryTripLog()
    let learnedRoutes = InMemoryLearnedRoutes()
    let settings = AppSettings(defaults: UserDefaults(suiteName: "BusNapTests.\(UUID().uuidString)")!)

    init(permission: LocationPermissionState = .authorizedAlways, storedTrip: ActiveTrip? = nil) {
        location = MockLocationManager(initialState: permission)
        tripStore = InMemoryActiveTripStore(trip: storedTrip)
    }

    func makeEngine(silentEscalationDelay: Duration = TripEngine.silentEscalationDelay,
                    stopRequestTimeout: Duration = TripEngine.stopRequestTimeout) -> TripEngine {
        TripEngine(geofenceMonitor: geofence, notificationManager: notifications,
                   alarmPlayer: alarm, store: tripStore, situationProvider: situation,
                   silentEscalationDelay: silentEscalationDelay,
                   stopRequestTimeout: stopRequestTimeout)
    }

    func makeViewModel(routeEstimator: MockRouteEstimator = MockRouteEstimator(),
                       gpsLostTimeout: Duration = MapDashboardViewModel.gpsLostTimeout,
                       overshootWindow: Duration = MapDashboardViewModel.overshootWindow,
                       locationManager: LocationManaging? = nil,
                       transitPlanner: TransitPlanning? = nil) -> MapDashboardViewModel {
        MapDashboardViewModel(
            routeEstimator: routeEstimator,
            preferencesStore: preferences,
            networkMonitor: network,
            locationManager: locationManager ?? location,
            tripEngine: makeEngine(),
            placeSearch: search,
            stopDirectory: stops,
            settings: settings,
            arrivalFeedback: arrivalFeedback,
            tripHistory: tripHistory,
            tripLog: tripLog,
            gpsLostTimeout: gpsLostTimeout,
            overshootWindow: overshootWindow,
            transitPlanner: transitPlanner ?? TransitDirectory(network: TransitFixture.empty),
            learnedRoutes: learnedRoutes
        )
    }
}

/// Espera activa hasta que se cumpla la condición (evita `sleep` fijos frágiles).
///
/// Termina en cuanto se cumple; el límite solo se agota si de verdad falla. Es
/// amplio porque en GitHub el hilo principal llega a estar ocupado varios segundos.
@MainActor
func waitUntil(timeout: Duration = .seconds(30), _ condition: @MainActor () -> Bool) async {
    let deadline = ContinuousClock.now + timeout
    while !condition() && ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
}
