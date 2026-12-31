import SwiftUI

/// Opciones en una sola banda: se elige, no se avanza. Lo elegido lleva borde de
/// agua, sin relleno: el único relleno fuerte es el de `PrimaryButton`.
///
/// El borde es uno solo y se desliza de una opción a otra: así se ve qué cambió.
/// Con "Reducir movimiento" se funde en su lugar nuevo.
struct ChoiceBand<Option: Hashable, Content: View>: View {
    let options: [Option]
    let selection: Option
    /// Con letra muy grande, una opción debajo de otra.
    var isVertical = false
    /// Lo que dice VoiceOver de cada opción.
    let name: (Option) -> String
    var hint: (Option) -> String = { _ in "" }
    let select: (Option) -> Void
    @ViewBuilder let label: (Option) -> Content

    @Namespace private var band
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.xs))
        layout {
            ForEach(options, id: \.self) { option in
                segment(option)
                    .matchedGeometryEffect(id: option, in: band)
                    .transition(.opacity)
            }
        }
        .background { mark }
        .padding(Space.xs)
        .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .animation(motion, value: selection)
        .animation(motion, value: options)
    }

    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .busnapSpring }

    /// Con la banda mide al menos 56 pt.
    private func segment(_ option: Option) -> some View {
        let isSelected = option == selection
        return Button { select(option) } label: {
            label(option)
                .fontWeight(isSelected ? .semibold : .medium)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.hapticSelection)
        .accessibilityLabel(name(option))
        .accessibilityHint(hint(option))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Debajo de todos los textos, para no tapar ninguno al pasar.
    @ViewBuilder private var mark: some View {
        if options.contains(selection) {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(Color.ground)
                .strokeBorder(Color.choice, lineWidth: 2)
                .matchedGeometryEffect(id: selection, in: band, isSource: false)
                .id(reduceMotion ? selection : nil)
                .transition(.opacity)
        }
    }
}
