//
//  LoadingView.swift
//  BusNap
//
//  Pantalla de carga, solo la primera vez: el autobús avanza por la calle mientras carga el mapa y,
//  al terminar, se detiene en la parada. Las piezas salen de
//  `Design/animaciones/A3-fuente/exportar.py`.
//
//  Todo son capas de Core Animation: las mueve el sistema, no el hilo
//  principal, así que no se traba aunque el mapa esté cargando.
//

import SwiftUI
import UIKit

struct LoadingView: View {
    /// El mapa ya apareció debajo.
    let isReady: Bool
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LoadingScene(isReady: isReady, isStill: reduceMotion, onFinish: onFinish)
            .ignoresSafeArea()
            .accessibilityElement()
            .accessibilityLabel("Cargando el mapa")
            .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct LoadingScene: UIViewRepresentable {
    let isReady: Bool
    let isStill: Bool
    let onFinish: () -> Void

    func makeUIView(context: Context) -> LoadingSceneView {
        LoadingSceneView(isStill: isStill, onFinish: onFinish)
    }

    func updateUIView(_ view: LoadingSceneView, context: Context) {
        if isReady { view.mapIsReady() }
    }
}

final class LoadingSceneView: UIView {

    // MARK: Capas

    private let background = CALayer()
    private let street = StreetScene(folder: "Loading")
    private var world: CALayer { street.layer }
    private let track = CALayer()
    private let fill = CALayer()

    private let isStill: Bool
    private let onFinish: () -> Void
    private var startedAt: CFTimeInterval?
    private var isMapReady = false
    private var isArriving = false
    private var displayLink: CADisplayLink?
    private var refreshes = 0
    private var tasks: [Task<Void, Never>] = []

    init(isStill: Bool, onFinish: @escaping () -> Void) {
        self.isStill = isStill
        self.onFinish = onFinish
        super.init(frame: .zero)
        backgroundColor = UIColor(named: "Loading/base")
        clipsToBounds = true
        buildScene()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    // MARK: Construcción

    private func buildScene() {
        let backdrop = UIImage(named: "Loading/background")
        background.contents = backdrop?.cgImage
        background.contentsGravity = .resizeAspectFill
        layer.addSublayer(background)
        layer.addSublayer(world)

        track.backgroundColor = UIColor.white.withAlphaComponent(0.28).cgColor
        fill.backgroundColor = UIColor.white.cgColor
        for bar in [track, fill] {
            bar.anchorPoint = CGPoint(x: 0, y: 0.5)
            bar.cornerRadius = 3.5
            layer.addSublayer(bar)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Diseñada para 414 × 896 (iPhone 11); en iPad crece sin pasarse.
        let scale = min(max(min(bounds.width / 414, bounds.height / 896), 0.9), 1.6)
        // Un poco más grande que la pantalla, para que el fondo pueda moverse.
        background.bounds.size = CGSize(width: bounds.width * 1.12, height: bounds.height * 1.12)
        background.position = CGPoint(x: bounds.midX, y: bounds.midY)
        world.position = CGPoint(x: bounds.midX + 9 * scale, y: bounds.height * 0.446)
        world.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        street.layStreet(width: bounds.width / scale)

        let barWidth = 240 * scale
        track.bounds.size = CGSize(width: barWidth, height: 7)
        track.position = CGPoint(x: bounds.midX - barWidth / 2, y: bounds.height * 0.874)
        fill.position = track.position
        CATransaction.commit()
        waitForFirstFrame()
    }

    // MARK: Movimiento

    /// Al abrir la app, iOS tarda en mostrar el primer cuadro. El reloj empieza
    /// cuando la pantalla ya se refresca, para que se vea avanzar al autobús.
    private func waitForFirstFrame() {
        guard displayLink == nil, startedAt == nil, window != nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(screenRefreshed))
        link.add(to: .main, forMode: .common)
        displayLink = link
        for item in [background, world, track, fill] { item.opacity = 0 }
    }

    @objc private func screenRefreshed() {
        refreshes += 1
        guard refreshes == 2 else { return }
        displayLink?.invalidate()
        start()
    }

    private func start() {
        startedAt = CACurrentMediaTime()
        setWithoutAnimation { for item in [background, world, track, fill] { item.opacity = 1 } }
        // La pantalla de arranque de iOS es de este mismo azul: la escena
        // aparece sobre él sin destello.
        let appear = CABasicAnimation(keyPath: "opacity")
        appear.fromValue = 0
        appear.duration = 0.25
        for item in [background, world, track, fill] { item.add(appear, forKey: "appear") }

        let bar = CAKeyframeAnimation(keyPath: "bounds.size.width")
        let samples = (0...20).map { Double($0) / 20 * LoadingDrive.timeout }
        bar.values = samples.map { max(7, track.bounds.width * LoadingDrive.progress(at: $0)) }
        bar.duration = LoadingDrive.timeout
        bar.fillMode = .forwards
        bar.isRemovedOnCompletion = false
        fill.bounds.size = CGSize(width: 7, height: 7)
        fill.add(bar, forKey: "progress")

        if !isStill {
            street.drive(from: LoadingDrive.start)
            driftBackground()
        }
        after(isMapReady ? LoadingDrive.minimumTime : LoadingDrive.timeout) { [weak self] in self?.arrive() }
    }

    private func driftBackground() {
        let drift = StreetScene.loop("transform", from: CATransform3DMakeTranslation(-bounds.width * 0.03, bounds.height * 0.02, 0),
                         to: CATransform3DRotate(CATransform3DMakeTranslation(bounds.width * 0.03, -bounds.height * 0.02, 0), 0.03, 0, 0, 1),
                         duration: 5)
        drift.autoreverses = true
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        background.add(drift, forKey: "drift")
    }

    /// El mapa apareció: se frena en la siguiente parada.
    func mapIsReady() {
        guard !isMapReady else { return }
        isMapReady = true
        // Si aún no se ve nada, `start` cuenta el tiempo mínimo.
        guard let startedAt else { return }
        let elapsed = CACurrentMediaTime() - startedAt
        after(max(0, LoadingDrive.minimumTime - elapsed)) { [weak self] in self?.arrive() }
    }

    private func arrive() {
        guard !isArriving else { return }
        isArriving = true
        let elapsed = startedAt.map { CACurrentMediaTime() - $0 } ?? 0
        let stop = LoadingDrive.arrival(from: LoadingDrive.start + LoadingDrive.speed * elapsed)
        let duration = isStill ? 0.3 : stop.duration
        if !isStill { street.brake(stop) }

        let finish = CABasicAnimation(keyPath: "bounds.size.width")
        finish.fromValue = fill.presentation()?.bounds.width ?? fill.bounds.width
        finish.duration = duration
        finish.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        setWithoutAnimation { fill.bounds.size.width = track.bounds.width }
        fill.add(finish, forKey: "progress")

        after(duration) { [weak self] in
            guard let self else { return }
            if !isStill { street.openDoor() }
            after(isStill ? 0.1 : LoadingDrive.hold) { [weak self] in self?.onFinish() }
        }
    }

    private func setWithoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private func after(_ seconds: Double, _ action: @escaping () -> Void) {
        tasks.append(Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            action()
        })
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            tasks.forEach { $0.cancel() }
            displayLink?.invalidate()
        }
    }
}

#Preview {
    LoadingView(isReady: false) {}
}
