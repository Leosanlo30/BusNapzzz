//
//  HomeRows.swift
//  BusNap
//

import SwiftUI

/// El viaje que toca ahora: lo único con color en Inicio, y con el único botón grande.
struct SuggestedTrip: View {
    let name: String
    let icon: String
    /// Es la hora en que sueles ir: se pregunta en lugar de solo nombrarlo.
    let asksNow: Bool
    let plan: String
    let open: () -> Void
    let start: () -> Void
    /// El único bloque de color de Inicio, igual de día y de noche.
    private var colors: [Color] {
        Look.isNew ? [Tone(0x145257, 0x145257).color, Tone(0x0D3A40, 0x0D3A40).color] : [.nightMid, .night]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Button(action: open) {
                HStack(alignment: .center, spacing: Space.m) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(asksNow ? "¿Vas a \(name)?" : name)
                            .font(.title.weight(.bold))
                            .lineLimit(2)
                        Text(plan)
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: icon)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Color.moonlight)
                        .fixedGlyph()
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.hapticWide)
            .accessibilityHint("Ver la ruta y cambiar el aviso")

            PrimaryButton(title: "Iniciar viaje", icon: "bell.fill", action: start)
                .accessibilityLabel("Iniciar viaje a \(name)")
        }
        .foregroundStyle(.white)
        .padding(Space.l)
        .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: Radius.floating, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

/// El logo con su nombre, arriba de "¿A dónde vas?". No se toca: sin vidrio detrás.
struct BrandToolbarItem: ToolbarContent {
    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { mark }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { mark }
        }
    }

    private var mark: some View {
        HStack(spacing: Space.s) {
            BusNapMark(size: 28)
            Text("BusNap")
                .font(.headline)
                .fixedSize()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("BusNap")
    }
}

/// Título de una sección, como los de Salud o Mapas: se lee, no se adivina.
struct ListHeader: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.title3.weight(.semibold))
            // `.primary` dentro de un encabezado de lista sale gris.
            .foregroundStyle(Color.primary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Un lugar que aún no es tuyo: resultado, reciente o "Elegir en el mapa".
struct PlaceRow: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var tint: Color = .muted
    /// Lo que se buscó: se resalta en el nombre y en las rutas (B5).
    var highlight = ""

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(tint)
                .fixedGlyph()
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(Self.marked(title, highlight))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if !subtitle.isEmpty {
                    Text(Self.marked(subtitle, highlight))
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    /// Pone en negritas cada palabra buscada, sin importar acentos ni mayúsculas.
    static func marked(_ text: String, _ query: String) -> AttributedString {
        var result = AttributedString(text)
        for word in query.split(separator: " ") where word.count >= 2 {
            var searchStart = text.startIndex
            while let range = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive],
                                         range: searchStart..<text.endIndex) {
                if let attributed = Range(range, in: result) {
                    result[attributed].inlinePresentationIntent = .stronglyEmphasized
                }
                searchStart = range.upperBound
            }
        }
        return result
    }
}

#Preview {
    SuggestedTrip(name: "Casa", icon: "house.fill", asksNow: true, plan: "Te aviso 5 min antes", open: {}, start: {})
        .padding()
}
