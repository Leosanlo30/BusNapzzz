//
//  StartGuideAndReviewTests.swift
//  BusNapTests
//
//  B6: guía rápida la primera vez. B7: reseña en el pico, nunca tras un mal viaje.
//

import Foundation
import Testing
@testable import BusNap

@MainActor
struct StartGuideAndReviewTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)

    // MARK: - Guía rápida

    @Test("La guía sale la primera vez y no vuelve a salir")
    func guideShowsOnce() {
        let env = TestEnvironment()
        #expect(StartGuide.shouldShow(env.settings))

        StartGuide.finish(env.settings)

        #expect(!StartGuide.shouldShow(env.settings))
    }

    @Test("'Me distraigo' elige la alarma silenciosa; 'Me duermo', la normal")
    func answerPicksAlarmMode() {
        let env = TestEnvironment()

        StartGuide.choose(.distracted, in: env.settings)
        #expect(env.settings.alarmMode == .silent)

        StartGuide.choose(.asleep, in: env.settings)
        #expect(env.settings.alarmMode == .normal)
    }

    // MARK: - Reseña

    /// Llega a Casa, responde y cierra la tarjeta.
    private func arrive(_ env: TestEnvironment, _ viewModel: MapDashboardViewModel, answering answer: WakeFeedback?) {
        viewModel.updateDestination(casa)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)
        viewModel.completeArrival()
        if let answer { viewModel.answerArrival(answer) }
        viewModel.finishArrival()
    }

    @Test("Al cerrar la tercera llegada 'Justo a tiempo' se pide la reseña")
    func asksAfterThirdOnTime() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()

        arrive(env, viewModel, answering: .onTime)
        arrive(env, viewModel, answering: .onTime)
        #expect(!viewModel.wantsReview)

        arrive(env, viewModel, answering: .onTime)
        #expect(viewModel.wantsReview)
    }

    @Test("Nunca después de 'Muy tarde'")
    func neverAfterTooLate() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        arrive(env, viewModel, answering: .onTime)
        arrive(env, viewModel, answering: .onTime)

        arrive(env, viewModel, answering: .tooLate)

        #expect(!viewModel.wantsReview)
    }

    @Test("Como mucho una vez por versión")
    func oncePerVersion() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        for _ in 1...3 { arrive(env, viewModel, answering: .onTime) }
        viewModel.reviewRequested()
        #expect(!viewModel.wantsReview)

        for _ in 1...3 { arrive(env, viewModel, answering: .onTime) }

        #expect(!viewModel.wantsReview)
    }
}
