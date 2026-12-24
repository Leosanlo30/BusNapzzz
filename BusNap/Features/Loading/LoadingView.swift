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

    // MARK: Medidas (puntos por metro, igual que en `scene.js`)

    /// 30 m de calle miden 559 pt a lo ancho.
    private static let tileWidth: CGFloat = 559
    private static let unit: CGFloat = 559 / (30 * 0.866_025_4)

    /// De metros a pantalla: `s` hacia adelante, `r` hacia la banqueta, `z` arriba.
    private static func point(_ s: CGFloat, _ r: CGFloat, _ z: CGFloat = 0) -> CGPoint {
        CGPoint(x: (s - r) * 0.866_025_4 * unit, y: (s + r) * 0.5 * unit - z * unit)
    }

    /// El costado del autobús, visto en perspectiva isométrica.
    private static let sidePlane = CGAffineTransform(a: 0.866_025_4, b: 0.5, c: 0, d: -1, tx: 0, ty: 0)

    // MARK: Capas

    private let background = CALayer()
    /// Origen: el centro de la calle, a la mitad del autobús.
    private let world = CALayer()
    private let farStreet = CALayer()
    private let nearStreet = CALayer()
    private let bus = CALayer()
    private var wheels: [CALayer] = []
    private let door = CALayer()
    private var doorLeaves: [CALayer] = []
    private let sign = CALayer()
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

    private func image(_ name: String) -> CALayer {
        let layer = CALayer()
        if let image = UIImage(named: "Loading/\(name)") {
            layer.contents = image.cgImage
            layer.contentsScale = image.scale
            layer.bounds.size = image.size
        }
        layer.anchorPoint = .zero
        return layer
    }

    private func buildScene() {
        let backdrop = UIImage(named: "Loading/background")
        background.contents = backdrop?.cgImage
        background.contentsGravity = .resizeAspectFill
        layer.addSublayer(background)
        layer.addSublayer(world)

        world.addSublayer(farStreet)
        let shadow = image("shadow")
        shadow.position = CGPoint(x: -151, y: -130)
        world.addSublayer(shadow)
        world.addSublayer(bus)
        world.addSublayer(nearStreet)

        let body = image("bus")
        body.position = CGPoint(x: -151, y: -130)
        bus.addSublayer(body)
        buildWheels()
        buildDoor()

        track.backgroundColor = UIColor.white.withAlphaComponent(0.28).cgColor
        fill.backgroundColor = UIColor.white.cgColor
        for bar in [track, fill] {
            bar.anchorPoint = CGPoint(x: 0, y: 0.5)
            bar.cornerRadius = 3.5
            layer.addSublayer(bar)
        }
    }

    private func buildWheels() {
        for s: CGFloat in [-3.05, 2.35] {
            let plane = CALayer()
            plane.position = Self.point(s, 2.94, 0.52)
            plane.setAffineTransform(Self.sidePlane)
            let wheel = image("wheel")
            wheel.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            plane.addSublayer(wheel)
            // Fuera de `bus`: la carrocería se mece, las llantas no.
            world.insertSublayer(plane, above: bus)
            wheels.append(wheel)
        }
    }

    /// Puerta delantera: luz ámbar detrás de dos hojas que se recogen.
    private func buildDoor() {
        let u = Self.unit
        door.position = Self.point(3.22, 2.92, 0.55)
        door.setAffineTransform(Self.sidePlane)
        let light = CALayer()
        light.frame = CGRect(x: 0, y: 0, width: 1.12 * u, height: 2 * u)
        light.backgroundColor = UIColor(red: 1, green: 0.78, blue: 0.4, alpha: 1).cgColor
        door.addSublayer(light)
        for isRight in [false, true] {
            let leaf = CALayer()
            leaf.anchorPoint = CGPoint(x: isRight ? 1 : 0, y: 0)
            leaf.bounds.size = CGSize(width: 0.56 * u, height: 2 * u)
            leaf.position = CGPoint(x: isRight ? 1.12 * u : 0, y: 0)
            leaf.backgroundColor = UIColor(red: 0.137, green: 0.114, blue: 0.482, alpha: 1).cgColor
            door.addSublayer(leaf)
            doorLeaves.append(leaf)
        }
        door.isHidden = true
        bus.addSublayer(door)
    }

    /// Repite la calle hasta cubrir el ancho de la pantalla durante todo el recorrido.
    private func layStreet(width: CGFloat) {
        guard farStreet.sublayers == nil else { return }
        let step = CGPoint(x: Self.tileWidth, y: Self.tileWidth * 0.577_350_3)
        let last = Int((width / Self.tileWidth).rounded(.up)) + 1
        for index in -1...last {
            let offset = CGPoint(x: step.x * CGFloat(index), y: step.y * CGFloat(index))
            let far = image("back")
            far.position = CGPoint(x: offset.x - 216, y: offset.y - 380)
            farStreet.addSublayer(far)
            let near = image("front")
            near.position = CGPoint(x: offset.x - 216, y: offset.y - 135)
            nearStreet.addSublayer(near)
        }
        for index in -1...last {
            let car = image("car")
            car.name = "car"
            let at = Self.point(9, 0)
            car.position = CGPoint(x: at.x + step.x * CGFloat(index) - 36, y: at.y + step.y * CGFloat(index) - 95)
            farStreet.addSublayer(car)
        }
        // El letrero de la parada donde se detiene.
        let badge = image("sign")
        badge.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        sign.addSublayer(badge)
        sign.position = Self.point(7.7, 3.75, 2.95)
        sign.opacity = 0
        nearStreet.addSublayer(sign)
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
        layStreet(width: bounds.width / scale)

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

        if !isStill { drive() }
        after(isMapReady ? LoadingDrive.minimumTime : LoadingDrive.timeout) { [weak self] in self?.arrive() }
    }

    private func drive() {
        let lap = LoadingDrive.period / LoadingDrive.speed
        let end = Self.point(-LoadingDrive.period, 0)
        let scroll = loop("position", from: CGPoint.zero, to: end, duration: lap)
        scroll.timeOffset = LoadingDrive.start / LoadingDrive.speed
        farStreet.add(scroll, forKey: "drive")
        nearStreet.add(scroll, forKey: "drive")

        for wheel in wheels {
            // Radio de 0.52 m; el eje vertical del costado está invertido.
            wheel.add(loop("transform.rotation.z", from: 0, to: -2 * CGFloat.pi,
                           duration: 2 * .pi * 0.52 / LoadingDrive.speed), forKey: "roll")
        }
        for car in farStreet.sublayers ?? [] where car.name == "car" {
            let move = loop("transform.translation", from: CGSize.zero,
                            to: CGSize(width: end.x, height: end.y), duration: LoadingDrive.period / 7)
            car.add(move, forKey: "move")
        }
        let sway = loop("position.y", from: -0.45, to: 0.45, duration: 0.25)
        sway.autoreverses = true
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bus.add(sway, forKey: "sway")

        let drift = loop("transform", from: CATransform3DMakeTranslation(-bounds.width * 0.03, bounds.height * 0.02, 0),
                         to: CATransform3DRotate(CATransform3DMakeTranslation(bounds.width * 0.03, -bounds.height * 0.02, 0), 0.03, 0, 0, 1),
                         duration: 5)
        drift.autoreverses = true
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        background.add(drift, forKey: "drift")
    }

    private func loop(_ keyPath: String, from: Any, to: Any, duration: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        return animation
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
        if !isStill { brake(stop) }

        let finish = CABasicAnimation(keyPath: "bounds.size.width")
        finish.fromValue = fill.presentation()?.bounds.width ?? fill.bounds.width
        finish.duration = duration
        finish.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        setWithoutAnimation { fill.bounds.size.width = track.bounds.width }
        fill.add(finish, forKey: "progress")

        after(duration) { [weak self] in
            guard let self else { return }
            if !isStill { openDoor() }
            after(isStill ? 0.1 : LoadingDrive.hold) { [weak self] in self?.onFinish() }
        }
    }

    private func brake(_ stop: LoadingDrive.Arrival) {
        let curve = CAMediaTimingFunction(controlPoints: 1 / 3, Float(stop.firstControlY), 2 / 3, 1)
        // En la parada la calle queda en −30 m, que se ve igual que en 0.
        let end = Self.point(-LoadingDrive.period, 0)
        let from = Self.point(-(LoadingDrive.period - stop.distance), 0)
        for street in [farStreet, nearStreet] {
            let slow = CABasicAnimation(keyPath: "position")
            slow.fromValue = from
            slow.duration = stop.duration
            slow.timingFunction = curve
            setWithoutAnimation { street.position = end }
            street.add(slow, forKey: "drive")
        }
        // El letrero dorado es el de esta parada: un periodo más adelante.
        setWithoutAnimation {
            let at = Self.point(7.7, 3.75, 2.95)
            sign.position = CGPoint(x: at.x - end.x, y: at.y - end.y)
        }
        for wheel in wheels {
            let angle = (wheel.presentation()?.value(forKeyPath: "transform.rotation.z") as? CGFloat) ?? 0
            let roll = CABasicAnimation(keyPath: "transform.rotation.z")
            roll.fromValue = angle
            roll.toValue = angle - stop.distance / 0.52
            roll.duration = stop.duration
            roll.timingFunction = curve
            roll.fillMode = .forwards
            roll.isRemovedOnCompletion = false
            wheel.add(roll, forKey: "roll")
        }
    }

    private func openDoor() {
        bus.removeAnimation(forKey: "sway")
        setWithoutAnimation {
            door.isHidden = false
            sign.opacity = 1
        }
        for leaf in doorLeaves {
            let open = CABasicAnimation(keyPath: "transform.scale.x")
            open.fromValue = 1
            open.duration = 0.3
            open.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            setWithoutAnimation { leaf.transform = CATransform3DMakeScale(0.2, 1, 1) }
            leaf.add(open, forKey: "open")
        }
        let pop = CASpringAnimation(perceptualDuration: 0.35, bounce: 0.4)
        pop.keyPath = "transform.scale"
        pop.fromValue = 0.645 // el tamaño del letrero blanco que tapa
        pop.toValue = 1
        sign.add(pop, forKey: "pop")
        let rise = CASpringAnimation(perceptualDuration: 0.35, bounce: 0.4)
        rise.keyPath = "position.y"
        rise.fromValue = sign.position.y
        rise.toValue = sign.position.y - 8
        setWithoutAnimation { sign.position.y -= 8 }
        sign.add(rise, forKey: "rise")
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
