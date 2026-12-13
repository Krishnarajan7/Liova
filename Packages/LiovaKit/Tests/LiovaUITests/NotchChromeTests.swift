import Foundation
@testable import LiovaUI
import SwiftUI
import Testing

@MainActor
struct NotchChromeBarTests {
    private let suite = "NotchChromeBarTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let chrome: NotchChrome

    init() {
        defaults = UserDefaults(suiteName: suite)!
        chrome = NotchChrome(defaults: defaults)
        for id in ["shelf", "timers", "calendar", "weather", "system", "clipboard", "colors", "sound", "record"] {
            chrome.addPage(NotchChrome.Page(id: id, symbol: "circle", title: id) { AnyView(EmptyView()) })
        }
        chrome
            .addPage(NotchChrome.Page(id: "headphones", symbol: "headphones", title: "Headphones", showsInBar: false) {
                AnyView(EmptyView())
            })
    }

    @Test func everythingFitsSoThereIsNoMore() {
        let layout = chrome.barLayout(slots: 10)
        #expect(layout.ids == [
            "home",
            "shelf",
            "timers",
            "calendar",
            "weather",
            "system",
            "clipboard",
            "colors",
            "sound",
            "record",
        ])
        #expect(layout.inMore.isEmpty)
    }

    @Test func whatDoesNotFitWaitsInMore() {
        let layout = chrome.barLayout(slots: 8)
        #expect(layout.ids == ["home", "shelf", "timers", "calendar", "weather", "system", "clipboard", "more"])
        #expect(layout.inMore == ["colors", "sound", "record"])
        #expect(layout.ids.count == 8, "never more icons than slots")
    }

    @Test func aPageKeptInTheBarGetsRoomButKeepsItsPlace() {
        chrome.keepInBar("record")
        let layout = chrome.barLayout(slots: 8)
        #expect(layout.ids == ["home", "shelf", "timers", "calendar", "weather", "system", "record", "more"])
        #expect(layout.inMore == ["clipboard", "colors", "sound"])
    }

    @Test func aPageMovedToMoreStaysThereEvenWithRoom() {
        chrome.moveToMore("calendar")
        let layout = chrome.barLayout(slots: 20)
        #expect(!layout.ids.contains("calendar"))
        #expect(layout.ids.last == "more")
        #expect(layout.inMore == ["calendar"])
        chrome.keepInBar("calendar")
        #expect(chrome.barLayout(slots: 20).inMore.isEmpty)
    }

    @Test func choicesAreRemembered() {
        chrome.keepInBar("sound")
        chrome.moveToMore("weather")
        let again = NotchChrome(defaults: defaults)
        #expect(again.keptInBar == ["sound"])
        #expect(again.movedToMore == ["weather"])
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func aTinyBarStillHasHomeAndMore() {
        let layout = chrome.barLayout(slots: 1)
        #expect(layout.ids == ["home", "more"])
        #expect(layout.inMore.count == 9)
    }

    @Test func hiddenPagesAreNeverInTheBar() {
        #expect(!chrome.barLayout(slots: 20).ids.contains("headphones"))
        #expect(!chrome.barLayout(slots: 3).inMore.contains("headphones"))
    }
}
