//
//  StartGuideView.swift
//  BusNap
//
//  La primera vez: un video corto de la propia app, de buscar tu parada a
//  llegar. Es opcional: "Empezar" está desde el inicio. Se vuelve a ver en
//  Ajustes → Ayuda y legal.
//

import AVFoundation
import SwiftUI

/// Reglas de la guía, separadas de la vista para probarlas.
enum StartGuide {
    static func shouldShow(_ settings: AppSettings) -> Bool {
        !settings.hasSeenStartGuide
    }

    static func finish(_ settings: AppSettings) {
        settings.hasSeenStartGuide = true
    }

    /// Viene dentro de la app: se ve sin internet. No tiene sonido.
    /// Se graba con `Data/build_guide_video.py`.
    static var video: URL? { video(language: language) }

    static func video(language: String?) -> URL? { file("mp4", language) }

    /// El idioma en que está la app: el video la muestra igual que se ve.
    private static var language: String? { Bundle.main.preferredLocalizations.first }

    private static func file(_ type: String, _ language: String?) -> URL? {
        (language == "en" ? Bundle.main.url(forResource: "guia.en", withExtension: type) : nil)
            ?? Bundle.main.url(forResource: "guia", withExtension: type)
    }
    /// El tamaño del video, para apartar su lugar.
    static let videoSize = CGSize(width: 720, height: 1558)

    /// Lo que se lee arriba del video, desde el segundo `at`.
    nonisolated struct Caption: Decodable, Sendable {
        let at: Double
        let text: String
    }

    static let captions = captions(language: language)

    static func captions(language: String?) -> [Caption] {
        file("json", language)
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([Caption].self, from: $0) } ?? []
    }

    static func caption(at seconds: Double) -> String {
        (captions.last { $0.at <= seconds } ?? captions.first)
            .map { String(localized: String.LocalizationValue($0.text)) } ?? ""
    }
}

struct StartGuideView: View {
    let settings: AppSettings
    var button = String(localized: "Empezar")
    let done: () -> Void

    var body: some View {
        VStack(spacing: Space.l) {
            GuideVideo()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button(action: finish) {
                Text(button)
                    .font(.headline)
                    .foregroundStyle(Color.night)
                    .frame(maxWidth: .infinity, minHeight: AppConstants.Layout.buttonHeight)
                    .background(Color.moonCream, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.hapticWide)
            // Se lee antes de dar permisos.
            LegalFootnote()
        }
        .padding(.horizontal, Space.xl)
        .padding(.top, Space.l)
        .padding(.bottom, Space.s)
        .foregroundStyle(.white)
        .background(Color.night.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    private func finish() {
        StartGuide.finish(settings)
        done()
    }
}

// MARK: - Video

/// Empieza solo, se pausa con un toque y al terminar ofrece verlo otra vez.
/// Con "Reducir movimiento" espera a que lo toques.
private struct GuideVideo: View {
    private enum Playback { case waiting, playing, paused, ended }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var player = StartGuide.video.map { AVPlayer(url: $0) }
    @State private var playback = Playback.waiting

    var body: some View {
        VStack(spacing: Space.l) {
            TimelineView(.periodic(from: .now, by: 0.15)) { _ in
                let text = StartGuide.caption(at: player?.currentTime().seconds ?? 0)
                Text(text)
                    .font(.title.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .id(text)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: text)
            }
            .accessibilityHidden(true)
            video
        }
    }

    private var video: some View {
        Button(action: toggle) {
            PlayerView(player: player)
                .aspectRatio(StartGuide.videoSize, contentMode: .fit)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.white.opacity(0.18), lineWidth: 1) }
                .overlay { if playback != .playing { control } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Video: buscas tu parada, inicias el viaje, te duermes y BusNap te despierta antes de llegar.")
        .accessibilityHint(playback == .playing ? "Toca para pausar" : "Toca para reproducir")
        .animation(.easeInOut(duration: 0.2), value: playback)
        .onAppear {
            player?.isMuted = true
            player?.actionAtItemEnd = .pause
            if !reduceMotion { play() }
        }
        .onDisappear { player?.pause() }
        .onChange(of: scenePhase) { _, phase in
            // iOS pausa el video al salir de la app.
            if phase == .active, playback == .playing { player?.play() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: player?.currentItem)) { _ in
            playback = .ended
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 32, style: .continuous) }

    private var control: some View {
        Image(systemName: playback == .ended ? "arrow.counterclockwise" : "play.fill")
            .font(.title.weight(.semibold))
            .foregroundStyle(.white)
            .fixedGlyph()
            .frame(width: 72, height: 72)
            .background(Color.night.opacity(0.85), in: Circle())
            .transition(.opacity)
    }

    private func toggle() {
        switch playback {
        case .playing:
            player?.pause()
            playback = .paused
        case .ended:
            player?.seek(to: .zero)
            play()
        case .waiting, .paused: play()
        }
    }

    private func play() {
        player?.play()
        playback = .playing
    }
}

private struct PlayerView: UIViewRepresentable {
    let player: AVPlayer?

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.isUserInteractionEnabled = false
        view.playerLayer?.player = player
        view.playerLayer?.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.playerLayer?.player = player
    }
}
