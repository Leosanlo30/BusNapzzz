//
//  TripIntents.swift
//  BusNap
//
//  B12: "Despiértame en Casa con BusNap". Un atajo por viaje guardado para
//  Siri, Atajos y Spotlight. Se dona al iniciar cada viaje para que iOS lo
//  sugiera a la hora de siempre.
//

import AppIntents

/// Un viaje guardado, como opción de un atajo.
struct FavoriteEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Viaje guardado"
    static let defaultQuery = FavoriteQuery()

    let id: String
    let name: String
    let icon: String

    init(_ destination: Destination) {
        id = PlaceFeedback.key(for: destination)
        name = destination.name ?? "Viaje guardado"
        icon = destination.icon ?? "star.fill"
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
        UserDefaultsPreferencesStore().loadFavorites().map(FavoriteEntity.init)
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

struct BusNapShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTripIntent(),
                    phrases: ["Despiértame en \(\.$favorite) con \(.applicationName)",
                              "Avísame en \(\.$favorite) con \(.applicationName)",
                              "Inicia mi viaje a \(\.$favorite) en \(.applicationName)"],
                    shortTitle: "Despiértame en…",
                    systemImageName: "moon.zzz.fill")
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
}
