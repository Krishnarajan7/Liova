import AppKit

/// A color read from the screen, in sRGB, each channel 0 to 1.
public struct SampledColor: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// Lets the user pick a color anywhere on screen.
@MainActor
public protocol ColorSampling: AnyObject {
    /// Shows the magnifier; calls back once with the color, or nil when the user pressed Esc.
    func sample(_ completion: @escaping @MainActor (SampledColor?) -> Void)
}

/// macOS's own screen color picker (the magnifier from the Colors panel's eyedropper).
///
/// It needs no Screen Recording permission: macOS draws the magnifier and hands back only
/// the one color the user clicked.
@MainActor
public final class SystemColorSampler: ColorSampling {
    private var sampler: NSColorSampler?

    public init() {}

    public func sample(_ completion: @escaping @MainActor (SampledColor?) -> Void) {
        // One magnifier at a time: a second request while one is showing is ignored.
        guard sampler == nil else { return }
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { [weak self] color in
            let picked = color.flatMap(Self.sRGB)
            MainActor.assumeIsolated {
                self?.sampler = nil
                completion(picked)
            }
        }
    }

    nonisolated static func sRGB(_ color: NSColor) -> SampledColor? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        return SampledColor(
            red: Double(srgb.redComponent),
            green: Double(srgb.greenComponent),
            blue: Double(srgb.blueComponent)
        )
    }
}
