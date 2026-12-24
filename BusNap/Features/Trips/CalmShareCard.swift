//
//  CalmShareCard.swift
//  BusNap
//
//  B14: imagen para compartir un hito de minutos tranquilos. De la noche al
//  amanecer, como un viaje con BusNap. Sin parada, sin ubicación, sin nombre.
//

import SwiftUI

struct CalmShareCard: View {
    let milestone: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(Color.moonlight)
            Spacer()
            Text(CalmMinutes.shareLine(milestone))
                .font(.system(size: 44, weight: .bold).width(.condensed))
                .foregroundStyle(Color.night)
                .lineSpacing(-4)
                .fixedSize(horizontal: false, vertical: true)
            Text("BusNap")
                .font(.headline)
                .foregroundStyle(Color.night.opacity(0.7))
                .padding(.top, 14)
        }
        .padding(32)
        .frame(width: 360, height: 450, alignment: .leading)
        .background(
            LinearGradient(stops: [.init(color: .night, location: 0),
                                   .init(color: .night, location: 0.18),
                                   .init(color: .sunriseDeep, location: 0.62),
                                   .init(color: .morning, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
    }

    /// La tarjeta como imagen, para `ShareLink`.
    @MainActor
    static func image(_ milestone: Int) -> Image {
        let renderer = ImageRenderer(content: CalmShareCard(milestone: milestone))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "moon.stars.fill")
    }
}

/// "Compartir" para un hito: la imagen y una frase, nada más.
struct CalmShareButton: View {
    let milestone: Int
    var tint: Color = .night

    var body: some View {
        let image = CalmShareCard.image(milestone)
        ShareLink(item: image,
                  message: Text("\(CalmMinutes.shareLine(milestone)), con BusNap."),
                  preview: SharePreview(CalmMinutes.shareLine(milestone), image: image)) {
            Label("Compartir", systemImage: "square.and.arrow.up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(tint.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }
    }
}

#Preview {
    CalmShareCard(milestone: 300)
}
