//
//  MockLocationManager.swift
//  BusNapTests
//
//  Created by Leonardo Ariel San Martin Lopez  on 10/07/26.
//

import Foundation
import CoreLocation
@testable import BusNap

// Aislamos el Mock en el MainActor para cumplir el contrato seguro del protocolo
@MainActor
final class MockLocationManager: LocationManaging {

    var permissionState: LocationPermissionState
    var distanceToDestination: CLLocationDistance? = nil
    /// Dónde estaba el usuario la última vez, sin encender el GPS.
    var lastKnownCoordinate: CLLocationCoordinate2D? = CLLocationCoordinate2D(latitude: 21.0, longitude: -89.6)

    var recordsRoute = false

    // Banderas espía para saber qué llamó el ViewModel
    var didRequestAuthorization = false
    private(set) var isTracking = false
    private(set) var trackingDestination: CLLocationCoordinate2D?

    private var locationHandler: ((CLLocation) -> Void)?
    private var authorizationHandler: ((LocationPermissionState) -> Void)?
    private var failureHandler: (() -> Void)?

    init(initialState: LocationPermissionState = .notDetermined) {
        self.permissionState = initialState
    }

    func requestWhenInUseAuthorization() {
        didRequestAuthorization = true
    }

    func requestAlwaysAuthorization() {
        didRequestAuthorization = true
    }

    func enableEcoMode() {}

    func disableEcoMode() {}

    func setLocationHandler(_ handler: @escaping (CLLocation) -> Void) {
        locationHandler = handler
    }

    func setAuthorizationHandler(_ handler: @escaping (LocationPermissionState) -> Void) {
        authorizationHandler = handler
    }

    func setFailureHandler(_ handler: @escaping () -> Void) {
        failureHandler = handler
    }

    func startTracking(to coordinate: CLLocationCoordinate2D) {
        isTracking = true
        trackingDestination = coordinate
    }

    func stopTracking() {
        isTracking = false
        trackingDestination = nil
        distanceToDestination = nil
    }

    // MARK: - Simulación

    /// Simula que el usuario responde al diálogo de permisos.
    func simulateAuthorization(_ state: LocationPermissionState) {
        permissionState = state
        authorizationHandler?(state)
    }

    /// Simula una lectura de GPS en un punto concreto.
    func simulateLocation(at coordinate: CLLocationCoordinate2D, distanceToDestination distance: CLLocationDistance,
                          speed: CLLocationSpeed = -1) {
        distanceToDestination = distance
        lastKnownCoordinate = coordinate
        locationHandler?(CLLocation(coordinate: coordinate, altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 10,
                                    course: -1, speed: speed, timestamp: .now))
    }

    /// Simula una lectura de GPS a `distance` metros del destino.
    func simulateLocation(distanceToDestination distance: CLLocationDistance, speed: CLLocationSpeed = -1) {
        distanceToDestination = distance
        locationHandler?(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 21.0, longitude: -89.6),
                                    altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 10,
                                    course: -1, speed: speed, timestamp: .now))
    }

    /// Simula que iOS no consigue ubicación (`kCLErrorLocationUnknown`).
    /// Una posición tal cual, con su hora.
    func simulateLocation(_ location: CLLocation) {
        lastKnownCoordinate = location.coordinate
        locationHandler?(location)
    }

    func simulateFailure() {
        failureHandler?()
    }
}
