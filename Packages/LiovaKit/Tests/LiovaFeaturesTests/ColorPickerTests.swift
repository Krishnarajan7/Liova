import Foundation
import LiovaCore
@testable import LiovaFeatures
import LiovaPluginKit
import LiovaProviders
@testable import LiovaUI
import SwiftUI
import Testing

private let dodgerBlue = PickedColor(red: 30 / 255, green: 144 / 255, blue: 1, pickedAt: .distantPast)

struct ColorTextTests {
    @Test func everyFormat() {
        #expect(ColorText.string(dodgerBlue, as: .hex) == "#1E90FF")
        #expect(ColorText.string(dodgerBlue, as: .rgb) == "rgb(30, 144, 255)")
        #expect(ColorText.string(dodgerBlue, as: .hsl) == "hsl(210, 100%, 56%)")
        #expect(ColorText.string(dodgerBlue, as: .swiftUI) == "Color(red: 0.118, green: 0.565, blue: 1)")
    }

    @Test func greysHaveNoHueAndEdgesStayInRange() {
        let grey = PickedColor(red: 0.5, green: 0.5, blue: 0.5, pickedAt: .distantPast)
        #expect(ColorText.string(grey, as: .hsl) == "hsl(0, 0%, 50%)")
        let white = PickedColor(red: 1, green: 1, blue: 1, pickedAt: .distantPast)
        #expect(ColorText.string(white, as: .hex) == "#FFFFFF")
        #expect(ColorText.string(white, as: .swiftUI) == "Color(red: 1, green: 1, blue: 1)")
        // Out-of-gamut or broken values from a wide-color screen are clamped.
        let wild = PickedColor(red: 1.2, green: -0.1, blue: .nan, pickedAt: .distantPast)
        #expect(ColorText.string(wild, as: .hex) == "#FF0000")
    }

    @Test func hueWrapsAroundRed() {
        // Red with a little blue: hue just under 360 rounds to 0, not 360.
        let almostRed = PickedColor(red: 1, green: 0, blue: 0.001, pickedAt: .distantPast)
        #expect(ColorText.string(almostRed, as: .hsl) == "hsl(0, 100%, 50%)")
        let magenta = PickedColor(red: 1, green: 0, blue: 1, pickedAt: .distantPast)
        #expect(ColorText.string(magenta, as: .hsl) == "hsl(300, 100%, 50%)")
    }

    @Test func lightColorsGetDarkText() {
        #expect(PickedColor(red: 1, green: 1, blue: 0.8, pickedAt: .distantPast).isLight)
        #expect(!PickedColor(red: 0.1, green: 0.1, blue: 0.3, pickedAt: .distantPast).isLight)
    }
}

@MainActor
final class FakeSampler: ColorSampling {
    var pending: [(SampledColor?) -> Void] = []

    func sample(_ completion: @escaping @MainActor (SampledColor?) -> Void) {
        pending.append(completion)
    }

    func click(_ color: SampledColor?) {
        pending.removeFirst()(color)
    }
}

@MainActor
struct ColorPickerFeatureTests {
    private let engine = ActivityEngine()
    private let scratch = ScratchDefaults()
    private let settings: LiovaSettings
    private let sampler = FakeSampler()
    private let store = ColorHistoryStore(
        fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("liova-colors-\(UUID()).json")
    )
    private final class Clipboard {
        var text: [String] = []
    }

    private let clipboard = Clipboard()
    private let start = Date()

    init() {
        settings = LiovaSettings(defaults: scratch.defaults)
    }

    private func feature() -> ColorPickerFeature {
        let clipboard = clipboard
        let start = start
        return ColorPickerFeature(
            engine: engine, settings: settings, sampler: sampler, store: store,
            writeText: { clipboard.text.append($0) },
            now: { start }
        )
    }

    @Test func aPickIsCopiedKeptAndShown() {
        let colors = feature()
        colors.pick()
        #expect(colors.isPicking)
        sampler.click(SampledColor(red: 30 / 255, green: 144 / 255, blue: 1))
        #expect(!colors.isPicking)
        #expect(clipboard.text == ["#1E90FF"])
        #expect(colors.colors.count == 1)
        #expect(colors.lastPicked == colors.colors.first)
        let moment = engine.activity(ColorPickerPolicy.activityID)
        #expect(moment?.subtitle == "#1E90FF")
        #expect(moment?.expiresAt == start + ColorPickerPolicy.duration)
    }

    @Test func escapeCopiesNothing() {
        let colors = feature()
        colors.pick()
        sampler.click(nil)
        #expect(!colors.isPicking)
        #expect(clipboard.text.isEmpty)
        #expect(colors.colors.isEmpty)
        #expect(engine.activities.isEmpty)
    }

    @Test func oneMagnifierAtATimeAndNoneWhenOff() {
        let colors = feature()
        colors.pick()
        colors.pick()
        #expect(sampler.pending.count == 1)
        sampler.click(nil)
        settings.colorPickerEnabled = false
        colors.pick()
        #expect(sampler.pending.isEmpty)
    }

    @Test func theChosenFormatIsCopied() {
        let colors = feature()
        colors.format = .rgb
        colors.pick()
        sampler.click(SampledColor(red: 1, green: 0, blue: 0))
        #expect(clipboard.text == ["rgb(255, 0, 0)"])
        colors.copy(colors.colors[0], as: .swiftUI)
        #expect(clipboard.text.last == "Color(red: 1, green: 0, blue: 0)")
        #expect(colors.justCopied == colors.colors[0].id)
    }

    @Test func pickingAgainMovesItUpAndHistoryIsCapped() {
        let colors = feature()
        for step in 0 ... ColorPickerFeature.maxColors + 3 {
            colors.pick()
            sampler.click(SampledColor(red: Double(step) / 255, green: 0, blue: 0))
        }
        #expect(colors.colors.count == ColorPickerFeature.maxColors)
        colors.pick()
        sampler.click(SampledColor(red: 5 / 255, green: 0, blue: 0))
        #expect(colors.colors.count == ColorPickerFeature.maxColors)
        #expect(colors.colors.first?.rgb255.red == 5)
        #expect(colors.colors.count(where: { $0.rgb255.red == 5 }) == 1)
    }

    @Test func historySurvivesARelaunchAndClearForgetsIt() {
        let first = feature()
        first.pick()
        sampler.click(SampledColor(red: 0, green: 1, blue: 0))
        #expect(feature().colors.map(\.rgb255.green) == [255])
        first.clear()
        #expect(feature().colors.isEmpty)
        try? FileManager.default.removeItem(at: store.fileURL)
    }

    @Test func turningItOffEndsTheMoment() {
        let colors = feature()
        colors.pick()
        sampler.click(SampledColor(red: 0, green: 0, blue: 1))
        #expect(engine.activity(ColorPickerPolicy.activityID) != nil)
        settings.colorPickerEnabled = false
        colors.syncWithSettings()
        #expect(engine.activities.isEmpty)
    }
}

/// The Colors page and the moment after a pick, rendered for review (`LIOVA_SNAPSHOT_DIR`).
extension FeatureSnapshotExport {
    @Test func colorPicker() throws {
        let sampler = FakeSampler()
        let store = ColorHistoryStore(
            fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("liova-colors-\(UUID()).json")
        )
        defer { try? FileManager.default.removeItem(at: store.fileURL) }
        let colors = ColorPickerFeature(engine: engine, settings: settings, sampler: sampler, store: store) { _ in }
        renderers.register(ColorPickerRenderer(feature: colors), forSource: ColorPickerPolicy.source)
        chrome.addPage(NotchChrome.Page(id: ColorPickerFeature.pageID, symbol: "eyedropper", title: "Colors") {
            AnyView(ColorPickerPage(feature: colors))
        })
        chrome.openSettings = {}
        try render("colors-0-empty", .expanded, page: ColorPickerFeature.pageID)
        let picks = [
            SampledColor(red: 0.98, green: 0.36, blue: 0.33),
            SampledColor(red: 0.99, green: 0.78, blue: 0.24),
            SampledColor(red: 0.2, green: 0.78, blue: 0.45),
            SampledColor(red: 0.95, green: 0.95, blue: 0.92),
            SampledColor(red: 0.12, green: 0.56, blue: 1.0),
        ]
        for color in picks {
            colors.pick()
            sampler.click(color)
        }
        try render("colors-1-picked-closed", .closed)
        try render("colors-2-picked-expanded", .expanded)
        engine.endAll(source: ColorPickerPolicy.source)
        try render("colors-3-page", .expanded, page: ColorPickerFeature.pageID)
    }
}
