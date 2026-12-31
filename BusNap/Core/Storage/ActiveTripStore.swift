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
    /// La ruta del Va y Ven elegida: si iOS cierra la app, se vuelve a mostrar
    /// y la alarma sabe dónde cambias de camión.
    var journey: Journey?
    /// Cambios de camión ya hechos.
    var transfersDone: Int = 0
    /// Con ruta del Va y Ven: suena estas paradas antes de cada bajada.
    var stopsBefore: Int = 2
    /// Con ruta del Va y Ven: suena `leadTimeMinutes` antes de cada bajada, no por paradas.
    var wakesByMinutes: Bool = false
    /// A pie vas despierto: se avisa, no se despierta.
    var isOnFoot: Bool = false

    /// El siguiente cambio de camión, si falta alguno.
    var pendingTransfer: Transfer? {
        guard let journey, transfersDone + 1 < journey.legs.count else { return nil }
        return Transfer(index: transfersDone, from: journey.legs[transfersDone], to: journey.legs[transfersDone + 1])
    }

    /// El camión en el que vas o el siguiente que tomas, con ruta del Va y Ven.
    var currentLeg: RouteOption? {
        guard let journey else { return nil }
        return journey.legs[min(transfersDone, journey.legs.count - 1)]
    }

    var alarmTitle: String { isOnFoot ? String(localized: "¡Ya casi llegas!") : String(localized: "¡Despierta!") }

    /// "Bajas en la siguiente: X." o "Bajas en 2 paradas: X."
    func stopsPhrase(_ place: String) -> String {
        if wakesByMinutes, let leg = currentLeg { return String(localized: "Bajas en \(leg.wakeMinutes(leadTimeMinutes)) min: \(place).") }
        guard let leg = currentLeg, leg.wakeStops(stopsBefore) > 1 else { return String(localized: "Bajas en la siguiente: \(place).") }
        return String(localized: "Bajas en \(leg.wakeStops(stopsBefore)) paradas: \(place).")
    }

    /// La geocerca de la parada donde se hace el cambio número `index`.
    func transferRegionIdentifier(_ index: Int) -> String { "\(regionIdentifier).cambio.\(index)" }

    /// Identificador de la geocerca asociada. Usamos el UUID del viaje y no el
    /// nombre del destino: el nombre puede ser privado ("Casa") o cambiar.
    var regionIdentifier: String { "BusNap.trip.\(id.uuidString)" }
}

extension ActiveTrip {
    enum CodingKeys: String, CodingKey {
        case id, destination, leadTimeMinutes, soundName, vibrate, startedAt
        case alarmMode, escalatesSilentAlarm, journey, transfersDone, stopsBefore, wakesByMinutes, isOnFoot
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
        journey = try c.decodeIfPresent(Journey.self, forKey: .journey)
        transfersDone = try c.decodeIfPresent(Int.self, forKey: .transfersDone) ?? 0
        stopsBefore = try c.decodeIfPresent(Int.self, forKey: .stopsBefore) ?? 2
        wakesByMinutes = try c.decodeIfPresent(Bool.self, forKey: .wakesByMinutes) ?? false
        isOnFoot = try c.decodeIfPresent(Bool.self, forKey: .isOnFoot) ?? false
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
