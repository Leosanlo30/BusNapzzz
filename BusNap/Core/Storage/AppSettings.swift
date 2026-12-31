//
//  AppSettings.swift
//  BusNap
//

import Foundation
import Observation

// MARK: - Map Options

/// Tipo de mapa, al estilo del selector de Apple Maps, adaptado a BusNap.
enum MapStyleOption: String, CaseIterable, Identifiable {
    /// Mapa estándar con puntos de interés.
    case standard
    /// Mapa atenuado que resalta paradas y estaciones de transporte público.
    case transit
    /// Satélite con calles y etiquetas.
    case hybrid
    /// Solo imágenes de satélite.
    case satellite
    /// Mapa dibujado: colores vivos y contornos gruesos.
    case cartoon

    var id: String { rawValue }

    /// Usa fotos de satélite, que piden líneas más claras encima.
    var isImagery: Bool { self == .satellite || self == .hybrid }

    var label: String {
        switch self {
        case .standard: String(localized: "Explorar")
        case .transit: String(localized: "Transporte")
        case .hybrid: String(localized: "Híbrido")
        case .satellite: String(localized: "Satélite")
        case .cartoon: String(localized: "Caricatura")
        }
    }

    var icon: String {
        switch self {
        case .standard: "map"
        case .transit: "bus"
        case .hybrid: "globe.americas"
        case .satellite: "globe.americas.fill"
        case .cartoon: "paintpalette.fill"
        }
    }
}

/// Unidades para mostrar distancias.
enum DistanceUnit: String, CaseIterable, Identifiable {
    case automatic
    case kilometers
    case miles

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: String(localized: "Automático")
        case .kilometers: String(localized: "Kilómetros")
        case .miles: String(localized: "Millas")
        }
    }
}

/// Con ruta del Va y Ven, en qué se cuenta el aviso. Sin ruta siempre va en minutos.
enum WakeUnit: String, CaseIterable, Identifiable {
    case stops, minutes

    var id: String { rawValue }
    var label: String { self == .stops ? String(localized: "Paradas") : String(localized: "Minutos") }
}

// MARK: - AppSettings

/// Única fuente de verdad para las preferencias del usuario.
///
/// Reemplaza la mezcla anterior de `@AppStorage`, `UserDefaults.standard` y
/// propiedades sueltas en el ViewModel. Cada cambio se persiste de inmediato.
/// Las claves heredadas (`vibrationEnabled`, `ringtoneName`, `customLeadTime`)
/// se mantienen para no perder las preferencias de instalaciones existentes.
@MainActor
@Observable
final class AppSettings {

    // MARK: Alarma

    var ringtoneName: String { didSet { defaults.set(ringtoneName, forKey: Keys.ringtone) } }
    var vibrationEnabled: Bool { didSet { defaults.set(vibrationEnabled, forKey: Keys.vibration) } }
    var customLeadTimeMinutes: Int { didSet { defaults.set(customLeadTimeMinutes, forKey: Keys.customLeadTime) } }
    /// Normal (suena y vibra) o silenciosa (solo vibra).
    var alarmMode: AlarmMode { didSet { defaults.set(alarmMode.rawValue, forKey: Keys.alarmMode) } }
    /// "Si no respondo en 1 min, que suene". Activado por defecto: ante la duda, alarma.
    var escalatesSilentAlarm: Bool { didSet { defaults.set(escalatesSilentAlarm, forKey: Keys.escalatesSilentAlarm) } }
    /// En camión con ruta del Va y Ven: cuántas paradas antes de cada bajada suena (1 o 2).
    var stopsBefore: Int { didSet { defaults.set(stopsBefore, forKey: Keys.stopsBefore) } }
    /// "Avisarme en": paradas o minutos.
    var wakeUnit: WakeUnit { didSet { defaults.set(wakeUnit.rawValue, forKey: Keys.wakeUnit) } }

    /// "Aprender mis rutas": en un viaje sin ruta conocida, anota por dónde pasa el camión.
    var learnsRoutes: Bool { didSet { defaults.set(learnsRoutes, forKey: Keys.learnsRoutes) } }

    // MARK: Primera vez y reseña

    /// El video de la primera vez ya se vio (o se saltó).
    var hasSeenStartGuide: Bool { didSet { defaults.set(hasSeenStartGuide, forKey: Keys.startGuide) } }
    /// B9: la fila "Tus viajes de siempre" ya se completó o se ocultó.
    var favoriteSetupDone: Bool { didSet { defaults.set(favoriteSetupDone, forKey: Keys.favoriteSetup) } }
    /// B21: ya se mostró (y se cerró) cómo poner el widget.
    var widgetTipDone: Bool { didSet { defaults.set(widgetTipDone, forKey: Keys.widgetTip) } }
    /// B10: minutos de viaje tranquilo. Solo crece.
    var calmMinutes: Int { didSet { defaults.set(calmMinutes, forKey: Keys.calmMinutes) } }
    /// B7: llegadas marcadas "Justo a tiempo".
    var onTimeArrivals: Int { didSet { defaults.set(onTimeArrivals, forKey: Keys.onTimeArrivals) } }
    /// B7: versión en la que ya se pidió la reseña (una vez por versión).
    var reviewRequestedVersion: String? { didSet { defaults.set(reviewRequestedVersion, forKey: Keys.reviewVersion) } }

    // MARK: Ruta

    /// Cómo viaja el usuario: define el cálculo de la ruta y el radio de alarma.
    var travelMode: TravelMode { didSet { defaults.set(travelMode.rawValue, forKey: Keys.travelMode) } }

    // MARK: Mapa

    var mapStyle: MapStyleOption { didSet { defaults.set(mapStyle.rawValue, forKey: Keys.mapStyle) } }
    var showsTraffic: Bool { didSet { defaults.set(showsTraffic, forKey: Keys.traffic) } }
    var showsTransitStops: Bool { didSet { defaults.set(showsTransitStops, forKey: Keys.transitStops) } }
    var showsRealisticElevation: Bool { didSet { defaults.set(showsRealisticElevation, forKey: Keys.elevation) } }
    var followsUserDuringTrip: Bool { didSet { defaults.set(followsUserDuringTrip, forKey: Keys.follow) } }
    /// Usa el mapa incluido aunque haya internet, para no gastar datos.
    var alwaysUsesOfflineMap: Bool { didSet { defaults.set(alwaysUsesOfflineMap, forKey: Keys.offlineMap) } }
    var distanceUnit: DistanceUnit { didSet { defaults.set(distanceUnit.rawValue, forKey: Keys.distanceUnit) } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ringtoneName = defaults.string(forKey: Keys.ringtone) ?? "alarm"
        vibrationEnabled = defaults.object(forKey: Keys.vibration) as? Bool ?? true
        learnsRoutes = defaults.object(forKey: Keys.learnsRoutes) as? Bool ?? true
        customLeadTimeMinutes = defaults.object(forKey: Keys.customLeadTime) as? Int ?? 10
        alarmMode = defaults.string(forKey: Keys.alarmMode).flatMap(AlarmMode.init) ?? .normal
        escalatesSilentAlarm = defaults.object(forKey: Keys.escalatesSilentAlarm) as? Bool ?? true
        // Dos paradas: tiempo para despertar, tomar tus cosas y pedir la parada.
        stopsBefore = (defaults.object(forKey: Keys.stopsBefore) as? Int).map { min(max($0, 1), 2) } ?? 2
        wakeUnit = defaults.string(forKey: Keys.wakeUnit).flatMap(WakeUnit.init) ?? .stops
        hasSeenStartGuide = defaults.bool(forKey: Keys.startGuide)
        onTimeArrivals = defaults.integer(forKey: Keys.onTimeArrivals)
        calmMinutes = defaults.integer(forKey: Keys.calmMinutes)
        favoriteSetupDone = defaults.bool(forKey: Keys.favoriteSetup)
        widgetTipDone = defaults.bool(forKey: Keys.widgetTip)
        reviewRequestedVersion = defaults.string(forKey: Keys.reviewVersion)
        travelMode = defaults.string(forKey: Keys.travelMode).flatMap(TravelMode.init) ?? .transit
        mapStyle = defaults.string(forKey: Keys.mapStyle).flatMap(MapStyleOption.init) ?? .standard
        showsTraffic = defaults.object(forKey: Keys.traffic) as? Bool ?? false
        showsTransitStops = defaults.object(forKey: Keys.transitStops) as? Bool ?? true
        showsRealisticElevation = defaults.object(forKey: Keys.elevation) as? Bool ?? true
        followsUserDuringTrip = defaults.object(forKey: Keys.follow) as? Bool ?? true
        alwaysUsesOfflineMap = defaults.bool(forKey: Keys.offlineMap)
        distanceUnit = defaults.string(forKey: Keys.distanceUnit).flatMap(DistanceUnit.init) ?? .automatic
    }

    /// Formatea una distancia respetando la unidad elegida.
    func formattedDistance(_ meters: Double) -> String {
        let measurement = Measurement(value: meters, unit: UnitLength.meters)
        switch distanceUnit {
        case .automatic:
            return measurement.formatted(.measurement(width: .abbreviated, usage: .road))
        case .kilometers:
            let unit: UnitLength = meters < 1_000 ? .meters : .kilometers
            return measurement.converted(to: unit)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                        numberFormatStyle: .number.precision(.fractionLength(0...1))))
        case .miles:
            let unit: UnitLength = meters < 300 ? .feet : .miles
            return measurement.converted(to: unit)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                        numberFormatStyle: .number.precision(.fractionLength(0...1))))
        }
    }

    private enum Keys {
        static let ringtone = "ringtoneName"
        static let vibration = "vibrationEnabled"
        static let customLeadTime = "customLeadTime"
        static let alarmMode = "busnap.alarm.mode"
        static let escalatesSilentAlarm = "busnap.alarm.escalatesSilent"
        static let stopsBefore = "busnap.alarm.stopsBefore"
        static let wakeUnit = "busnap.alarm.unit"
        static let learnsRoutes = "busnap.learn.routes"
        static let startGuide = "busnap.guide.done"
        static let onTimeArrivals = "busnap.review.onTime"
        static let calmMinutes = "busnap.trips.calmMinutes"
        static let favoriteSetup = "busnap.favorites.setupDone"
        static let widgetTip = "busnap.widget.tipDone"
        static let reviewVersion = "busnap.review.version"
        static let travelMode = "busnap.route.travelMode"
        static let mapStyle = "busnap.map.style"
        static let traffic = "busnap.map.traffic"
        static let transitStops = "busnap.map.transitStops"
        static let elevation = "busnap.map.realisticElevation"
        static let follow = "busnap.map.followUser"
        static let offlineMap = "busnap.map.alwaysOffline"
        static let distanceUnit = "busnap.distanceUnit"
    }
}
