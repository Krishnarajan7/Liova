import AppKit
@testable import LiovaProviders
import Testing

@MainActor
struct SystemTouchBarTests {
    @Test func unavailableWithoutATouchBar() {
        var asked = 0
        let bar = SystemTouchBar(hasTouchBar: {
            asked += 1
            return false
        })
        #expect(!bar.isAvailable)
        // Calls do nothing, and the hardware is looked up only once.
        let item = NSCustomTouchBarItem(identifier: .init("app.liova.test"))
        bar.addToControlStrip(item)
        bar.removeFromControlStrip(item)
        #expect(!bar.isAvailable)
        #expect(asked == 1)
    }

    @Test func unavailableWhenTheFrameworkIsMissing() {
        let bar = SystemTouchBar(frameworkPath: "/nonexistent/DFRFoundation", hasTouchBar: { true })
        #expect(!bar.isAvailable)
    }
}
