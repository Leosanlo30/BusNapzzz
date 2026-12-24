//
//  TripIntents.swift
//  BusNap
//
//  B12: "Despiértame en Casa con BusNap". Los atajos que comparten la app, sus
//  widgets (B21), la Live Activity (B8) y el Centro de Control.
//

import AppIntents

/// Un viaje guardado, como opción de un atajo.
struct FavoriteEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Viaje guardado"
    static let defaultQuery = FavoriteQuery()

    let id: String
    let name: String
    let icon: String

    init(_ favorite: SharedFavorite) {
        id = favorite.id
        name = favorite.name
        icon = favorite.icon
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: icon))
    }
}

struct FavoriteQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [FavoriteEntity] {
        Self.favorites().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [FavoriteEntity] {
        Self.favorites()
    }

    private static func favorites() -> [FavoriteEntity] {
        SharedTrips.favorites().map(FavoriteEntity.init)
    }
}

/// Inicia un viaje guardado. Abre la app: la alarma necesita su GPS.
struct StartTripIntent: AppIntent {
    static let title: LocalizedStringResource = "Despiértame en un viaje guardado"
    static let description = IntentDescription("Inicia la alarma de un viaje guardado, como el botón Iniciar.")
    static let openAppWhenRun = true

    @Parameter(title: "Viaje")
    var favorite: FavoriteEntity

    init() {}

    init(favorite: FavoriteEntity) {
        self.favorite = favorite
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Despiértame en \(\.$favorite)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        TripIntentRouter.shared.start(favoriteID: favorite.id)
        return .result(dialog: "Listo. Te despierto antes de llegar a \(favorite.name).")
    }
}

/// "Terminar viaje" desde la Live Activity. Corre dentro de la app.
struct EndTripIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Terminar viaje"

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        TripIntentRouter.shared.end()
        return .result()
    }
}

/// El control del Centro de Control: inicia el viaje elegido o, sin elegir, abre BusNap.
struct ControlTripIntent: AppIntent {
    static let title: LocalizedStringResource = "Iniciar viaje de BusNap"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Viaje")
    var favorite: FavoriteEntity?

    init() {}

    init(favorite: FavoriteEntity?) {
        self.favorite = favorite
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let favorite { TripIntentRouter.shared.start(favoriteID: favorite.id) }
        return .result()
    }
}

/// Lleva el atajo a la app. Si llega antes de que la app esté lista, espera.
@MainActor
final class TripIntentRouter {
    static let shared = TripIntentRouter()

    private var handler: ((String) -> Void)?
    private var pending: [String] = []

    func register(_ handler: @escaping (String) -> Void) {
        self.handler = handler
        pending.forEach(handler)
        pending = []
    }

    func start(favoriteID: String) {
        if let handler { handler(favoriteID) } else { pending.append(favoriteID) }
    }

    private var endHandler: (() -> Void)?
    private var pendingEnds = 0

    func registerEnd(_ handler: @escaping () -> Void) {
        endHandler = handler
        for _ in 0..<pendingEnds { handler() }
        pendingEnds = 0
    }

    func end() {
        if let endHandler { endHandler() } else { pendingEnds += 1 }
    }
}
