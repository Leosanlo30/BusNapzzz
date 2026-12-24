//
//  TripEngine.swift
//  BusNap
//
//  Created by Leonardo Ariel San Martin Lopez  on 10/07/26.
//

import OSLog
import Foundation
import CoreLocation
import Observation

/// Máquina de estados del viaje y despachador de la alarma.
///
/// ```
///  idle ──updateDestination──▶ configured ──startTrip──▶ monitoring
///   ▲                              ▲                        │
///   └──────── cancelTrip ──────────┴── updateDestination ───┤
///                                                           │ geocerca o < 100 m
///                                                           ▼
///                                                     alarmTriggered
/// ```
///
/// Hay dos disparadores de llegada, y solo el primero cuenta:
/// - **Geocerca** (radio = tiempo de aviso × velocidad estimada): la vigila iOS
///   aunque la app esté suspendida o terminada.
/// - **Umbral de 100 m** desde el GPS adaptativo, por si la geocerca se retrasa.
///
/// El viaje activo se persiste en `ActiveTripStoring` para sobrevivir a que iOS
/// termine la app y la relance en segundo plano al cruzar la geocerca.
@MainActor
@Observable
final class TripEngine {

    // MARK: - Estado Público

    private(set) var state: TripState = .idle
    private(set) var currentDestination: Destination?
    private(set) var activeTrip: ActiveTrip?
    /// El viaje que disparó la alarma, para la llegada (B1). Se borra al empezar otro.
    private(set) var alarmedTrip: ActiveTrip?
    /// Hora del aviso de respaldo (B19), si hay uno programado.
    private(set) var safetyNetDate: Date?

    /// Se invoca cuando la alarma se dispara, venga de la geocerca o del GPS.
    @ObservationIgnored var onAlarmTriggered: (() -> Void)?

    // MARK: - Constantes

    /// Velocidad media estimada de un autobús urbano (m/s ≈ 20 km/h).
    static let estimatedBusSpeed: CLLocationSpeed = TravelMode.transit.averageSpeed
    /// Radio mínimo de la geocerca en vehículo: por debajo, iOS la dispara con poca fiabilidad.
    static let minimumAlarmRadius: CLLocationDistance = TravelMode.transit.minimumAlarmRadius
    /// Un viaje más largo que esto se considera abandonado al restaurar.
    static let maxTripDuration: TimeInterval = 4 * 3600
    /// Tiempo sin respuesta tras el que la alarma silenciosa empieza a sonar.
    nonisolated static let silentEscalationDelay: Duration = .seconds(60)
    /// Tiempo para responder a "Pide tu parada" antes de la alarma completa.
    nonisolated static let stopRequestTimeout: Duration = .seconds(30)

    /// B19: el respaldo suena a la llegada estimada más un 50 %, nunca antes de 10 min.
    nonisolated static func safetyNetDelay(forExpectedTravelTime eta: TimeInterval) -> TimeInterval {
        max(600, eta * 1.5)
    }

    /// Lo que se dice al perder el GPS, en la pantalla y en el aviso.
    static func gpsLostMessage(backupAt date: Date?) -> String {
        guard let date else { return "Fíjate en tu parada." }
        return "Fíjate en tu parada. A las \(date.formatted(date: .omitted, time: .shortened)) suena un aviso de respaldo."
    }

    /// Radio de la zona de alarma para un tiempo de aviso dado.
    static func alarmRadius(forLeadTimeMinutes minutes: Int, mode: TravelMode = .transit) -> CLLocationDistance {
        max(mode.minimumAlarmRadius, Double(minutes * 60) * mode.averageSpeed)
    }

    var isMonitoring: Bool { state == .monitoring || state == .criticalZone }

    // MARK: - Dependencias

    @ObservationIgnored private let geofenceMonitor: GeofenceMonitoring
    @ObservationIgnored private let notificationManager: NotificationScheduling
    @ObservationIgnored private let alarmPlayer: AlarmPlaying
    @ObservationIgnored private let store: ActiveTripStoring
    @ObservationIgnored private let situationProvider: AlarmSituationProviding
    @ObservationIgnored private let silentEscalationDelay: Duration
    @ObservationIgnored private let stopRequestTimeout: Duration
    /// Lo que pasa si nadie responde: la alarma completa tras "Pide tu parada",
    /// o el tono tras la alarma silenciosa. Responder o cambiar de viaje lo cancela.
    @ObservationIgnored private var followUpTask: Task<Void, Never>?

    // MARK: - Inicialización

    init(geofenceMonitor: GeofenceMonitoring? = nil,
         notificationManager: NotificationScheduling? = nil,
         alarmPlayer: AlarmPlaying? = nil,
         store: ActiveTripStoring? = nil,
         situationProvider: AlarmSituationProviding? = nil,
         silentEscalationDelay: Duration = TripEngine.silentEscalationDelay,
         stopRequestTimeout: Duration = TripEngine.stopRequestTimeout) {
        self.situationProvider = situationProvider ?? SystemAlarmSituation()
        self.silentEscalationDelay = silentEscalationDelay
        self.stopRequestTimeout = stopRequestTimeout
        self.geofenceMonitor = geofenceMonitor ?? GeofenceMonitor()
        self.notificationManager = notificationManager ?? NotificationManager()
        self.alarmPlayer = alarmPlayer ?? AudioManager.shared
        self.store = store ?? UserDefaultsActiveTripStore()

        self.geofenceMonitor.onRegionEntered = { [weak self] identifier in
            self?.handleRegionEntered(identifier)
        }
        restoreOrPurge()
    }

    /// Si iOS relanzó la app con un viaje en curso, lo recupera.
    /// Si no hay viaje válido, purga geocercas huérfanas de sesiones anteriores.
    private func restoreOrPurge() {
        guard let trip = store.load(),
              Date.now.timeIntervalSince(trip.startedAt) < Self.maxTripDuration else {
            store.clear()
            geofenceMonitor.stopMonitoring()
            return
        }
        activeTrip = trip
        currentDestination = trip.destination
        state = .monitoring // la geocerca sigue registrada en el sistema
        Log.trip.info("Viaje restaurado tras relanzamiento")
    }

    // MARK: - Ciclo de Vida

    func startTrip(to destination: Destination, leadTime: AlertLeadTime,
                   soundName: String = "alarm", vibrate: Bool = true, mode: TravelMode = .transit,
                   alarmMode: AlarmMode = .normal, escalatesSilentAlarm: Bool = true) {
        cancelFollowUp()
        alarmedTrip = nil
        let trip = ActiveTrip(
            id: UUID(),
            destination: destination,
            leadTimeMinutes: leadTime.minutes,
            soundName: soundName,
            vibrate: vibrate,
            startedAt: .now,
            alarmMode: alarmMode,
            escalatesSilentAlarm: escalatesSilentAlarm
        )
        activeTrip = trip
        currentDestination = destination
        store.save(trip)

        alarmPlayer.prepare()
        geofenceMonitor.startMonitoring(
            destination: destination,
            radius: Self.alarmRadius(forLeadTimeMinutes: leadTime.minutes, mode: mode),
            identifier: trip.regionIdentifier
        )
        state = .monitoring
    }

    func cancelTrip() {
        cancelFollowUp()
        alarmedTrip = nil
        endMonitoring()
        currentDestination = nil
        alarmPlayer.stopAlarm()
        state = .idle
    }

    /// Cambiar de destino detiene cualquier viaje en curso y vuelve a configuración.
    func updateDestination(_ newDestination: Destination) {
        cancelFollowUp()
        alarmedTrip = nil
        if isMonitoring { endMonitoring() }
        currentDestination = newDestination
        state = .configured
    }

    func updateDestinationName(_ name: String) {
        guard var dest = currentDestination else { return }
        dest.name = name
        currentDestination = dest
    }

    /// Campanita de llegada, después de apagar la alarma.
    func playArrivalChime() {
        alarmPlayer.playArrivalChime()
    }

    // MARK: - Te pasaste (B18)

    /// Suena otra vez: la persona siguió en el camión después de su parada.
    func ringMissedStop(_ trip: ActiveTrip) {
        let place = trip.destination.name ?? "tu parada"
        let silent = trip.alarmMode == .silent
        if silent {
            alarmPlayer.vibrateOnly()
        } else {
            alarmPlayer.playAlarm(soundName: trip.soundName, vibrate: trip.vibrate)
        }
        let notifications = notificationManager
        let sound = silent ? nil : trip.soundName
        Task {
            try? await notifications.scheduleWakeUpAlarm(title: "Te pasaste de \(place)",
                                                         body: "Bájate en la siguiente.", soundName: sound)
        }
    }

    func stopMissedStop() {
        alarmPlayer.stopAlarm()
        notificationManager.cancelPendingAlarms()
    }

    // MARK: - Red de seguridad (B19)

    /// Programa o mueve el respaldo del viaje activo. Se llama al iniciar y con
    /// cada nueva estimación: si el GPS falla, las estimaciones paran y el
    /// respaldo queda fijo.
    func armSafetyNet(expectedTravelTime: TimeInterval) {
        guard isMonitoring, let trip = activeTrip else { return }
        let delay = Self.safetyNetDelay(forExpectedTravelTime: expectedTravelTime)
        safetyNetDate = .now.addingTimeInterval(delay)
        let place = trip.destination.name ?? "tu parada"
        let sound = trip.alarmMode == .silent ? nil : trip.soundName
        let notifications = notificationManager
        Task {
            guard activeTrip?.id == trip.id else { return }
            try? await notifications.scheduleBackupAlarm(
                title: "No pude confirmar tu parada",
                body: "Ya deberías ir llegando a \(place). Revisa dónde vas.",
                soundName: sound, after: delay)
            // Si el viaje terminó mientras se programaba, no debe quedar nada.
            if activeTrip?.id != trip.id { notifications.cancelBackupAlarm() }
        }
    }

    /// El GPS no responde: aviso sin sonido, con la hora del respaldo.
    func noticeGPSLost() {
        guard isMonitoring else { return }
        let body = Self.gpsLostMessage(backupAt: safetyNetDate)
        let notifications = notificationManager
        Task { try? await notifications.scheduleGPSLostNotice(title: "Perdí el GPS", body: body) }
    }

    func clearGPSLostNotice() {
        notificationManager.removeGPSLostNotice()
    }

    // MARK: - Permisos

    func requestNotificationPermissionIfNeeded() async -> NotificationPermission {
        await notificationManager.requestAuthorizationIfNeeded()
    }

    func notificationPermissionStatus() async -> NotificationPermission {
        await notificationManager.authorizationStatus()
    }

    // MARK: - Llegada

    /// Disparador por GPS (umbral de 100 m).
    func triggerArrival() {
        handleArrival()
    }

    private func handleRegionEntered(_ identifier: String) {
        // Ignoramos regiones que no pertenecen al viaje actual.
        guard identifier == activeTrip?.regionIdentifier else { return }
        handleArrival()
    }

    /// Transición síncrona e idempotente: la geocerca y el umbral de 100 m
    /// pueden llegar casi a la vez; solo el primero dispara la alarma.
    ///
    /// Con el teléfono en uso (desbloqueado, en otra app) basta con "Pide tu
    /// parada"; si nadie responde, alarma completa. En cualquier otro caso, o
    /// ante la duda, alarma completa de inmediato (B17).
    private func handleArrival() {
        guard isMonitoring, let trip = activeTrip else { return }
        state = .alarmTriggered
        alarmedTrip = trip
        endMonitoring()

        let destinationName = trip.destination.name ?? "tu parada"
        let situation = situationProvider.currentSituation()
        if situation == .phoneInUse {
            requestStop(for: trip, destinationName: destinationName)
        } else {
            ringFullAlarm(for: trip, destinationName: destinationName)
        }
        onAlarmTriggered?()
        Log.trip.info("Alarma disparada (\(trip.alarmMode.rawValue, privacy: .public), \(String(describing: situation), privacy: .public))")
    }

    /// "Pide tu parada": dos toques cortos y un aviso urgente con "Ya la pedí".
    private func requestStop(for trip: ActiveTrip, destinationName: String) {
        alarmPlayer.nudge()
        Task { [notificationManager] in
            do {
                try await notificationManager.scheduleStopRequest(
                    title: "Pide tu parada",
                    body: "Bajas en la siguiente: \(destinationName).",
                    playsSound: trip.alarmMode == .normal
                )
            } catch {
                Log.trip.error("No se pudo avisar 'Pide tu parada': \(error.localizedDescription, privacy: .public)")
            }
        }
        scheduleFollowUp(after: stopRequestTimeout) { engine in
            Log.trip.info("'Pide tu parada' sin respuesta: alarma completa")
            engine.ringFullAlarm(for: trip, destinationName: destinationName)
        }
    }

    /// La alarma según el modo. La silenciosa solo vibra y, si así se pidió,
    /// suena cuando nadie responde.
    private func ringFullAlarm(for trip: ActiveTrip, destinationName: String) {
        switch trip.alarmMode {
        case .normal:
            alarmPlayer.playAlarm(soundName: trip.soundName, vibrate: trip.vibrate)
        case .silent:
            alarmPlayer.vibrateOnly()
            if trip.escalatesSilentAlarm {
                scheduleFollowUp(after: silentEscalationDelay) { engine in
                    Log.trip.info("Alarma silenciosa sin respuesta: ahora suena")
                    engine.alarmPlayer.playAlarm(soundName: trip.soundName, vibrate: true)
                    engine.scheduleNotification(
                        body: "No respondiste. Estás llegando a \(destinationName): bájate en la siguiente.",
                        soundName: trip.soundName)
                }
            }
        }
        scheduleNotification(body: "Estás llegando a \(destinationName). Es hora de bajar del autobús.",
                             soundName: trip.alarmMode == .normal ? trip.soundName : nil)
    }

    /// Ejecuta `action` tras `delay` si la alarma sigue sin respuesta.
    private func scheduleFollowUp(after delay: Duration, _ action: @escaping (TripEngine) -> Void) {
        cancelFollowUp()
        followUpTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.state == .alarmTriggered else { return }
            action(self)
        }
    }

    private func cancelFollowUp() {
        followUpTask?.cancel()
        followUpTask = nil
    }

    private func scheduleNotification(body: String, soundName: String?) {
        Task { [notificationManager] in
            do {
                try await notificationManager.scheduleWakeUpAlarm(title: "¡Despierta!", body: body, soundName: soundName)
            } catch {
                Log.trip.error("No se pudo programar la notificación: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Privado

    private func endMonitoring() {
        geofenceMonitor.stopMonitoring()
        notificationManager.cancelPendingAlarms()
        notificationManager.cancelBackupAlarm()
        notificationManager.removeGPSLostNotice()
        safetyNetDate = nil
        store.clear()
        activeTrip = nil
    }
}
