//
//  NotificationManager.swift
//  BusNap
//
//  Created by Leonardo Ariel San Martin Lopez  on 11/07/26.
//

import OSLog
import Foundation
import UserNotifications

/// Gestor principal del sistema de notificaciones nativo de iOS.
final class NotificationManager: NotificationScheduling, @unchecked Sendable {

    /// Categoría y acciones de "Pide tu parada" (B17).
    nonisolated static let stopRequestCategory = "BusNap.StopRequest"
    nonisolated static let stopRequestedAction = "BusNap.StopRequested"
    nonisolated static let openAction = "BusNap.Open"

    private let notificationCenter = UNUserNotificationCenter.current()
    private let alarmIdentifier = "BusNap.WakeUpAlarm"
    nonisolated static let backupIdentifier = "BusNap.Backup"
    private let gpsLostIdentifier = "BusNap.GPSLost"

    /// Registra las acciones de los avisos. Llamar al arrancar la app.
    nonisolated static func registerCategories() {
        let stopRequested = UNNotificationAction(identifier: stopRequestedAction, title: String(localized: "Ya la pedí"))
        let open = UNNotificationAction(identifier: openAction, title: String(localized: "Abrir"), options: [.foreground])
        let category = UNNotificationCategory(identifier: stopRequestCategory,
                                              actions: [stopRequested, open], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// Solicita al sistema operativo los permisos para sonido y alertas.
    func requestAuthorization() async throws -> Bool {
        do {
            let granted = try await notificationCenter.requestAuthorization(options: [.alert, .sound])
            Log.notifications.info("Permiso de notificaciones: \(granted ? "concedido" : "denegado", privacy: .public)")
            return granted
        } catch {
            Log.notifications.error("Error al solicitar permisos: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    func authorizationStatus() async -> NotificationPermission {
        switch await notificationCenter.notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .denied
        }
    }

    /// Dispara la alarma con prioridad máxima y sonido personalizado.
    func scheduleWakeUpAlarm(title: String, body: String, soundName: String?) async throws {
        // Evitamos notificaciones duplicadas en cola
        cancelPendingAlarms()

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        // Permite atravesar modos de concentración si el usuario lo autoriza en iOS.
        content.interruptionLevel = .timeSensitive
        // iOS buscará este archivo exactamente con este nombre dentro del bundle principal.
        // Sin tono (alarma silenciosa), el aviso aparece y enciende la pantalla, pero no suena.
        content.sound = soundName.map { UNNotificationSound(named: UNNotificationSoundName("\($0).mp3")) }

        // La geocerca ya hizo el cálculo de tiempo/espacio: disparamos casi de inmediato.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let request = UNNotificationRequest(identifier: alarmIdentifier, content: content, trigger: trigger)

        try await notificationCenter.add(request)
        Log.notifications.info("Alarma programada")
    }

    func scheduleStopRequest(title: String, body: String, playsSound: Bool) async throws {
        cancelPendingAlarms()

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = Self.stopRequestCategory
        // Sonido corto del sistema, no el tono de alarma: la persona está despierta.
        content.sound = playsSound ? .default : nil

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let request = UNNotificationRequest(identifier: alarmIdentifier, content: content, trigger: trigger)
        try await notificationCenter.add(request)
        Log.notifications.info("Aviso 'Pide tu parada' programado")
    }

    func scheduleBackupAlarm(title: String, body: String, soundName: String?, after delay: TimeInterval) async throws {
        cancelBackupAlarm()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.interruptionLevel = .timeSensitive
        content.sound = soundName.map { UNNotificationSound(named: UNNotificationSoundName("\($0).mp3")) }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        try await notificationCenter.add(UNNotificationRequest(identifier: Self.backupIdentifier,
                                                               content: content, trigger: trigger))
        Log.notifications.info("Respaldo programado en \(Int(delay)) s")
    }

    func cancelBackupAlarm() {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [Self.backupIdentifier])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [Self.backupIdentifier])
    }

    func scheduleGPSLostNotice(title: String, body: String) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.interruptionLevel = .active
        content.sound = nil
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        try await notificationCenter.add(UNNotificationRequest(identifier: gpsLostIdentifier,
                                                               content: content, trigger: trigger))
    }

    func removeGPSLostNotice() {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [gpsLostIdentifier])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [gpsLostIdentifier])
    }

    /// Elimina las alertas pendientes o que ya se entregaron en el Centro de Notificaciones.
    func cancelPendingAlarms() {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [alarmIdentifier])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [alarmIdentifier])
    }
}
