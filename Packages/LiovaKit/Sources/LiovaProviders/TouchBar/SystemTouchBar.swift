import AppKit
import Darwin
import IOKit
import os

/// Puts an item in the Touch Bar's Control Strip and shows a bar over every app. Behind a
/// protocol so the Touch Bar controller can be tried without touching the real Touch Bar.
@MainActor
public protocol SystemTouchBarPresenting: AnyObject {
    /// False on Macs without a Touch Bar, or when a macOS update removed what this needs.
    var isAvailable: Bool { get }
    /// Adds the item to the Control Strip, the part of the Touch Bar macOS keeps on screen.
    func addToControlStrip(_ item: NSTouchBarItem)
    func removeFromControlStrip(_ item: NSTouchBarItem)
    /// Shows `touchBar` over whatever app is in front, until it's minimized or dismissed.
    func present(_ touchBar: NSTouchBar, from item: NSTouchBarItem)
    /// Hides `touchBar` and leaves its Control Strip item, so a tap brings it back.
    func minimize(_ touchBar: NSTouchBar)
    func dismiss(_ touchBar: NSTouchBar)
}

/// The Touch Bar through AppKit's and `DFRFoundation`'s private Control Strip calls.
///
/// A Touch Bar that stays visible whatever app is in front has no public API (see ADR-018).
/// Every symbol is looked up at run time and never linked: if any is missing, `isAvailable`
/// is false and every call does nothing, so a macOS update can't crash Liova. On a Mac without
/// a Touch Bar nothing is loaded at all.
@MainActor
public final class SystemTouchBar: SystemTouchBarPresenting {
    public static let defaultFrameworkPath =
        "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation"

    private typealias SetControlStripPresence = @convention(c) (NSString, ObjCBool) -> Void
    private typealias ShowsCloseBox = @convention(c) (ObjCBool) -> Void

    private static let addTrayItem = NSSelectorFromString("addSystemTrayItem:")
    private static let removeTrayItem = NSSelectorFromString("removeSystemTrayItem:")
    private static let presentModal = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
    private static let minimizeModal = NSSelectorFromString("minimizeSystemModalTouchBar:")
    private static let dismissModal = NSSelectorFromString("dismissSystemModalTouchBar:")

    private struct Symbols {
        var setPresence: SetControlStripPresence
        var showsCloseBox: ShowsCloseBox
    }

    private static let log = Logger(subsystem: "app.liova.Liova", category: "touchbar")

    private let frameworkPath: String
    private let hasTouchBar: () -> Bool
    private var resolved = false
    private var symbols: Symbols?

    /// - Parameters:
    ///   - frameworkPath: injectable so tests can exercise the missing-framework path.
    ///   - hasTouchBar: injectable so tests never depend on the Mac they run on.
    public init(
        frameworkPath: String = SystemTouchBar.defaultFrameworkPath,
        hasTouchBar: @escaping () -> Bool = TouchBarHardware.isPresent
    ) {
        self.frameworkPath = frameworkPath
        self.hasTouchBar = hasTouchBar
    }

    public var isAvailable: Bool {
        resolveSymbols() != nil
    }

    public func addToControlStrip(_ item: NSTouchBarItem) {
        guard let symbols = resolveSymbols() else { return }
        _ = (NSTouchBarItem.self as AnyObject).perform(Self.addTrayItem, with: item)
        symbols.setPresence(item.identifier.rawValue as NSString, true)
    }

    public func removeFromControlStrip(_ item: NSTouchBarItem) {
        guard let symbols = resolveSymbols() else { return }
        symbols.setPresence(item.identifier.rawValue as NSString, false)
        _ = (NSTouchBarItem.self as AnyObject).perform(Self.removeTrayItem, with: item)
    }

    public func present(_ touchBar: NSTouchBar, from item: NSTouchBarItem) {
        guard let symbols = resolveSymbols() else { return }
        // The system's close box (×) at the left minimizes back to the Control Strip.
        symbols.showsCloseBox(true)
        _ = (NSTouchBar.self as AnyObject).perform(Self.presentModal, with: touchBar, with: item.identifier.rawValue)
    }

    public func minimize(_ touchBar: NSTouchBar) {
        guard resolveSymbols() != nil else { return }
        _ = (NSTouchBar.self as AnyObject).perform(Self.minimizeModal, with: touchBar)
    }

    public func dismiss(_ touchBar: NSTouchBar) {
        guard resolveSymbols() != nil else { return }
        _ = (NSTouchBar.self as AnyObject).perform(Self.dismissModal, with: touchBar)
    }

    /// Resolves once. Like `DisplayServicesBrightness`, the handle is never closed: the
    /// framework stays loaded for the life of the process.
    private func resolveSymbols() -> Symbols? {
        if resolved {
            return symbols
        }
        resolved = true
        guard hasTouchBar() else { return nil }
        let touchBar = NSTouchBar.self as AnyObject
        let item = NSTouchBarItem.self as AnyObject
        guard item.responds(to: Self.addTrayItem), item.responds(to: Self.removeTrayItem),
              touchBar.responds(to: Self.presentModal), touchBar.responds(to: Self.minimizeModal),
              touchBar.responds(to: Self.dismissModal)
        else {
            Self.log.notice("Touch Bar system tray calls missing; agents stay off the Touch Bar")
            return nil
        }
        guard let handle = dlopen(frameworkPath, RTLD_LAZY | RTLD_LOCAL),
              let setPresence = dlsym(handle, "DFRElementSetControlStripPresenceForIdentifier"),
              let showsCloseBox = dlsym(handle, "DFRSystemModalShowsCloseBoxWhenFrontMost")
        else {
            Self.log.notice("DFRFoundation unavailable; agents stay off the Touch Bar")
            return nil
        }
        symbols = Symbols(
            setPresence: unsafeBitCast(setPresence, to: SetControlStripPresence.self),
            showsCloseBox: unsafeBitCast(showsCloseBox, to: ShowsCloseBox.self)
        )
        return symbols
    }
}

/// Whether this Mac has a Touch Bar.
public enum TouchBarHardware {
    /// The Touch Bar is a USB device named "Touch Bar Display" behind the T1/T2 chip. One
    /// registry lookup, no permission needed. False on every Mac without one, including
    /// T2 Macs like the MacBook Air.
    public static func isPresent() -> Bool {
        guard let matching = IOServiceNameMatching("Touch Bar Display") else { return false }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != IO_OBJECT_NULL else { return false }
        IOObjectRelease(service)
        return true
    }
}
