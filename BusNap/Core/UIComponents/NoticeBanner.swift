//
//  NoticeBanner.swift
//  BusNap
//
//  Un solo patrón para todos los avisos de la app (sin conexión, permisos,
//  errores): icono, qué pasó, qué significa y, si hace falta, una acción.
//

import SwiftUI

struct NoticeBanner: View {
    enum Kind {
        case info, warning, critical

        var tint: Color {
            switch self {
            case .info: Color(UIColor.systemGray)
            case .warning: Color(UIColor.systemOrange)
            case .critical: Color(UIColor.systemRed)
            }
        }
    }

    /// Dónde se dibuja: cambia solo el fondo, nunca la anatomía.
    enum Surface {
        /// Dentro de la hoja: relleno sólido.
        case sheet
        /// Flotando sobre el mapa: vidrio.
        case map
        /// Sobre el fondo oscuro del viaje.
        case trip
    }

    let kind: Kind
    let icon: String
    let title: String
    var message: String?
    var actionTitle: String?
    var action: (() -> Void)?
    var surface: Surface = .sheet

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(kind.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .font(.footnote.weight(.semibold))
                        .padding(.top, 3)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(NoticeSurface(surface: surface))
        .accessibilityElement(children: .combine)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

private struct NoticeSurface: ViewModifier {
    let surface: NoticeBanner.Surface

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        switch surface {
        case .sheet:
            content.themeCard(cornerRadius: 18)
        case .map:
            content.glassSurface(cornerRadius: 18)
        case .trip:
            content.background(.black.opacity(0.6), in: shape)
        }
    }
}

/// Aviso de error con acción opcional para abrir Ajustes. Usa `NoticeBanner`.
struct ErrorBanner: View {
    enum Style { case error, warning }

    let message: String
    let needsSettings: Bool
    var style: Style = .error
    var surface: NoticeBanner.Surface = .sheet

    @Environment(\.openURL) private var openURL

    var body: some View {
        NoticeBanner(kind: style == .error ? .critical : .warning,
                     icon: style == .error ? "exclamationmark.triangle.fill" : "bell.slash.fill",
                     title: style == .error ? "No se pudo continuar" : "Revisa los permisos",
                     message: message,
                     actionTitle: needsSettings ? "Abrir Ajustes" : nil,
                     action: settingsAction,
                     surface: surface)
    }

    private var settingsAction: (() -> Void)? {
        guard needsSettings else { return nil }
        return { openSettings() }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}
