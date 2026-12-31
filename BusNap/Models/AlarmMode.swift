//
//  AlarmMode.swift
//  BusNap
//

import Foundation

/// Cómo despierta la alarma (B16).
///
/// - `normal`: tono y vibración.
/// - `silent`: solo vibración, para el teléfono bloqueado en el bolsillo sin
///   hacer ruido. Si nadie responde, puede terminar sonando
///   (`AppSettings.escalatesSilentAlarm`).
enum AlarmMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal
    case silent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal: String(localized: "Normal")
        case .silent: String(localized: "Silenciosa")
        }
    }

    var icon: String {
        switch self {
        case .normal: "speaker.wave.2.fill"
        case .silent: "iphone.radiowaves.left.and.right"
        }
    }

    /// Una línea que dice qué va a pasar.
    var detail: String {
        switch self {
        case .normal: String(localized: "Suena y vibra")
        case .silent: String(localized: "Solo vibra")
        }
    }
}
