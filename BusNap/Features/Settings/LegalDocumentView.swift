//
//  LegalDocumentView.swift
//  BusNap
//
//  Aviso de privacidad y términos, dentro de la app y sin internet. El texto vive
//  en `Resources/Legal/*.md` (en inglés, `*.en.md`); `Data/build_legal.py` hace con él la página web.
//

import SwiftUI

/// Un documento legal, leído de su archivo Markdown.
struct LegalDocument: Identifiable, Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case privacy = "privacidad"
        case terms = "terminos"
        var id: String { rawValue }
    }

    enum Block: Equatable {
        case paragraph(String)
        case bullet(String)
    }

    struct Section: Equatable {
        let title: String?
        var blocks: [Block]
    }

    let kind: Kind
    let title: String
    let sections: [Section]
    var id: Kind { kind }

    init(kind: Kind, markdown: String) {
        var title = ""
        var sections = [Section(title: nil, blocks: [])]
        for line in markdown.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("## ") {
                sections.append(Section(title: String(line.dropFirst(3)), blocks: []))
            } else if line.hasPrefix("# ") {
                title = String(line.dropFirst(2))
            } else if line.hasPrefix("- ") {
                sections[sections.count - 1].blocks.append(.bullet(String(line.dropFirst(2))))
            } else {
                sections[sections.count - 1].blocks.append(.paragraph(line))
            }
        }
        self.kind = kind
        self.title = title
        self.sections = sections.filter { !$0.blocks.isEmpty }
    }

    /// En el idioma de la app. El que vale es el español; el inglés lo dice al inicio.
    static func load(_ kind: Kind, language: String? = Bundle.main.preferredLocalizations.first) -> LegalDocument? {
        let file = language == "en" ? "\(kind.rawValue).en" : kind.rawValue
        return Bundle.main.url(forResource: file, withExtension: "md")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map { LegalDocument(kind: kind, markdown: $0) }
    }
}

struct LegalDocumentView: View {
    private let document: LegalDocument?

    init(_ kind: LegalDocument.Kind) { document = .load(kind) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(Array((document?.sections ?? []).enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 10) {
                        if let title = section.title {
                            Text(title)
                                .font(.title3.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                            row(block, isDate: section.title == nil)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .navigationTitle(document?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func row(_ block: LegalDocument.Block, isDate: Bool) -> some View {
        switch block {
        case .paragraph(let text):
            Text(Self.styled(text))
                .font(isDate ? .subheadline : .body)
                .foregroundStyle(isDate ? .secondary : .primary)
        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("•").accessibilityHidden(true)
                Text(Self.styled(text))
            }
        }
    }

    /// Negritas y enlaces del Markdown.
    private static func styled(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

/// La línea al pie de la guía: se puede leer antes de dar permisos.
struct LegalFootnote: View {
    @State private var opened: LegalDocument.Kind?

    var body: some View {
        Text("Al continuar aceptas los [Términos](busnap-legal:terminos) y el [Aviso de privacidad](busnap-legal:privacidad).")
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.75))
            .tint(.white)
            .multilineTextAlignment(.center)
            .environment(\.openURL, OpenURLAction { url in
                opened = LegalDocument.Kind(rawValue: url.absoluteString.replacingOccurrences(of: "busnap-legal:", with: ""))
                return .handled
            })
            .sheet(item: $opened) { kind in
                NavigationStack {
                    LegalDocumentView(kind)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { opened = nil } } }
                }
            }
    }
}

#Preview {
    NavigationStack { LegalDocumentView(.privacy) }
}
