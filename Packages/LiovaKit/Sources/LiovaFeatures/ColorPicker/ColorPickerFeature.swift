import AppKit
import Foundation
import LiovaCore
import LiovaPluginKit
import LiovaProviders
import Observation

/// A color picked from the screen.
public struct PickedColor: Identifiable, Equatable, Sendable, Codable {
    public let id: UUID
    /// sRGB, each 0 to 1.
    public var red: Double
    public var green: Double
    public var blue: Double
    public var pickedAt: Date

    public init(id: UUID = UUID(), red: Double, green: Double, blue: Double, pickedAt: Date) {
        self.id = id
        self.red = Self.clamp(red)
        self.green = Self.clamp(green)
        self.blue = Self.clamp(blue)
        self.pickedAt = pickedAt
    }

    /// 0 to 255 per channel, rounded, as color pickers and CSS show them.
    public struct Bytes: Equatable, Sendable {
        public var red: Int
        public var green: Int
        public var blue: Int
    }

    /// Hue in degrees (0..<360), saturation and lightness 0 to 1.
    public struct HSL: Equatable, Sendable {
        public var hue: Double
        public var saturation: Double
        public var lightness: Double
    }

    public var rgb255: Bytes {
        Bytes(red: Self.byte(red), green: Self.byte(green), blue: Self.byte(blue))
    }

    public var hsl: HSL {
        let maximum = max(red, green, blue)
        let minimum = min(red, green, blue)
        let lightness = (maximum + minimum) / 2
        let delta = maximum - minimum
        guard delta > 0.000_001 else { return HSL(hue: 0, saturation: 0, lightness: lightness) }
        let saturation = delta / (1 - abs(2 * lightness - 1))
        var hue: Double = if maximum == red {
            ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
        } else if maximum == green {
            (blue - red) / delta + 2
        } else {
            (red - green) / delta + 4
        }
        hue *= 60
        if hue < 0 {
            hue += 360
        }
        return HSL(hue: hue, saturation: min(saturation, 1), lightness: lightness)
    }

    /// Relative luminance (WCAG), to choose readable text on top of the color.
    public var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.040_45 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Whether dark text reads better on it than white.
    public var isLight: Bool {
        luminance > 0.4
    }

    /// The same color, whatever the decimals: two picks of one pixel are one color.
    func isSameColor(as other: PickedColor) -> Bool {
        rgb255 == other.rgb255
    }

    private static func byte(_ channel: Double) -> Int {
        Int((channel * 255).rounded())
    }

    private static func clamp(_ value: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : 0
    }
}

/// How a picked color is written out. Pure, so it's unit-tested.
public enum ColorText {
    public static func string(_ color: PickedColor, as format: ColorFormat) -> String {
        switch format {
        case .hex:
            let bytes = color.rgb255
            return String(format: "#%02X%02X%02X", bytes.red, bytes.green, bytes.blue)
        case .rgb:
            let bytes = color.rgb255
            return "rgb(\(bytes.red), \(bytes.green), \(bytes.blue))"
        case .hsl:
            let hsl = color.hsl
            // Rounded hue can reach 360, which is 0 again.
            let degrees = Int(hsl.hue.rounded()) % 360
            let saturation = Int((hsl.saturation * 100).rounded())
            return "hsl(\(degrees), \(saturation)%, \(Int((hsl.lightness * 100).rounded()))%)"
        case .swiftUI:
            return "Color(red: \(decimal(color.red)), green: \(decimal(color.green)), blue: \(decimal(color.blue)))"
        }
    }

    /// Up to three decimals, without trailing zeros: 1, 0.5, 0.118.
    static func decimal(_ value: Double) -> String {
        var text = String(format: "%.3f", value)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }
}

/// The color picker: pick any color on screen, have it copied, and find it again on the
/// Colors page.
///
/// Picking is macOS's own magnifier, so Liova never sees the screen, only the color clicked.
/// The colors picked lately are kept between launches (colors aren't private).
@MainActor
@Observable
public final class ColorPickerFeature {
    /// Newest first.
    public private(set) var colors: [PickedColor] = []
    /// The color just copied, for a moment, so the page can say so.
    public private(set) var justCopied: PickedColor.ID?
    /// The magnifier is showing.
    public private(set) var isPicking = false
    /// The last pick, for the moment in the closed notch.
    public private(set) var lastPicked: PickedColor?

    public static let pageID = "colors"
    static let maxColors = 16

    @ObservationIgnored private let engine: ActivityEngine
    @ObservationIgnored private let settings: LiovaSettings
    @ObservationIgnored private let sampler: any ColorSampling
    @ObservationIgnored private let store: ColorHistoryStore
    @ObservationIgnored private let writeText: @MainActor (String) -> Void
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var copiedTask: Task<Void, Never>?

    public init(
        engine: ActivityEngine,
        settings: LiovaSettings,
        sampler: any ColorSampling = SystemColorSampler(),
        store: ColorHistoryStore = .standard,
        writeText: @escaping @MainActor (String) -> Void = ColorPickerFeature.copyToPasteboard,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.engine = engine
        self.settings = settings
        self.sampler = sampler
        self.store = store
        self.writeText = writeText
        self.now = now
        colors = store.load()
    }

    public var isEnabled: Bool {
        settings.colorPickerEnabled
    }

    public var format: ColorFormat {
        get { settings.colorFormat }
        set { settings.colorFormat = newValue }
    }

    public func syncWithSettings() {
        guard !isEnabled else { return }
        engine.endAll(source: ColorPickerPolicy.source)
    }

    // MARK: - Actions

    /// Shows the magnifier. The color clicked is copied in the chosen format and kept.
    public func pick() {
        guard isEnabled, !isPicking else { return }
        isPicking = true
        sampler.sample { [weak self] sampled in
            self?.finishPick(sampled)
        }
    }

    /// Copies the color again, in `format` or the chosen one.
    public func copy(_ color: PickedColor, as format: ColorFormat? = nil) {
        writeText(ColorText.string(color, as: format ?? self.format))
        justCopied = color.id
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.justCopied = nil
        }
    }

    public func remove(_ color: PickedColor) {
        colors.removeAll { $0.id == color.id }
        save()
    }

    public func clear() {
        colors.removeAll()
        save()
    }

    // MARK: - Picks

    func finishPick(_ sampled: SampledColor?) {
        isPicking = false
        guard let sampled else { return } // Esc
        let color = PickedColor(red: sampled.red, green: sampled.green, blue: sampled.blue, pickedAt: now())
        // Picked again: it moves to the front instead of showing twice.
        colors.removeAll { $0.isSameColor(as: color) }
        colors.insert(color, at: 0)
        if colors.count > Self.maxColors {
            colors.removeLast(colors.count - Self.maxColors)
        }
        save()
        lastPicked = color
        copy(color)
        try? engine.start(ColorPickerPolicy.activity(for: color, format: format))
    }

    private func save() {
        do {
            try store.save(colors)
        } catch {
            Log.feature.error("Picked colors couldn't be saved: \(error.localizedDescription, privacy: .public)")
        }
    }

    public static func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

public enum ColorPickerPolicy {
    public static let source = "tool.color"
    public static let activityID: ActivityID = "tool.color.picked"
    /// Long enough to read the code, short enough not to linger.
    public static let duration: TimeInterval = 2.5

    static func activity(for color: PickedColor, format: ColorFormat) -> Activity {
        Activity(
            id: activityID,
            source: source,
            priority: .normal,
            title: "Color copied",
            subtitle: ColorText.string(color, as: format),
            symbol: "eyedropper",
            tint: .accent,
            expiresAt: color.pickedAt + duration
        )
    }
}

/// Colors picked lately, in Application Support.
public struct ColorHistoryStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static var standard: ColorHistoryStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ColorHistoryStore(fileURL: support.appendingPathComponent("Liova/colors.json"))
    }

    public func load() -> [PickedColor] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([PickedColor].self, from: data)) ?? []
    }

    public func save(_ colors: [PickedColor]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(colors).write(to: fileURL, options: .atomic)
    }
}
