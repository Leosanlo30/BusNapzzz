//
//  StreetScene.swift
//  BusNap
//
//  El autobús y su calle, en capas de Core Animation: las mueve el sistema, no
//  el hilo principal. La usan la pantalla de carga (`Loading`) y la alarma
//  (`Dawn`), con las mismas piezas en otros colores.
//

import UIKit

final class StreetScene {

    /// Origen: el centro de la calle, a la mitad del autobús.
    let layer = CALayer()

    /// Carpeta de las piezas en `Assets.xcassets`.
    private let folder: String
    private let farStreet = CALayer()
    private let nearStreet = CALayer()
    /// Todo lo que avanza junto: sombra, carrocería y llantas.
    private let vehicle = CALayer()
    private let bus = CALayer()
    private var wheels: [CALayer] = []
    private let door = CALayer()
    private var doorLeaves: [CALayer] = []
    private let sign = CALayer()

    init(folder: String) {
        self.folder = folder
        layer.addSublayer(farStreet)
        layer.addSublayer(vehicle)
        layer.addSublayer(nearStreet)

        let shadow = image("shadow")
        shadow.position = CGPoint(x: -151, y: -130)
        vehicle.addSublayer(shadow)
        vehicle.addSublayer(bus)
        let body = image("bus")
        body.position = CGPoint(x: -151, y: -130)
        bus.addSublayer(body)
        buildWheels()
        buildDoor()
    }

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

    // MARK: Construcción

    private func image(_ name: String) -> CALayer {
        let layer = CALayer()
        if let image = UIImage(named: "\(folder)/\(name)") {
            layer.contents = image.cgImage
            layer.contentsScale = image.scale
            layer.bounds.size = image.size
        }
        layer.anchorPoint = .zero
        return layer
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
            vehicle.insertSublayer(plane, above: bus)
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
    func layStreet(width: CGFloat) {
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

    // MARK: Movimiento

    /// Arranca como si ya llevara `start` metros recorridos.
    func drive(from start: Double) {
        let lap = LoadingDrive.period / LoadingDrive.speed
        let end = Self.point(-LoadingDrive.period, 0)
        let scroll = Self.loop("position", from: CGPoint.zero, to: end, duration: lap)
        scroll.timeOffset = start / LoadingDrive.speed
        farStreet.add(scroll, forKey: "drive")
        nearStreet.add(scroll, forKey: "drive")

        for wheel in wheels {
            // Radio de 0.52 m; el eje vertical del costado está invertido.
            wheel.add(Self.loop("transform.rotation.z", from: 0, to: -2 * CGFloat.pi,
                                duration: 2 * .pi * 0.52 / LoadingDrive.speed), forKey: "roll")
        }
        for car in farStreet.sublayers ?? [] where car.name == "car" {
            let move = Self.loop("transform.translation", from: CGSize.zero,
                                 to: CGSize(width: end.x, height: end.y), duration: LoadingDrive.period / 7)
            car.add(move, forKey: "move")
        }
        let sway = Self.loop("position.y", from: -0.45, to: 0.45, duration: 0.25)
        sway.autoreverses = true
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bus.add(sway, forKey: "sway")
    }

    /// El autobús entra desde fuera de la pantalla y alcanza su lugar.
    func enter(duration: Double) {
        let samples = (0...30).map { Double($0) / 30 }
        let entrance = CAKeyframeAnimation(keyPath: "position")
        entrance.values = samples.map { Self.point(-22 * pow(1 - $0, 2.6), 0) }
        entrance.duration = duration
        vehicle.add(entrance, forKey: "enter")
    }

    static func loop(_ keyPath: String, from: Any, to: Any, duration: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        return animation
    }

    /// Frena en la parada que calculó `LoadingDrive.arrival`.
    func brake(_ stop: LoadingDrive.Arrival) {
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

    /// Ya en la parada, sin movimiento: puerta abierta y letrero encendido.
    func park() {
        setWithoutAnimation {
            door.isHidden = false
            sign.opacity = 1
            for leaf in doorLeaves { leaf.transform = CATransform3DMakeScale(0.2, 1, 1) }
        }
    }

    func openDoor() {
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
}
