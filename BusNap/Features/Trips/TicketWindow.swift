//
//  TicketWindow.swift
//  BusNap
//
//  Lo que se ve desde tu asiento: Mérida con el cielo de la hora en que
//  llegaste y la cortina recogida.
//  Las rayas de la calle van en el color de tu ruta. Sale de la propuesta 7,
//  "Ventana", dibujada en Affinity a 1344 × 660: las medidas son las mismas.
//

import SwiftUI

struct TicketWindow: View {
    /// Los colores de tus rutas, en orden. Sin ruta, las rayas van en agua.
    let routes: [Color]
    var sky = TicketSky.dawn

    /// El vidrio que deja ver el hule de la ventana.
    static let glass = CGRect(x: 15, y: 15, width: 1314, height: 630)

    var body: some View {
        Canvas { context, size in
            let scale = size.width / Self.glass.width
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -Self.glass.minX, y: -Self.glass.minY)
            let scene = TicketScene(routes: routes.isEmpty ? [.moonlight] : routes, sky: sky)
            scene.draw(in: &context)
        }
        .aspectRatio(Self.glass.width / Self.glass.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// El dibujo, de atrás hacia adelante.
private struct TicketScene {
    let routes: [Color]
    let sky: TicketSky

    private let width: CGFloat = 1344, height: CGFloat = 660
    private let horizon: CGFloat = 510

    func draw(in context: inout GraphicsContext) {
        heavens(&context)
        city(&context)
        street(&context)
        road(&context)
        curtain(&context)
        reflection(&context)
    }

    // MARK: Cielo

    /// Anillos de luz alrededor del sol o de la luna. Donde va la cifra, el cielo
    /// es parejo: oscuro con letra clara y, de día, claro con letra oscura.
    private func heavens(_ context: inout GraphicsContext) {
        let (ground, center, rings): (Color, CGPoint, [(CGFloat, Color)]) = switch sky {
        case .dawn:
            (.night, CGPoint(x: 900, y: horizon + 10),
             [(1_130, .nightMid), (900, .cenoteDeep), (725, .cenote), (560, .brand), (405, .moonlight),
              (335, .morning), (260, .sunrise), (180, .sunriseDeep), (114, .moonCream)])
        case .day:
            (.moonlight, CGPoint(x: 900, y: 180),
             [(400, .white.opacity(0.22)), (290, .white.opacity(0.3)), (190, .moonCream), (112, .sunrise)])
        case .dusk:
            (.night, CGPoint(x: 900, y: horizon + 10),
             [(1_130, .nightMid), (900, .cenoteDeep), (700, .cenote), (405, .sunriseDeep), (300, .sunrise), (185, .moonCream)])
        case .night:
            (.night, CGPoint(x: 830, y: 172),
             [(860, .nightMid), (600, .cenoteDeep), (360, .cenote)])
        }
        context.fill(Path(CGRect(x: 0, y: 0, width: width, height: height)), with: .color(ground))
        for (radius, color) in rings {
            context.fill(circle(center.x, center.y, radius), with: .color(color))
        }
        switch sky {
        case .day: clouds(&context)
        case .night: moon(center, &context)
        case .dawn, .dusk: break
        }
        var stars: [(CGFloat, CGFloat, CGFloat)] = sky == .day ? [] : [(34, 128, 5), (52, 300, 4), (470, 34, 4)]
        if sky == .night { stars += [(600, 292, 5), (1_010, 96, 5), (680, 372, 4), (930, 330, 4)] }
        for (x, y, radius) in stars {
            context.fill(circle(x, y, radius), with: .color(.moonCream))
        }
    }

    /// La luna del logo.
    private func moon(_ center: CGPoint, _ context: inout GraphicsContext) {
        let radius: CGFloat = 105
        let full = circle(center.x, center.y, radius)
        let shade = circle(center.x + radius * 0.5, center.y - radius * 0.28, radius * 0.86)
        context.fill(full.subtracting(shade), with: .color(.moonCream))
    }

    private func clouds(_ context: inout GraphicsContext) {
        for (x, y, width) in [(530.0, 326.0, 190.0), (580, 294, 110)] {
            context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: 44), cornerRadius: 22), with: .color(.white))
        }
    }

    // MARK: Mérida

    private func city(_ context: inout GraphicsContext) {
        var far = Path()
        far.addPath(cathedral(x: 962, base: horizon, scale: 0.8))
        for (x, width, height) in [(560.0, 190.0, 90.0), (748, 110, 120), (872, 104, 78), (1_146, 140, 96), (1_260, 120, 130)] {
            far.addPath(house(x: x, base: horizon, width: width, height: height))
        }
        far.addPath(palm(x: 846, base: horizon, height: 176))
        context.fill(far, with: .color(farColor))
        if sky == .night {
            for x: CGFloat in [596, 640, 684, 1_186, 1_222] { window(x, horizon - 28, .sunrise, &context) }
        }
    }

    /// La ciudad se recorta contra su cielo.
    private var farColor: Color {
        switch sky {
        case .dawn, .dusk: .cenoteDeep
        case .day: .brand
        case .night: .nightMid
        }
    }

    private func street(_ context: inout GraphicsContext) {
        let base = horizon + 8
        var near = Path()
        for (x, width, height) in [(-20.0, 170.0, 120.0), (146, 130, 92), (330, 190, 140)] {
            near.addPath(house(x: x, base: base, width: width, height: height))
        }
        near.addPath(palm(x: 300, base: base, height: 230))
        near.addPath(palm(x: 1_214, base: base, height: 200))
        // Entre la noche y su parte alta: se distingue del cielo de los dos lados.
        context.fill(near, with: .color(sky == .day ? .cenote : .nightMid))
        if sky != .day { context.fill(near, with: .color(.night.opacity(0.4))) }

        for (x, y) in [(20.0, 40.0), (84, 40), (364, 52), (414, 52), (464, 52)] {
            window(x, base - y, sky == .day ? .cenoteDeep : .sunrise, &context)
        }
        context.fill(Path(CGRect(x: 0, y: horizon, width: width, height: height - horizon)), with: .color(.night))
    }

    /// Una ventana de arco; `base` es su orilla de abajo.
    private func window(_ x: CGFloat, _ base: CGFloat, _ color: Color, _ context: inout GraphicsContext) {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12)
        context.fill(shape.path(in: CGRect(x: x, y: base - 46, width: 24, height: 46)), with: .color(color))
    }

    private func road(_ context: inout GraphicsContext) {
        func dash(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ thickness: CGFloat, _ color: Color) {
            context.fill(Path(roundedRect: CGRect(x: x, y: horizon + y, width: width, height: thickness),
                              cornerRadius: thickness / 2), with: .color(color))
        }
        for (x, width) in [(-40.0, 420.0), (470, 240), (820, 610)] { dash(x, 40, width, 8, .cenote) }
        for (x, width) in [(120.0, 700.0), (930, 300)] { dash(x, 72, width, 12, .brand) }
        for (index, x) in [-20.0, 420, 860].enumerated() { dash(x, 106, 360, 16, routes[index % routes.count]) }
    }

    // MARK: Tu asiento

    /// Seis pliegues, recogidos con un lazo.
    private func curtain(_ context: inout GraphicsContext) {
        let span: CGFloat = 250, tie = height * 0.62, top: CGFloat = -10, end = height + 10
        func gathered(_ x: CGFloat) -> CGFloat { width - (width - x) * 0.42 }

        for index in 0..<6 {
            let left = width - span + CGFloat(index) * span / 6, right = left + span / 6
            var fold = Path()
            fold.move(to: CGPoint(x: left, y: top))
            fold.addCurve(to: CGPoint(x: gathered(left), y: tie),
                          control1: CGPoint(x: left, y: top + height * 0.35), control2: CGPoint(x: gathered(left), y: tie - 90))
            fold.addCurve(to: CGPoint(x: left + 30, y: end),
                          control1: CGPoint(x: gathered(left) - 6, y: tie + 90), control2: CGPoint(x: left + 40, y: end - 60))
            fold.addLine(to: CGPoint(x: right + 34, y: end))
            fold.addCurve(to: CGPoint(x: gathered(right), y: tie),
                          control1: CGPoint(x: right + 40, y: end - 60), control2: CGPoint(x: gathered(right) - 6, y: tie + 90))
            fold.addCurve(to: CGPoint(x: right, y: top),
                          control1: CGPoint(x: gathered(right), y: tie - 90), control2: CGPoint(x: right, y: top + height * 0.35))
            fold.closeSubpath()
            context.fill(fold, with: .color(.brand))
            if index.isMultiple(of: 2) { context.fill(fold, with: .color(.night.opacity(0.18))) }
        }
        context.fill(Path(roundedRect: CGRect(x: gathered(width - span) - 14, y: tie - 17, width: span / 2, height: 34),
                          cornerRadius: 17), with: .color(.sunrise))
    }

    private func reflection(_ context: inout GraphicsContext) {
        for (x, thickness) in [(250.0, 110.0), (400, 34)] {
            var glare = Path()
            glare.addLines([CGPoint(x: x, y: 0), CGPoint(x: x + thickness, y: 0),
                            CGPoint(x: x + thickness - 340, y: height), CGPoint(x: x - 340, y: height)])
            glare.closeSubpath()
            context.fill(glare, with: .color(.white.opacity(0.09)))
        }
    }

    // MARK: Piezas

    private func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    /// Una casa del centro: fachada lisa y cornisa.
    private func house(x: CGFloat, base: CGFloat, width: CGFloat, height: CGFloat) -> Path {
        var path = Path(CGRect(x: x, y: base - height, width: width, height: height))
        path.addRect(CGRect(x: x - 6, y: base - height - 10, width: width + 12, height: 12))
        return path
    }

    private func palm(x: CGFloat, base: CGFloat, height: CGFloat) -> Path {
        let crown = CGPoint(x: x + 8, y: base - height)
        var path = Path()
        path.move(to: CGPoint(x: x - 7, y: base))
        path.addQuadCurve(to: CGPoint(x: x + 4, y: crown.y), control: CGPoint(x: x - 2, y: base - height / 2))
        path.addLine(to: CGPoint(x: x + 12, y: crown.y))
        path.addQuadCurve(to: CGPoint(x: x + 9, y: base), control: CGPoint(x: x + 8, y: base - height / 2))
        path.closeSubpath()
        for (degrees, length) in [(-170.0, 74.0), (-145, 84), (-115, 76), (-88, 62), (-62, 76), (-34, 84), (-8, 74)] {
            let angle = degrees * .pi / 180
            let tip = CGPoint(x: crown.x + length * cos(angle), y: crown.y + length * sin(angle) + 26)
            let bend = CGPoint(x: crown.x + length * 0.55 * cos(angle), y: crown.y + length * 0.62 * sin(angle) - 16)
            path.move(to: crown)
            path.addQuadCurve(to: tip, control: CGPoint(x: bend.x, y: bend.y - 9))
            path.addQuadCurve(to: CGPoint(x: crown.x, y: crown.y + 8), control: CGPoint(x: bend.x, y: bend.y + 15))
            path.closeSubpath()
        }
        return path
    }

    /// La Catedral de San Ildefonso: dos torres y el arco entre ellas.
    private func cathedral(x: CGFloat, base: CGFloat, scale: CGFloat) -> Path {
        var path = Path()
        func block(_ left: CGFloat, _ up: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            path.addRect(CGRect(x: x + left * scale, y: base - up * scale, width: width * scale, height: height * scale))
        }
        func point(_ left: CGFloat, _ up: CGFloat) -> CGPoint { CGPoint(x: x + left * scale, y: base - up * scale) }

        for tower: CGFloat in [0, 150] {
            block(tower, 250, 62, 250)
            block(tower - 5, 196, 72, 8)
            block(tower - 5, 254, 72, 9)
            block(tower + 28, 346, 6, 30)
            path.move(to: point(tower + 4, 254))
            path.addLine(to: point(tower + 4, 296))
            path.addQuadCurve(to: point(tower + 58, 296), control: point(tower + 31, 336))
            path.addLine(to: point(tower + 58, 254))
            path.closeSubpath()
        }
        block(50, 214, 112, 214)
        path.move(to: point(62, 206))
        path.addQuadCurve(to: point(150, 206), control: point(106, 262))
        path.closeSubpath()
        return path
    }
}
