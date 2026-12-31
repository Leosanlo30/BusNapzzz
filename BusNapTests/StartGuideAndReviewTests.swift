//
//  StartGuideAndReviewTests.swift
//  BusNapTests
//
//  El video de la primera vez. B7: reseña en el pico, nunca tras un mal viaje.
//

import AVFoundation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct StartGuideAndReviewTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)

    // MARK: - Video de la primera vez

    @Test("La guía sale la primera vez y no vuelve a salir")
    func guideShowsOnce() {
        let env = TestEnvironment()
        #expect(StartGuide.shouldShow(env.settings))

        StartGuide.finish(env.settings)

        #expect(!StartGuide.shouldShow(env.settings))
    }

    @Test("El video viene en la app, dura menos de 40 s, no suena y trae sus textos", arguments: ["es", "en"])
    func guideVideoIsBundled(language: String) async throws {
        let asset = AVURLAsset(url: try #require(StartGuide.video(language: language)))
        let seconds = try await asset.load(.duration).seconds
        #expect(seconds > 15 && seconds < 40)
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await track.load(.naturalSize) == StartGuide.videoSize)

        let captions = StartGuide.captions(language: language)
        #expect(captions.count >= 4 && captions.first?.at == 0)
        #expect(captions.map(\.at) == captions.map(\.at).sorted())
        #expect(captions.allSatisfy { $0.at < seconds && $0.text.split(separator: " ").count <= 4 })
        #expect(StartGuide.caption(at: 0) == StartGuide.captions.first?.text)
        #expect(StartGuide.caption(at: seconds) == StartGuide.captions.last?.text)
        if language == "en" { #expect(asset.url.lastPathComponent == "guia.en.mp4", "La app en inglés enseña la app en inglés") }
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
