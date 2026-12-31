//
//  ArrivalTests.swift
//  BusNapTests
//
//  B1: la llegada que se celebra, después de deslizar.
//  B2: "¿Te desperté a tiempo?" ajusta el aviso de ese lugar, sin insistir.
//

import AVFoundation
import Foundation
import Testing
@testable import BusNap

@MainActor
struct ArrivalTests {

    private let casa = Destination(name: "Casa", latitude: 21.035199, longitude: -89.654278)
    private let trabajo = Destination(name: "Trabajo", latitude: 20.985623, longitude: -89.616544)

    // MARK: - Cuándo se pregunta

    @Test("Se pregunta en los tres primeros viajes a un lugar")
    func asksOnFirstThreeTrips() {
        for trip in 1...3 {
            #expect(ArrivalFeedbackPolicy.shouldAsk(PlaceFeedback(trips: trip)))
        }
        #expect(!ArrivalFeedbackPolicy.shouldAsk(PlaceFeedback(trips: 4)))
    }

    @Test("Después, uno de cada cinco viajes")
    func asksOneInFiveAfterwards() {
        let asked = (4...10).filter { ArrivalFeedbackPolicy.shouldAsk(PlaceFeedback(trips: $0)) }
        #expect(asked == [5, 10])
    }

    @Test("Si se ignora dos veces seguidas, deja de preguntar")
    func stopsAskingAfterTwoIgnored() {
        #expect(!ArrivalFeedbackPolicy.shouldAsk(PlaceFeedback(trips: 2, ignoredInARow: 2)))
    }

    // MARK: - Qué aprende

    @Test("'Muy tarde' avisa 1 min antes; 'muy pronto', 1 min después; 'justo a tiempo' no cambia")
    func learnsLeadTime() {
        #expect(ArrivalFeedbackPolicy.learnedLeadTime(current: 5, answer: .tooLate) == 6)
        #expect(ArrivalFeedbackPolicy.learnedLeadTime(current: 5, answer: .tooEarly) == 4)
        #expect(ArrivalFeedbackPolicy.learnedLeadTime(current: 5, answer: .onTime) == 5)
    }

    @Test("El aviso aprendido no sale del rango de 1 a 19 min")
    func learnedLeadTimeStaysInRange() {
        #expect(ArrivalFeedbackPolicy.learnedLeadTime(current: 19, answer: .tooLate) == 19)
        #expect(ArrivalFeedbackPolicy.learnedLeadTime(current: 1, answer: .tooEarly) == 1)
    }

    @Test("La respuesta dice cuántos minutos antes avisa")
    func replyNamesMinutes() {
        let reply = ArrivalFeedbackPolicy.reply(to: .tooLate, from: 5, to: 6)
        #expect(reply.contains("6 min antes"))
    }

    // MARK: - Almacén

    @Test("Lo aprendido se guarda por lugar y sobrevive a reiniciar la app")
    func storePersistsPerPlace() {
        let defaults = UserDefaults(suiteName: "BusNapTests.\(UUID().uuidString)")!
        let store = UserDefaultsArrivalFeedbackStore(defaults: defaults)
        store.save(PlaceFeedback(trips: 3, ignoredInARow: 1, leadTimeMinutes: 6), for: casa)

        let reloaded = UserDefaultsArrivalFeedbackStore(defaults: defaults)

        #expect(reloaded.record(for: casa) == PlaceFeedback(trips: 3, ignoredInARow: 1, leadTimeMinutes: 6))
        #expect(reloaded.record(for: trabajo) == PlaceFeedback())
    }

    // MARK: - Motor

    @Test("La alarma recuerda el viaje que la disparó")
    func engineRemembersAlarmedTrip() {
        let env = TestEnvironment()
        let engine = env.makeEngine()
        engine.startTrip(to: casa, leadTime: .fiveMinutes)

        engine.triggerArrival()

        #expect(engine.alarmedTrip?.destination == casa)
        #expect(engine.alarmedTrip?.leadTimeMinutes == 5)
    }

    // MARK: - ViewModel

    /// Inicia un viaje y llega hasta que suena la alarma.
    private func ringAlarm(_ env: TestEnvironment, _ viewModel: MapDashboardViewModel, to destination: Destination) {
        viewModel.updateDestination(destination)
        viewModel.activateTrip()
        env.location.simulateLocation(distanceToDestination: 50)
    }

    @Test("Al deslizar, la alarma se apaga y aparece la llegada, sin volver aún al mapa")
    func slidingShowsArrival() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)

        viewModel.completeArrival()

        #expect(viewModel.arrival?.destination == casa)
        #expect(viewModel.arrival?.minutesTraveled == 0)
        #expect(viewModel.arrival?.asksFeedback == true)
        #expect(viewModel.alarmStatus == .idle)
        #expect(env.alarm.isPlaying == false)
        #expect(viewModel.isPlanning == false)
    }

    @Test("Al llegar suena una campanita corta")
    func arrivalPlaysChime() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)

        viewModel.completeArrival()

        #expect(env.alarm.chimeCount == 1)
    }

    @Test("En modo silencioso la llegada no suena")
    func silentArrivalHasNoChime() {
        let env = TestEnvironment()
        env.settings.alarmMode = .silent
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)

        viewModel.completeArrival()

        #expect(env.alarm.chimeCount == 0)
    }

    @Test("Al imprimirse, el boleto suena; en modo silencioso o sin llegada, no", arguments: [AlarmMode.normal, .silent])
    func ticketSounds(mode: AlarmMode) {
        let env = TestEnvironment()
        env.settings.alarmMode = mode
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)
        viewModel.playTicketPrint()
        #expect(env.alarm.ticketPrintCount == 0, "Todavía no llega")

        viewModel.completeArrival()
        viewModel.playTicketPrint()

        #expect(env.alarm.ticketPrintCount == (mode == .silent ? 0 : 1))
    }

    @Test("El sonido del boleto va con sus tres tirones: suena mientras sale el papel y calla entre uno y otro")
    func ticketSoundFollowsThePulls() throws {
        let url = try #require(Bundle.main.url(forResource: "ticket", withExtension: "caf"))
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let samples = try #require(buffer.floatChannelData)[0]
        let rate = file.processingFormat.sampleRate
        func loudness(_ from: Double, _ to: Double) -> Double {
            let range = Int(from * rate)..<min(Int(to * rate), Int(buffer.frameLength))
            return (range.reduce(0) { $0 + Double(samples[$1] * samples[$1]) } / Double(max(range.count, 1))).squareRoot()
        }
        let pulls = TicketPrinter.pulls
        let first = try #require(pulls.first).at
        for (index, pull) in pulls.enumerated() {
            let start = pull.at - first
            let moving = loudness(start, start + pull.duration * 0.6)
            #expect(moving > 0.02, "Tirón \(index + 1)")
            guard index + 1 < pulls.count else { continue }
            let next = pulls[index + 1].at - first
            #expect(loudness(next - 0.03, next) < moving * 0.15, "Pausa \(index + 1)")
        }
        let last = try #require(pulls.last)
        #expect(Double(buffer.frameLength) / rate < last.at - first + last.duration + 0.3, "Termina con el boleto")
    }

    @Test("'Listo' cierra la llegada y vuelve al mapa")
    func finishingArrivalReturnsToMap() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)
        viewModel.completeArrival()

        viewModel.finishArrival()

        #expect(viewModel.arrival == nil)
        #expect(viewModel.isPlanning)
    }

    @Test("'Muy tarde' hace que la próxima vez a ese lugar avise 1 min antes")
    func tooLateAdjustsNextTrip() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)
        viewModel.completeArrival()

        viewModel.answerArrival(.tooLate)
        #expect(viewModel.arrival?.feedback == .tooLate)
        #expect(viewModel.arrival?.learnedLeadTimeMinutes == 6)
        viewModel.finishArrival()

        viewModel.updateDestination(trabajo)
        #expect(viewModel.leadTime.minutes == 5)
        viewModel.updateDestination(casa)
        #expect(viewModel.leadTime.minutes == 6)
    }

    @Test("Si cambias a mano el aviso de un lugar aprendido, gana tu elección")
    func manualChoiceOverridesLearned() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)
        viewModel.completeArrival()
        viewModel.answerArrival(.tooLate)
        viewModel.finishArrival()

        viewModel.updateDestination(casa)
        viewModel.updateLeadTime(.threeMinutes)
        viewModel.updateDestination(trabajo)
        viewModel.updateDestination(casa)

        #expect(viewModel.leadTime.minutes == 3)
    }

    @Test("Dos llegadas sin responder: a la tercera ya no se pregunta")
    func ignoringTwiceStopsAsking() {
        let env = TestEnvironment()
        let viewModel = env.makeViewModel()
        for _ in 1...2 {
            ringAlarm(env, viewModel, to: casa)
            viewModel.completeArrival()
            viewModel.finishArrival()
        }

        ringAlarm(env, viewModel, to: casa)
        viewModel.completeArrival()

        #expect(viewModel.arrival?.asksFeedback == false)
    }

    @Test("'Ya la pedí' desde otra app termina el viaje sin tarjeta de llegada")
    func stopRequestSkipsArrival() {
        let env = TestEnvironment()
        env.situation.current = .phoneInUse
        let viewModel = env.makeViewModel()
        ringAlarm(env, viewModel, to: casa)

        viewModel.confirmStopRequested()

        #expect(viewModel.arrival == nil)
        #expect(viewModel.isPlanning)
    }
}
