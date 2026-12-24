//
//  DawnTests.swift
//  BusNapTests
//
//  Suena la alarma (A5): el punto del arco sube como sol y su luz llena la pantalla.
//

import SwiftUI
import Testing
@testable import BusNap

@MainActor
struct DawnTests {
    private let slot = CGPoint(x: 207, y: 98)
    private let screen = CGSize(width: 414, height: 896)
    /// Alarma al inicio, a la mitad y al final del arco.
    private static let dots = [CGPoint(x: 57, y: 591), CGPoint(x: 207, y: 441), CGPoint(x: 357, y: 591)]

    @Test("El sol sale del punto del arco y llega al lugar de la campana", arguments: dots)
    func sunTravels(dot: CGPoint) {
        #expect(Dawn.sun(at: 0, from: dot, to: slot) == .init(center: dot, radius: 10))
        let end = Dawn.sun(at: Dawn.duration, from: dot, to: slot)
        #expect(abs(end.center.x - slot.x) < 0.01 && abs(end.center.y - slot.y) < 0.01)
        #expect(abs(end.radius - Dawn.sunRadius) < 0.01)
    }

    @Test("La luz siempre tapa el punto original y nunca se encoge", arguments: dots)
    func lightCoversDot(dot: CGPoint) {
        var last: CGFloat = 0
        for time in stride(from: 0, through: Dawn.duration, by: 1.0 / 60) {
            let radius = Dawn.lightRadius(at: time, from: dot, to: slot, in: screen)
            let sun = Dawn.sun(at: time, from: dot, to: slot).center
            #expect(radius >= hypot(sun.x - dot.x, sun.y - dot.y) + 8)
            #expect(radius >= last - 0.01)
            last = radius
        }
    }

    @Test("Al final es de día hasta la última esquina, también en iPad",
          arguments: [CGSize(width: 414, height: 896), CGSize(width: 375, height: 667), CGSize(width: 1024, height: 1366)])
    func lightFillsScreen(size: CGSize) {
        let slot = CGPoint(x: size.width / 2, y: 98)
        let radius = Dawn.lightRadius(at: Dawn.duration, from: Self.dots[0], to: slot, in: size)
        #expect(radius > hypot(size.width / 2, size.height - 98))
        let rect = CGRect(origin: .zero, size: size)
        #expect(Daylight(time: Dawn.duration, dot: Self.dots[0], slot: slot).path(in: rect).boundingRect == rect)
    }

    @Test("El punto de la alarma se ubica sobre el arco")
    func markOnArc() {
        let frame = CGRect(x: 57, y: 441, width: 300, height: 158)
        let middle = ArcGauge<EmptyView>.markPosition(0.5, in: frame)
        #expect(abs(middle.x - 207) < 0.01 && abs(middle.y - 441) < 0.01)
        let start = ArcGauge<EmptyView>.markPosition(0, in: frame)
        #expect(abs(start.x - 57) < 0.01 && abs(start.y - 591) < 0.01)
    }
}
