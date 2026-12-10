import LiovaCore
import LiovaPluginKit
import LiovaUI
import SwiftUI

extension PickedColor {
    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue)
    }
}

/// The Colors page: a button to pick a color from the screen, the format it's copied in,
/// and the colors picked lately. Click a swatch to copy it again.
public struct ColorPickerPage: View {
    @Bindable var feature: ColorPickerFeature

    public init(feature: ColorPickerFeature) {
        self.feature = feature
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                PickButton(feature: feature)
                FormatPicker(feature: feature)
                Spacer(minLength: 0)
                if !feature.colors.isEmpty {
                    Button("Clear") { withAnimation(Motion.list) { feature.clear() } }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            if feature.colors.isEmpty {
                EmptyColors()
                    .transition(.opacity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    // At most 16: a plain stack, no lazy loading needed.
                    HStack(spacing: 8) {
                        ForEach(feature.colors) { color in
                            ColorSwatch(color: color, feature: feature)
                                .transition(Motion.listItem)
                        }
                    }
                    .animation(Motion.list, value: feature.colors.map(\.id))
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Motion.list, value: feature.colors.isEmpty)
    }
}

/// HEX, RGB, HSL, SwiftUI: how a color is copied. Pills in the notch's own style.
private struct FormatPicker: View {
    let feature: ColorPickerFeature

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ColorFormat.allCases, id: \.self) { format in
                let isSelected = feature.format == format
                Button { feature.format = format } label: {
                    Text(format.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(isSelected ? 1 : 0.5))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(.white.opacity(isSelected ? 0.18 : 0), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.white.opacity(0.07), in: Capsule())
        .animation(.easeOut(duration: 0.15), value: feature.format)
        .help("How a color is copied")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Copy as"))
    }
}

private struct PickButton: View {
    let feature: ColorPickerFeature
    @State private var isHovered = false

    var body: some View {
        Button { feature.pick() } label: {
            Label("Pick a Color", systemImage: "eyedropper")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(
                    .white.opacity(isHovered ? 0.2 : 0.12),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .disabled(feature.isPicking)
        .help("Click anywhere on screen to copy its color. Esc cancels.")
    }
}

private struct EmptyColors: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "paintpalette")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text("No colors yet")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Pick a color anywhere on screen and it's copied, ready to paste. It waits here too.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One picked color: the swatch, with its code in the chosen format.
private struct ColorSwatch: View {
    let color: PickedColor
    let feature: ColorPickerFeature
    @State private var isHovered = false

    var body: some View {
        let copied = feature.justCopied == color.id
        let text = ColorText.string(color, as: feature.format)
        VStack(alignment: .leading, spacing: 5) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color.swiftUIColor)
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(.white.opacity(0.15), lineWidth: 0.5)
                }
                .overlay {
                    if copied {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(color.isLight ? .black : .white)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            Text(text)
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(6)
        .frame(width: 84, height: 84)
        .background(.white.opacity(isHovered ? 0.13 : 0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(Motion.list, value: copied)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture { feature.copy(color) }
        .help("Copy \(text)")
        .contextMenu {
            ForEach(ColorFormat.allCases, id: \.self) { format in
                Button("Copy \(ColorText.string(color, as: format))") { feature.copy(color, as: format) }
            }
            Divider()
            Button("Delete") { withAnimation(Motion.list) { feature.remove(color) } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Copies it again")
    }
}

/// The moment after a pick, in the closed notch: the color on the left, its code on the right.
@MainActor
public final class ColorPickerRenderer: ActivityRenderer {
    private let feature: ColorPickerFeature

    public init(feature: ColorPickerFeature) {
        self.feature = feature
    }

    public func compactLeading(for _: Activity) -> AnyView? {
        guard let color = feature.lastPicked else { return nil }
        return AnyView(
            Circle()
                .fill(color.swiftUIColor)
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        )
    }

    public func compactTrailing(for _: Activity) -> AnyView? {
        AnyView(
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .accessibilityHidden(true)
        )
    }

    /// The code is too long for an ear: it goes in the strip under the camera.
    public func showsCompactDetail(for _: Activity) -> Bool {
        feature.lastPicked != nil
    }

    public func compactDetail(for activity: Activity) -> AnyView? {
        guard let text = activity.subtitle else { return nil }
        return AnyView(
            Text("Copied \(text)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity)
                .frame(height: 17)
        )
    }

    public func expanded(for activity: Activity) -> AnyView? {
        guard let color = feature.lastPicked else { return nil }
        return AnyView(PickedCard(color: color, copied: activity.subtitle))
    }
}

/// The open notch during the moment.
private struct PickedCard: View {
    let color: PickedColor
    let copied: String?

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.swiftUIColor)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.15), lineWidth: 0.5)
                }
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(copied.map { "Copied \($0)" } ?? "Color copied")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.white)
                Text("\(ColorText.string(color, as: .rgb)) · \(ColorText.string(color, as: .hsl))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 0)
        }
    }
}
