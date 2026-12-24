//
//  BusMark.swift
//  BusNap
//
//  El frente del autobús con la luna en el parabrisas: el ícono de la app en un
//  solo color. Es la firma de BusNap: el botón que inicia y tu camión en el viaje.
//

import SwiftUI

nonisolated struct BusMark: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        return Self.unit.applying(CGAffineTransform(translationX: rect.midX - side / 2, y: rect.midY - side / 2)
            .scaledBy(x: side / 1024, y: side / 1024))
    }

    /// El dibujo de `AppIcon.icon` ajustado para leerse a 20 pt: faros más
    /// grandes y llantas, para que se vea un autobús y no solo una luna.
    private static let unit: Path = {
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous)
        }

        let body = box(62, 0, 900, 900, 190)
            .union(box(150, 820, 180, 204, 60)).union(box(694, 820, 180, 204, 60))
            .union(box(0, 250, 120, 230, 50)).union(box(904, 250, 120, 230, 50))

        var windshield = Path()
        windshield.move(to: CGPoint(x: 160, y: 190))
        windshield.addQuadCurve(to: CGPoint(x: 250, y: 100), control: CGPoint(x: 160, y: 100))
        windshield.addLine(to: CGPoint(x: 774, y: 100))
        windshield.addQuadCurve(to: CGPoint(x: 864, y: 190), control: CGPoint(x: 864, y: 100))
        windshield.addLine(to: CGPoint(x: 864, y: 560))
        windshield.addQuadCurve(to: CGPoint(x: 160, y: 560), control: CGPoint(x: 512, y: 660))
        windshield.closeSubpath()

        let moon = Path(ellipseIn: CGRect(x: 210, y: 140, width: 540, height: 540))
            .subtracting(Path(ellipseIn: CGRect(x: 385, y: 85, width: 460, height: 460)))

        let lights = box(160, 706, 190, 104, 44).union(box(674, 706, 190, 104, 44))
        return body.subtracting(windshield.subtracting(moon)).subtracting(lights)
    }()
}
