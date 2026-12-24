//
//  ActiveTripStore.swift
//  BusNap
//

import Foundation

/// Snapshot persistente de un viaje en curso.
///
/// Permite que, si iOS termina la app y la relanza en segundo plano por una
/// geocerca, el `TripEngine` recupere el contexto (destino, tono, vibración)
/// en lugar de disparar una alarma "huérfana".
struct ActiveTrip: Codable, Equatable {
    let id: UUID
    let destination: Destination
    let leadTimeMinutes: Int
    let soundName: String
    let vibrate: Bool
    let startedAt: Date
    /// Normal o silenciosa (B16). Los viajes guardados antes de existir se leen como normal.
    var alarmMode: AlarmMode = .normal
    /// Si la silenciosa debe sonar cuando nadie responde.
    var escalatesSilentAlarm: Bool = true

    /// Identificador de la geocerca asociada. Usamos el UUID del viaje y no el
    /// nombre del destino: el nombre puede ser privado ("Casa") o cambiar.
    var regionIdentifier: String { "BusNap.trip.\(id.uuidString)" }
}

extension ActiveTrip {
    enum CodingKeys: String, CodingKey {
        case id, destination, leadTimeMinutes, soundName, vibrate, startedAt
        case alarmMode, escalatesSilentAlarm
    }

    /// Lectura tolerante: un viaje guardado por una versión anterior (sin modo
    /// de alarma) debe seguir sonando tras actualizar la app a mitad del viaje.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        destination = try c.decode(Destination.self, forKey: .destination)
        leadTimeMinutes = try c.decode(Int.self, forKey: .leadTimeMinutes)
        soundName = try c.decode(String.self, forKey: .soundName)
        vibrate = try c.decode(Bool.self, forKey: .vibrate)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        alarmMode = try c.decodeIfPresent(AlarmMode.self, forKey: .alarmMode) ?? .normal
        escalatesSilentAlarm = try c.decodeIfPresent(Bool.self, forKey: .escalatesSilentAlarm) ?? true
    }
}

protocol ActiveTripStoring {
    func load() -> ActiveTrip?
    func save(_ trip: ActiveTrip)
    func clear()
}

struct UserDefaultsActiveTripStore: ActiveTripStoring {
    private let defaults: UserDefaults
    private let key = "com.busnap.app.activeTrip"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> ActiveTrip? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ActiveTrip.self, from: data)
    }

    func save(_ trip: ActiveTrip) {
        guard let data = try? JSONEncoder().encode(trip) else { return }
        defaults.set(data, forKey: key)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}
