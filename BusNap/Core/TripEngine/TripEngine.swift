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
/// Con transbordo, la primera alarma es la de la parada donde cambias de
/// camión: `alarmTriggered` con `ringingTransfer`. Al deslizar,
/// `continueAfterTransfer()` vuelve a `monitoring` y vigila el destino.
///
/// Hay dos disparadores de llegada, y solo el primero cuenta:
/// - **Geocerca** (radio = tiempo de aviso × velocidad estimada; con ruta del
///   Va y Ven, desde la parada en que debe sonar hasta la de bajada): la vigila iOS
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
    /// El cambio de camión por el que suena la alarma, si es para transbordar.
    private(set) var ringingTransfer: Transfer?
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
        guard let date else { return String(localized: "Fíjate en tu parada.") }
        return String(localized: "Fíjate en tu parada. Sonará a las \(date.formatted(date: .omitted, time: .shortened))")
    }

    /// Radio de la zona de alarma para un tiempo de aviso dado.
    static func alarmRadius(forLeadTimeMinutes minutes: Int, mode: TravelMode = .transit) -> CLLocationDistance {
        max(mode.minimumAlarmRadius, Double(minutes * 60) * mode.averageSpeed)
    }

    /// Zona del siguiente aviso del viaje. Con ruta del Va y Ven va antes
    /// de bajarte del camión en el que vas, en paradas o minutos. Sin ruta, por tiempo.
    static func zoneRadius(for trip: ActiveTrip, mode: TravelMode) -> CLLocationDistance {
        if let leg = trip.currentLeg {
            return trip.wakesByMinutes ? leg.wakeRadius(minutesBefore: trip.leadTimeMinutes)
                                       : leg.wakeRadius(stopsBefore: trip.stopsBefore)
        }
        return alarmRadius(forLeadTimeMinutes: trip.leadTimeMinutes, mode: mode)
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
                   alarmMode: AlarmMode = .normal, escalatesSilentAlarm: Bool = true,
                   journey: Journey? = nil, stopsBefore: Int = 2, wakesByMinutes: Bool = false) {
        cancelFollowUp()
        alarmedTrip = nil
        ringingTransfer = nil
        let trip = ActiveTrip(
            id: UUID(),
            destination: destination,
            leadTimeMinutes: leadTime.minutes,
            soundName: soundName,
            vibrate: vibrate,
            startedAt: .now,
            alarmMode: alarmMode,
            escalatesSilentAlarm: escalatesSilentAlarm,
            journey: journey,
            stopsBefore: stopsBefore,
            wakesByMinutes: wakesByMinutes,
            isOnFoot: mode == .walking
        )
        activeTrip = trip
        currentDestination = destination
        store.save(trip)

        alarmPlayer.prepare()
        watchNextZone(of: trip, mode: mode)
        state = .monitoring
    }

    /// Vigila el siguiente aviso: la parada donde cambias de camión o, si ya no
    /// falta ningún cambio, tu destino.
    private func watchNextZone(of trip: ActiveTrip, mode: TravelMode) {
        let radius = Self.zoneRadius(for: trip, mode: mode)
        if let transfer = trip.pendingTransfer {
            geofenceMonitor.startMonitoring(destination: Destination(stop: transfer.from.alight), radius: radius,
                                            identifier: trip.transferRegionIdentifier(transfer.index))
        } else {
            // Con ruta, la parada donde te bajas; sin ruta, el lugar elegido.
            let target = trip.journey.map { Destination(stop: $0.last.alight) } ?? trip.destination
            geofenceMonitor.startMonitoring(destination: target, radius: radius, identifier: trip.regionIdentifier)
        }
    }

    /// Ya vas en un camión posterior sin que sonara el cambio (la app estaba
    /// dormida, el GPS saltó): el viaje se pone al día, sin sonar por el cambio.
    func advance(toLeg index: Int) {
        guard isMonitoring, var trip = activeTrip, let journey = trip.journey,
              index > trip.transfersDone, index < journey.legs.count else { return }
        trip.transfersDone = index
        activeTrip = trip
        store.save(trip)
        watchNextZone(of: trip, mode: .transit)
        Log.trip.info("El cambio de camión no sonó: el viaje sigue en el tramo \(index)")
    }

    /// Vas en otro camión que también llega: el aviso sigue a ese, en el tramo `leg`.
    func replaceJourney(_ journey: Journey, atLeg leg: Int = 0) {
        guard isMonitoring, var trip = activeTrip, journey.legs.indices.contains(leg) else { return }
        trip.journey = journey
        trip.transfersDone = leg
        activeTrip = trip
        store.save(trip)
        watchNextZone(of: trip, mode: .transit)
        Log.trip.info("Vas en otra ruta: el aviso sigue a la \(journey.first.route.name, privacy: .public)")
    }

    /// "Ya me bajé" en el cambio: apaga la alarma y vigila el siguiente camión.
    func continueAfterTransfer() {
        guard state == .alarmTriggered, ringingTransfer != nil, var trip = activeTrip else { return }
        cancelFollowUp()
        alarmPlayer.stopAlarm()
        notificationManager.cancelPendingAlarms()
        ringingTransfer = nil
        trip.transfersDone += 1
        activeTrip = trip
        store.save(trip)
        alarmPlayer.prepare()
        watchNextZone(of: trip, mode: .transit)
        state = .monitoring
        Log.trip.info("Transbordo hecho: sigue el viaje")
    }

    func cancelTrip() {
        cancelFollowUp()
        alarmedTrip = nil
        ringingTransfer = nil
        endMonitoring()
        currentDestination = nil
        alarmPlayer.stopAlarm()
        state = .idle
    }

    /// Cambiar de destino detiene cualquier viaje en curso y vuelve a configuración.
    func updateDestination(_ newDestination: Destination) {
        cancelFollowUp()
        alarmedTrip = nil
        ringingTransfer = nil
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

    /// La impresora del boleto, al ritmo del papel.
    func playTicketPrint() {
        alarmPlayer.playTicketPrint()
    }

    // MARK: - Te pasaste (B18)

    /// Suena otra vez: la persona siguió en el camión después de su parada.
    func ringMissedStop(_ trip: ActiveTrip) {
        let place = trip.destination.name ?? String(localized: "tu parada")
        let silent = trip.alarmMode == .silent
        if silent {
            alarmPlayer.vibrateOnly()
        } else {
            alarmPlayer.playAlarm(soundName: trip.soundName, vibrate: trip.vibrate)
        }
        let notifications = notificationManager
        let sound = silent ? nil : trip.soundName
        Task {
            try? await notifications.scheduleWakeUpAlarm(title: String(localized: "Te pasaste de \(place)"),
                                                         body: String(localized: "Bájate en la siguiente."), soundName: sound)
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
        let place = trip.destination.name ?? String(localized: "tu parada")
        let sound = trip.alarmMode == .silent ? nil : trip.soundName
        let notifications = notificationManager
        Task {
            guard activeTrip?.id == trip.id else { return }
            try? await notifications.scheduleBackupAlarm(
                title: String(localized: "No pude confirmar tu parada"),
                body: String(localized: "Ya deberías ir llegando a \(place). Revisa dónde vas."),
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
        Task { try? await notifications.scheduleGPSLostNotice(title: String(localized: "Perdí el GPS"), body: body) }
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

    /// Faltan las paradas elegidas para bajarte a cambiar de camión.
    func triggerTransfer() {
        handleTransfer()
    }

    private func handleRegionEntered(_ identifier: String) {
        // Ignoramos regiones que no pertenecen al viaje actual.
        guard let trip = activeTrip else { return }
        if identifier == trip.regionIdentifier {
            handleArrival()
        } else if let transfer = trip.pendingTransfer, identifier == trip.transferRegionIdentifier(transfer.index) {
            handleTransfer()
        }
    }

    /// Suena para bajarte a cambiar de camión. El viaje sigue guardado y, al
    /// deslizar, continúa hasta el destino.
    private func handleTransfer() {
        guard isMonitoring, let trip = activeTrip, let transfer = trip.pendingTransfer else { return }
        state = .alarmTriggered
        ringingTransfer = transfer
        geofenceMonitor.stopMonitoring()

        let stopName = transfer.from.alight.displayName
        if situationProvider.currentSituation() == .phoneInUse {
            requestStop(for: trip, destinationName: stopName)
        } else {
            ringFullAlarm(for: trip, destinationName: stopName)
        }
        onAlarmTriggered?()
        Log.trip.info("Alarma de transbordo (\(trip.alarmMode.rawValue, privacy: .public))")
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
        ringingTransfer = nil
        endMonitoring()

        let destinationName = trip.destination.name ?? String(localized: "tu parada")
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
                    title: String(localized: "Pide tu parada"),
                    body: trip.stopsPhrase(destinationName),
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
                        title: trip.alarmTitle,
                        body: trip.journey == nil
                            ? String(localized: "Bájate en la siguiente: \(destinationName).")
                            : trip.stopsPhrase(destinationName),
                        soundName: trip.soundName)
                }
            }
        }
        scheduleNotification(title: trip.alarmTitle,
                             body: trip.journey == nil
                                ? String(localized: "Ya casi llegas a \(destinationName).")
                                : trip.stopsPhrase(destinationName),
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

    private func scheduleNotification(title: String, body: String, soundName: String?) {
        Task { [notificationManager] in
            do {
                try await notificationManager.scheduleWakeUpAlarm(title: title, body: body, soundName: soundName)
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
