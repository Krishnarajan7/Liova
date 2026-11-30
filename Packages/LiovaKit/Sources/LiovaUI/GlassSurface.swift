import SwiftUI

public extension View {
    /// Puts the view on Liquid Glass on macOS 26, and on `fallback` before it.
    ///
    /// For surfaces that sit over something worth seeing through to: the side bars over the
    /// desktop, a card inside the open notch. The closed notch itself stays black (see
    /// `NotchSurface`). Glass costs nothing while it isn't on screen, and every surface that
    /// uses this is only on screen for a moment or while the notch is open.
    ///
    /// - Parameters:
    ///   - shape: The glass's outline; `fallback` should fill the same shape.
    ///   - tint: A colour mixed into the glass, e.g. a drop zone's accent.
    ///   - fallback: The surface on macOS 14 and 15, drawn behind the view.
    @ViewBuilder
    func glassSurface(
        in shape: some Shape,
        tint: Color? = nil,
        @ViewBuilder fallback: () -> some View
    ) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint), in: shape)
        } else {
            background { fallback() }
        }
    }
}
