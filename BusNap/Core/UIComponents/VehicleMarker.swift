//
//  VehicleMarker.swift
//  BusNap
//
//  Lo que te representa en el mapa durante el viaje: el autobús, un coche o,
//  a pie, la flecha de navegación de Apple.
//
//  Es un modelo 3D (SceneKit), pero no se renderiza en vivo: cada ángulo se
//  dibuja una sola vez a una imagen y se guarda. Moverlo después cuesta lo
//  mismo que mostrar una foto. Con el modo de ahorro de batería de iOS se
//  usa un autobús plano en 2D y no se crea nada en 3D.
//

import SwiftUI
import SceneKit
import CoreLocation
import Observation

// MARK: - Kind

/// La figura sigue a la forma de viajar elegida en Configuración.
nonisolated enum VehicleKind: Equatable, Sendable {
    case bus, car, walker

    init(_ mode: TravelMode) {
        switch mode {
        case .transit: self = .bus
        case .automobile: self = .car
        case .walking: self = .walker
        }
    }

    /// Símbolo para la tira del viaje. La flecha se gira para mirar a la derecha.
    var symbol: String {
        switch self {
        case .bus: "bus.fill"
        case .car: "car.fill"
        case .walker: "location.north.fill"
        }
    }

    var accessibilityName: String {
        switch self {
        case .bus: "Tu autobús"
        case .car: "Tu coche"
        case .walker: "Tu ubicación"
        }
    }
}

// MARK: - Marker

struct VehicleMarker: View {
    var kind: VehicleKind = .bus
    /// Hacia dónde apunta en pantalla, en grados (0 = arriba, sentido horario).
    /// `nil` si el GPS no da rumbo: se queda como estaba.
    let angle: Double?
    /// Inclinación de la cámara del mapa, en grados (0 = vista cenital).
    var pitch: Double = 0
    var size: CGFloat = 64

    @State private var lastAngle: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let power = PowerMonitor.shared

    var body: some View {
        let current = angle ?? lastAngle
        content(angle: current)
            .frame(width: size, height: size)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: current)
            .onChange(of: angle) { _, newAngle in
                if let newAngle { lastAngle = newAngle }
            }
            .accessibilityElement()
            .accessibilityLabel(kind.accessibilityName)
    }

    @ViewBuilder
    private func content(angle: Double) -> some View {
        if kind == .walker {
            // Del tamaño del punto azul de Mapas, no del de un vehículo.
            WalkerArrow(size: size * 0.38)
                .rotationEffect(.degrees(angle))
        } else if !power.isLowPower,
                  let sprite = BusSpriteRenderer.shared.sprite(kind: kind, heading: angle, pitch: pitch) {
            // La imagen está hecha cada 10°: el resto se gira en 2D (≤ 5°, no se nota).
            Image(uiImage: sprite.image)
                .resizable()
                .rotationEffect(.degrees(remainder(angle - sprite.heading, 360)))
        } else if kind == .car {
            FlatBus(windows: false)
                .frame(width: size * 0.32, height: size * 0.56)
                .rotationEffect(.degrees(angle))
        } else {
            FlatBus()
                .frame(width: size * 0.36, height: size * 0.78)
                .rotationEffect(.degrees(angle))
        }
    }
}

// MARK: - A pie

/// La flecha de navegación de Apple (`location.north.fill`) sobre un círculo
/// blanco, como en Mapas. No hay figura de persona: la flecha dice hacia dónde vas.
private struct WalkerArrow: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "location.north.fill")
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(AppConstants.Colors.primaryAccent)
            .frame(width: size, height: size)
            .background(Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 3, y: 2))
    }
}

extension VehicleMarker {
    /// Ángulo en pantalla a partir del rumbo del GPS y de la orientación del mapa.
    static func screenAngle(course: CLLocationDirection?, speed: CLLocationSpeed?, cameraHeading: CLLocationDirection) -> Double? {
        // Parado o sin rumbo válido: el GPS da direcciones al azar.
        guard let course, course >= 0, (speed ?? 0) > 0.8 else { return nil }
        return course - cameraHeading
    }
}

// MARK: - Flat fallback

/// Vehículo visto desde arriba, en 2D. Para el modo de ahorro de batería.
/// Sin claraboya es un coche.
private struct FlatBus: View {
    var windows = true

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: w * 0.3, style: .continuous)
                    .fill(Color.moonlight)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                // Parabrisas: marca el frente.
                RoundedRectangle(cornerRadius: w * 0.18, style: .continuous)
                    .fill(Color.night)
                    .frame(width: w * 0.76, height: h * 0.16)
                    .padding(.top, h * 0.05)
                // Techo.
                RoundedRectangle(cornerRadius: w * 0.14, style: .continuous)
                    .fill(.white.opacity(windows ? 0.55 : 0.3))
                    .frame(width: w * 0.5, height: h * (windows ? 0.5 : 0.36))
                    .padding(.top, h * 0.32)
            }
            .overlay(RoundedRectangle(cornerRadius: w * 0.3, style: .continuous).stroke(Color.night, lineWidth: 1.5))
        }
    }
}

// MARK: - Power

/// Sigue el modo de ahorro de batería de iOS.
@MainActor
@Observable
final class PowerMonitor {
    static let shared = PowerMonitor()

    private(set) var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private init() {
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                PowerMonitor.shared.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}

// MARK: - 3D sprites

/// Dibuja el modelo 3D a imágenes y las guarda: una por ángulo (cada 10°) e
/// inclinación (cada 15°). Como máximo 36 × 5 imágenes pequeñas.
@MainActor
final class BusSpriteRenderer {
    static let shared = BusSpriteRenderer()

    struct Sprite {
        let image: UIImage
        /// Ángulo con el que se dibujó.
        let heading: Double
    }

    private struct Key: Hashable {
        let kind: VehicleKind
        let heading: Int
        let pitch: Int
    }

    private static let headingStep = 10
    private static let pitchStep = 15
    /// Lado de la imagen en píxeles (64 pt a 3×).
    private static let pixelSize: CGFloat = 192

    private var cache: [Key: Sprite] = [:]
    private let scene = SCNScene()
    private let bus = BusSpriteRenderer.makeBus()
    private let car = BusSpriteRenderer.makeCar()
    private let pivot = SCNNode()
    private lazy var renderer: SCNRenderer? = {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = pivot.childNodes.first
        return renderer
    }()

    private init() {
        scene.background.contents = UIColor.clear
        scene.rootNode.addChildNode(bus)
        scene.rootNode.addChildNode(car)
        setUpCamera()
        setUpLights()
    }

    func sprite(kind: VehicleKind = .bus, heading: Double, pitch: Double) -> Sprite? {
        guard kind != .walker else { return nil }
        let step = Double(Self.headingStep)
        let h = ((Int((heading / step).rounded()) * Self.headingStep) % 360 + 360) % 360
        let p = min(60, max(0, Int((pitch / Double(Self.pitchStep)).rounded()) * Self.pitchStep))
        let key = Key(kind: kind, heading: h, pitch: p)
        if let cached = cache[key] { return cached }
        guard let renderer else { return nil }

        let model = kind == .car ? car : bus
        bus.isHidden = model !== bus
        car.isHidden = model !== car
        model.eulerAngles.y = -Float(h) * .pi / 180
        // 90° de elevación = vista desde arriba; el mapa inclinado la baja.
        pivot.eulerAngles.x = -Float(90 - p) * .pi / 180
        let size = CGSize(width: Self.pixelSize, height: Self.pixelSize)
        let snapshot = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        guard let cgImage = snapshot.cgImage else { return nil }

        let sprite = Sprite(image: UIImage(cgImage: cgImage, scale: 3, orientation: .up),
                        heading: Double(h))
        cache[key] = sprite
        return sprite
    }

    // MARK: Escena

    private func setUpCamera() {
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = 7
        camera.zNear = 1
        camera.zFar = 100
        let node = SCNNode()
        node.camera = camera
        node.position = SCNVector3(0, 0, 40)
        pivot.addChildNode(node)
        pivot.position = SCNVector3(0, 1.2, 0)
        scene.rootNode.addChildNode(pivot)
    }

    private func setUpLights() {
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 380
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 750
        sun.light?.castsShadow = true
        sun.light?.shadowMode = .deferred
        sun.light?.shadowColor = UIColor.black.withAlphaComponent(0.4)
        sun.light?.shadowRadius = 6
        sun.light?.shadowSampleCount = 8
        sun.light?.orthographicScale = 10
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 6, 0)
        scene.rootNode.addChildNode(sun)

        // Piso invisible que solo recibe la sombra.
        let floor = SCNFloor()
        floor.reflectivity = 0
        let shadowOnly = SCNMaterial()
        shadowOnly.lightingModel = .shadowOnly
        floor.materials = [shadowOnly]
        scene.rootNode.addChildNode(SCNNode(geometry: floor))
    }

    /// Autobús urbano: 11 m de largo, frente hacia -Z.
    private static func makeBus() -> SCNNode {
        let bus = SCNNode()
        let moonlight = UIColor(Color.moonlight)
        let night = UIColor(Color.night)
        let sunrise = UIColor(Color.sunrise)

        func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, chamfer: CGFloat, color: UIColor,
                 at position: SCNVector3, glow: Bool = false) {
            let geometry = SCNBox(width: w, height: h, length: l, chamferRadius: chamfer)
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.lightingModel = .blinn
            material.specular.contents = UIColor.white.withAlphaComponent(0.25)
            if glow { material.emission.contents = color }
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position = position
            bus.addChildNode(node)
        }

        // Ruedas.
        for x: Float in [-1.2, 1.2] {
            for z: Float in [-3.4, 3.4] {
                let wheel = SCNCylinder(radius: 0.5, height: 0.35)
                wheel.firstMaterial?.diffuse.contents = UIColor(red: 0.10, green: 0.13, blue: 0.20, alpha: 1)
                let node = SCNNode(geometry: wheel)
                node.eulerAngles.z = .pi / 2
                node.position = SCNVector3(x, 0.5, z)
                bus.addChildNode(node)
            }
        }
        // Carrocería.
        box(2.6, 2.4, 11, chamfer: 0.35, color: moonlight, at: SCNVector3(0, 1.55, 0))
        // Ventanas laterales y parabrisas: la franja de noche.
        box(2.66, 0.95, 10.0, chamfer: 0.3, color: night, at: SCNVector3(0, 2.0, 0.1))
        box(2.2, 1.1, 0.12, chamfer: 0.05, color: night, at: SCNVector3(0, 1.95, -5.47))
        // Claraboyas: desde arriba también se lee que es un autobús.
        for z: Float in [-3.2, 3.6] {
            box(1.5, 0.06, 1.2, chamfer: 0.05, color: night, at: SCNVector3(0, 2.9, z))
        }
        // Techo y aire acondicionado.
        box(2.3, 0.2, 9.6, chamfer: 0.1, color: UIColor(red: 0.71, green: 0.82, blue: 1, alpha: 1),
            at: SCNVector3(0, 2.78, 0))
        box(1.4, 0.35, 2.4, chamfer: 0.12, color: UIColor(red: 0.90, green: 0.94, blue: 1, alpha: 1),
            at: SCNVector3(0, 3.0, 1.2))
        // Letrero de ruta y faros ámbar al frente; calaveras atrás.
        box(1.4, 0.28, 0.1, chamfer: 0.04, color: sunrise, at: SCNVector3(0, 2.62, -5.5), glow: true)
        for x: Float in [-0.85, 0.85] {
            box(0.45, 0.28, 0.1, chamfer: 0.08, color: sunrise, at: SCNVector3(x, 0.95, -5.52), glow: true)
            box(0.35, 0.5, 0.1, chamfer: 0.06, color: UIColor(red: 0.85, green: 0.15, blue: 0.2, alpha: 1),
                at: SCNVector3(x * 1.2, 1.1, 5.52), glow: true)
        }
        return bus
    }

    /// Coche compacto, frente hacia -Z. Agrandado para leerse en el mapa,
    /// un poco más chico que el autobús.
    private static func makeCar() -> SCNNode {
        let car = SCNNode()
        let moonlight = UIColor(Color.moonlight)
        let night = UIColor(Color.night)
        let sunrise = UIColor(Color.sunrise)

        func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, chamfer: CGFloat, color: UIColor,
                 at position: SCNVector3, glow: Bool = false) {
            let geometry = SCNBox(width: w, height: h, length: l, chamferRadius: chamfer)
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.lightingModel = .blinn
            material.specular.contents = UIColor.white.withAlphaComponent(0.3)
            if glow { material.emission.contents = color }
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position = position
            car.addChildNode(node)
        }

        for x: Float in [-0.85, 0.85] {
            for z: Float in [-1.35, 1.35] {
                let wheel = SCNCylinder(radius: 0.34, height: 0.26)
                wheel.firstMaterial?.diffuse.contents = UIColor(red: 0.10, green: 0.13, blue: 0.20, alpha: 1)
                let node = SCNNode(geometry: wheel)
                node.eulerAngles.z = .pi / 2
                node.position = SCNVector3(x, 0.34, z)
                car.addChildNode(node)
            }
        }
        // Carrocería baja con cofre y cajuela.
        box(1.8, 0.7, 4.3, chamfer: 0.32, color: moonlight, at: SCNVector3(0, 0.7, 0))
        // Cabina: vidrios de noche y techo claro encima.
        box(1.56, 0.62, 2.1, chamfer: 0.28, color: night, at: SCNVector3(0, 1.3, 0.25))
        box(1.42, 0.1, 1.5, chamfer: 0.05, color: UIColor(red: 0.71, green: 0.82, blue: 1, alpha: 1),
            at: SCNVector3(0, 1.64, 0.3))
        // Faros ámbar al frente; calaveras atrás.
        for x: Float in [-0.6, 0.6] {
            box(0.42, 0.16, 0.08, chamfer: 0.05, color: sunrise, at: SCNVector3(x, 0.82, -2.16), glow: true)
            box(0.38, 0.16, 0.08, chamfer: 0.05, color: UIColor(red: 0.85, green: 0.15, blue: 0.2, alpha: 1),
                at: SCNVector3(x, 0.86, 2.16), glow: true)
        }
        car.scale = SCNVector3(1.9, 1.9, 1.9)
        car.isHidden = true
        return car
    }
}

#Preview {
    HStack(spacing: 20) {
        VehicleMarker(angle: 0)
        VehicleMarker(angle: 45, pitch: 45)
        VehicleMarker(angle: 120, pitch: 30)
        VehicleMarker(kind: .car, angle: 45, pitch: 45)
        VehicleMarker(kind: .walker, angle: 45)
    }
    .padding(40)
    .background(Color.night)
}
