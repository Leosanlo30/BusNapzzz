//
//  Dawn.swift
//  BusNap
//
//  Suena la alarma (A5, `Design/animaciones/A5-llega-la-alarma.mp4`): el punto
//  ámbar del arco se vuelve el sol, sube, y su luz borra la noche en 0.95 s.
//  Aquí están las cuentas y las piezas que dependen del reloj; la pantalla
//  está en `WakeHero`.
//

import SwiftUI
import UIKit

/// Dónde está el sol y hasta dónde llega su luz en el segundo `time`.
nonisolated enum Dawn {
    static let duration = 0.95
    static let sunRadius: CGFloat = 38

    struct Sun: Equatable {
        let center: CGPoint
        let radius: CGFloat
    }

    static func sun(at time: Double, from dot: CGPoint, to slot: CGPoint) -> Sun {
        let rise = ease((time - 0.05) / 0.7)
        let x = ease(rise), y = 1 - pow(1 - rise, 1.7)
        return Sun(center: CGPoint(x: dot.x + (slot.x - dot.x) * x, y: dot.y + (slot.y - dot.y) * y),
                   radius: 10 + (sunRadius - 10) * rise)
    }

    /// La luz siempre alcanza el punto del arco, para que no se vean dos soles,
    /// y al final cubre toda la pantalla.
    static func lightRadius(at time: Double, from dot: CGPoint, to slot: CGPoint, in size: CGSize) -> CGFloat {
        let sun = sun(at: time, from: dot, to: slot).center
        let reach = hypot(max(slot.x, size.width - slot.x), max(slot.y, size.height - slot.y)) * 1.15
        let spread = 8 + reach * pow(ease(time / duration), 1.7)
        return max(spread, hypot(sun.x - dot.x, sun.y - dot.y) + 14)
    }

    static func ease(_ value: Double) -> Double {
        let x = min(max(value, 0), 1)
        return x * x * (3 - 2 * x)
    }
}

/// La parte de la pantalla donde ya es de día.
nonisolated struct Daylight: Shape {
    var time: Double
    let dot: CGPoint
    let slot: CGPoint

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard time < Dawn.duration else { return Path(rect) }
        let center = Dawn.sun(at: time, from: dot, to: slot).center
        let radius = Dawn.lightRadius(at: time, from: dot, to: slot, in: rect.size)
        return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// Lleva la medalla de la campana desde el punto del arco hasta su lugar.
struct SunRise: ViewModifier, Animatable {
    var time: Double
    let dot: CGPoint
    let slot: CGPoint

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func body(content: Content) -> some View {
        let sun = Dawn.sun(at: time, from: dot, to: slot)
        content
            .scaleEffect(sun.radius / Dawn.sunRadius)
            .offset(x: sun.center.x - slot.x, y: sun.center.y - slot.y)
    }
}

/// El resplandor sobre la noche, justo afuera de la luz.
struct SunGlow: View, Animatable {
    var time: Double
    let dot: CGPoint
    let slot: CGPoint

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let radius = Dawn.lightRadius(at: time, from: dot, to: slot, in: proxy.size)
            let center = Dawn.sun(at: time, from: dot, to: slot).center
            RadialGradient(colors: [Color.sunriseDeep.opacity(0.75), Color.sunriseDeep.opacity(0)],
                           center: UnitPoint(x: center.x / max(proxy.size.width, 1), y: center.y / max(proxy.size.height, 1)),
                           startRadius: radius * 0.9, endRadius: radius * 1.25 + 45)
        }
        .blendMode(.screen)
    }
}

// MARK: - La noche, congelada

/// Foto de lo que se veía al sonar. La app borra la distancia en ese instante,
/// así que la pantalla del viaje ya no podría dibujarse igual.
struct NightShot: UIViewRepresentable {
    let shot: UIView

    func makeUIView(context: Context) -> UIView { shot }
    func updateUIView(_ view: UIView, context: Context) {}

    /// `nil` si la app no está a la vista: no hay nada que transformar.
    static func take() -> UIView? {
        guard UIApplication.shared.applicationState == .active else { return nil }
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        return window?.snapshotView(afterScreenUpdates: false)
    }
}

// MARK: - La calle al amanecer

/// El autobús rueda mientras suena la alarma y, al deslizar, frena en la parada.
struct DawnStreet: UIViewRepresentable {
    let isArriving: Bool
    let isStill: Bool
    /// El autobús entra desde fuera de la pantalla junto con la luz.
    let enters: Bool
    let onStop: () -> Void

    func makeUIView(context: Context) -> DawnStreetView {
        DawnStreetView(isParked: isArriving, isStill: isStill, enters: enters)
    }

    func updateUIView(_ view: DawnStreetView, context: Context) {
        view.onStop = onStop
        if isArriving { view.arrive() }
    }
}

final class DawnStreetView: UIView {
    var onStop: () -> Void = {}

    private let street = StreetScene(folder: "Dawn")
    private let isStill: Bool
    private let enters: Bool
    private var startedAt: CFTimeInterval?
    private var isArriving: Bool
    private var stopping: Task<Void, Never>?

    init(isParked: Bool, isStill: Bool, enters: Bool) {
        self.isStill = isStill
        self.enters = enters
        isArriving = isParked
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.addSublayer(street.layer)
        if isParked { street.park() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Diseñada para 414 × 896 (iPhone 11). En pantallas cortas baja un poco
        // más, para no toparse con el texto.
        let scale = min(max(min(bounds.width / 414, bounds.height / 896), 0.7), 1.6) * 0.813
        street.layer.position = CGPoint(x: bounds.midX - 9 * scale,
                                        y: bounds.height * 0.63 + max(0, 896 - bounds.height) * 0.3)
        street.layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        street.layStreet(width: bounds.width / scale)
        CATransaction.commit()
        start()
    }

    private func start() {
        guard startedAt == nil, !isArriving, window != nil else { return }
        startedAt = CACurrentMediaTime()
        guard !isStill else { return }
        street.drive(from: LoadingDrive.start)
        if enters { street.enter(duration: 1.85) }
    }

    func arrive() {
        guard !isArriving else { return }
        isArriving = true
        guard !isStill, let startedAt else {
            street.park()
            return
        }
        let elapsed = CACurrentMediaTime() - startedAt
        let stop = LoadingDrive.arrival(from: LoadingDrive.start + LoadingDrive.speed * elapsed)
        street.brake(stop)
        stopping = Task { [weak self] in
            try? await Task.sleep(for: .seconds(stop.duration))
            guard let self, !Task.isCancelled else { return }
            street.openDoor()
            onStop()
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { stopping?.cancel() }
    }
}
