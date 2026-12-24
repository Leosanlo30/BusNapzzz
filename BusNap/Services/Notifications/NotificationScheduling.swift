//
//  NotificationScheduling.swift
//  BusNap
//
//  Created by Leonardo Ariel San Martin Lopez  on 11/07/26.
//

import Foundation

/// Estado del permiso de notificaciones, aislado de `UNAuthorizationStatus`.
enum NotificationPermission: Sendable, Equatable {
    case notDetermined
    case denied
    case authorized
}

/// Define el contrato para la gestión y programación de alertas locales en el sistema.
protocol NotificationScheduling: Sendable {
    /// Solicita autorización nativa al usuario para mostrar alertas sonoras y visuales.
    /// - Returns: `true` si el usuario otorgó los permisos necesarios.
    func requestAuthorization() async throws -> Bool

    /// Estado actual del permiso, sin mostrar ningún diálogo.
    func authorizationStatus() async -> NotificationPermission

    /// Programar una alarma de despertar inmediata o programada con alta prioridad.
    /// - Parameters:
    ///   - title: Título principal de la alerta.
    ///   - body: Cuerpo del mensaje con detalles del destino.
    ///   - soundName: Nombre del archivo de sonido (sin extensión); `nil` para
    ///     un aviso sin sonido (alarma silenciosa).
    func scheduleWakeUpAlarm(title: String, body: String, soundName: String?) async throws

    /// "Pide tu parada" (B17): aviso urgente con las acciones "Ya la pedí" y
    /// "Abrir", para quien está usando el teléfono.
    /// - Parameter playsSound: sonido corto del sistema (modo normal) o ninguno (silenciosa).
    func scheduleStopRequest(title: String, body: String, playsSound: Bool) async throws

    /// Respaldo (B19): suena a la hora límite aunque la geocerca o el GPS fallen.
    /// Un respaldo nuevo reemplaza al anterior.
    func scheduleBackupAlarm(title: String, body: String, soundName: String?, after delay: TimeInterval) async throws

    /// Cancela el respaldo: la alarma normal ya sonó o el viaje terminó.
    func cancelBackupAlarm()

    /// "Perdí el GPS" (B19): aviso sin sonido para no despertar; el respaldo sigue en pie.
    func scheduleGPSLostNotice(title: String, body: String) async throws

    /// Retira el aviso de GPS perdido al recuperar la señal.
    func removeGPSLostNotice()

    /// Aborta y limpia cualquier alarma que esté en cola para sonar.
    func cancelPendingAlarms()
}

extension NotificationScheduling {
    /// Programar una alarma usando el tono por defecto ("alarm").
    func scheduleWakeUpAlarm(title: String, body: String) async throws {
        try await scheduleWakeUpAlarm(title: title, body: body, soundName: "alarm")
    }

    /// Pide permiso solo si aún no se ha decidido y devuelve el estado final.
    func requestAuthorizationIfNeeded() async -> NotificationPermission {
        let status = await authorizationStatus()
        guard status == .notDetermined else { return status }
        let granted = (try? await requestAuthorization()) ?? false
        return granted ? .authorized : .denied
    }
}
