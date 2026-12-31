//
//  AudioManager.swift
//  BusNap
//
//  Created by Leonardo Ariel San Martin Lopez  on 11/07/26.
//

import OSLog
import Foundation
import AVFoundation
import AudioToolbox // Vibracion

/// Contrato de reproducción de la alarma, inyectable para tests.
@MainActor
protocol AlarmPlaying: AnyObject {
    /// Deja la sesión de audio lista mientras la app está en primer plano,
    /// para poder sonar después desde segundo plano.
    func prepare()
    func playAlarm(soundName: String, vibrate: Bool)
    /// Alarma silenciosa: vibra sin sonido hasta que se llame a `stopAlarm()`.
    func vibrateOnly()
    /// Dos toques cortos, una vez: "Pide tu parada" con el teléfono en uso.
    func nudge()
    func stopAlarm()
    /// Campanita corta de llegada (B1). Respeta el interruptor de silencio.
    func playArrivalChime()
    /// La máquina que imprime tu boleto. Respeta el interruptor de silencio.
    func playTicketPrint()
}

@MainActor
final class AudioManager: AlarmPlaying {
    static let shared = AudioManager()

    private var audioPlayer: AVAudioPlayer?
    private var previewPlayer: AVAudioPlayer?
    private var chimePlayer: AVAudioPlayer?
    private var ticketPlayer: AVAudioPlayer?
    private var vibrationTask: Task<Void, Never>?
    private var previewVibrationTask: Task<Void, Never>?
    private var previewStopTask: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?

    /// `true` mientras la alarma debe estar sonando (aunque una llamada la interrumpa).
    private(set) var isAlarmActive = false

    private init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleInterruption(rawType: rawType)
            }
        }
    }

    // MARK: - AlarmPlaying

    /// Se llama en primer plano al iniciar el viaje. La sesión se mezcla con
    /// otras apps: la música del usuario sigue a volumen normal durante el trayecto.
    func prepare() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            Log.audio.error("No se pudo preparar la sesión de audio: \(error.localizedDescription, privacy: .public)")
        }
    }

    func playAlarm(soundName: String, vibrate: Bool) {
        stopAlarm()
        stopPreview()
        isAlarmActive = true

        // La vibración no depende del archivo de audio: si falta, al menos vibra.
        if vibrate { startVibrationLoop() }
        #if DEBUG
        if DemoLaunch.mode == "guidevideo" { return }
        #endif

        do {
            // Ahora sí bajamos el volumen de otras apps: la alarma debe oírse.
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            Log.audio.error("No se pudo activar la sesión de audio: \(error.localizedDescription, privacy: .public)")
        }

        guard let player = makePlayer(soundName: soundName) else { return }
        player.numberOfLoops = -1
        player.volume = 1.0
        player.play()
        audioPlayer = player
        Log.audio.info("Alarma sonando")
    }

    /// Alarma silenciosa (B16): solo el patrón de vibración, sin tocar la
    /// sesión de audio, para no bajar la música ni hacer ruido.
    func vibrateOnly() {
        stopAlarm()
        stopPreview()
        isAlarmActive = true
        startVibrationLoop()
        Log.audio.info("Alarma silenciosa vibrando")
    }

    func nudge() {
        vibrationTask?.cancel()
        vibrationTask = Task { await Self.vibrate(.nudge) }
    }

    /// Detiene sonido y vibración siempre, esté o no reproduciéndose el audio
    /// (p. ej. tras una interrupción por llamada).
    func stopAlarm() {
        isAlarmActive = false
        vibrationTask?.cancel()
        vibrationTask = nil

        guard let player = audioPlayer else { return }
        player.stop()
        audioPlayer = nil
        deactivateSession()
    }

    // MARK: - Llegada

    func playArrivalChime() {
        chimePlayer = playEffect("arrival", volume: 0.8)
    }

    /// Más bajo que la campanita: acompaña al papel, no avisa.
    func playTicketPrint() {
        ticketPlayer = playEffect("ticket", volume: 0.6)
    }

    /// Un sonido corto de la llegada. Nunca encima de la alarma: cambiaría su sesión de audio.
    private func playEffect(_ name: String, volume: Float) -> AVAudioPlayer? {
        #if DEBUG
        if DemoLaunch.mode == "guidevideo" { return nil }
        #endif
        guard !isAlarmActive else { return nil }
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else {
            Log.audio.error("No se encontró \(name, privacy: .public).caf")
            return nil
        }
        do {
            let session = AVAudioSession.sharedInstance()
            // Ambiente: si el teléfono está en silencio, no suena.
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = volume
            player.play()
            Log.audio.info("Suena \(name, privacy: .public).caf")
            return player
        } catch {
            Log.audio.error("No se pudo tocar \(name, privacy: .public).caf: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    // MARK: - Preview

    /// Prueba de la alarma silenciosa: el primer tramo del patrón, sin sonido.
    func previewVibration() {
        stopPreview()
        previewVibrationTask = Task { await Self.vibrate(.preview) }
    }

    /// Reproduce unos segundos de un tono para elegirlo en Ajustes.
    func previewSound(named soundName: String, vibrate: Bool = false, duration: Duration = .seconds(3)) {
        guard !isAlarmActive else { return }
        stopPreview()

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.duckOthers])
        try? session.setActive(true)

        if vibrate { previewVibrationTask = Task { await Self.vibrate(.preview) } }
        guard let player = makePlayer(soundName: soundName) else { return }
        player.play()
        previewPlayer = player

        previewStopTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.stopPreview()
        }
    }

    func stopPreview() {
        previewStopTask?.cancel()
        previewStopTask = nil
        previewVibrationTask?.cancel()
        previewVibrationTask = nil
        guard let player = previewPlayer else { return }
        player.stop()
        previewPlayer = nil
        if !isAlarmActive { deactivateSession() }
    }

    // MARK: - Private

    private func makePlayer(soundName: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: soundName, withExtension: "mp3") else {
            Log.audio.error("No se encontró el sonido \(soundName, privacy: .public).mp3")
            return nil
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            return player
        } catch {
            Log.audio.error("No se pudo cargar el sonido: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func deactivateSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            Log.audio.debug("No se pudo desactivar la sesión de audio")
        }
    }

    /// Si una llamada o Siri interrumpe la alarma, la reanudamos al terminar.
    private func handleInterruption(rawType: UInt?) {
        guard let rawType, AVAudioSession.InterruptionType(rawValue: rawType) == .ended,
              isAlarmActive, let player = audioPlayer else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
    }

    private func startVibrationLoop() {
        vibrationTask = Task { await Self.vibrate(.alarm) }
    }

    /// Reproduce un patrón hasta terminarlo o hasta que se cancele la tarea.
    /// Las ráfagas de un paso se lanzan una tras otra, sin hueco, para que se
    /// sientan como una sola vibración larga.
    private static func vibrate(_ pattern: VibrationPattern) async {
        repeat {
            for step in pattern.steps {
                for _ in 0..<step.bursts {
                    guard !Task.isCancelled else { return }
                    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                    try? await Task.sleep(for: VibrationPattern.burstDuration)
                }
                guard !Task.isCancelled else { return }
                try? await Task.sleep(for: step.pause)
            }
        } while pattern.repeats && !Task.isCancelled
    }
}
