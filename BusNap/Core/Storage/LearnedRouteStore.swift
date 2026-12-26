//
//  LearnedRouteStore.swift
//  BusNap
//

import Foundation

/// El viaje que se está aprendiendo, por si iOS cierra la app a medio camino.
nonisolated struct TraceInProgress: Codable, Equatable, Sendable {
    var destination: Destination
    var points: [TracePoint] = []
}

/// Las rutas que enseñaste. Solo en el teléfono.
protocol LearnedRouteStoring {
    func loadRoutes() -> [LearnedRoute]
    func saveRoutes(_ routes: [LearnedRoute])
    func loadTrace() -> TraceInProgress?
    /// `nil` la borra.
    func saveTrace(_ trace: TraceInProgress?)
}

struct FileLearnedRouteStore: LearnedRouteStoring {
    private let folder: URL

    init(folder: URL = Self.standard) {
        self.folder = folder
    }

    private static var standard: URL {
        #if DEBUG
        // Las pruebas y capturas empiezan sin nada aprendido y no tocan lo tuyo.
        if DemoLaunch.mode?.hasPrefix("learn") == true { return .temporaryDirectory.appending(path: UUID().uuidString) }
        #endif
        return .applicationSupportDirectory.appending(path: "Rutas aprendidas")
    }

    func loadRoutes() -> [LearnedRoute] { load("rutas") ?? [] }
    func saveRoutes(_ routes: [LearnedRoute]) { save(routes.isEmpty ? nil : routes, "rutas") }
    func loadTrace() -> TraceInProgress? { load("viaje") }
    func saveTrace(_ trace: TraceInProgress?) { save(trace, "viaje") }

    private func file(_ name: String) -> URL { folder.appending(path: "\(name).json") }

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: file(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T?, _ name: String) {
        guard let value else { try? FileManager.default.removeItem(at: file(name)); return }
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Durante el viaje el teléfono va bloqueado: se tiene que poder escribir.
        try? data.write(to: file(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
