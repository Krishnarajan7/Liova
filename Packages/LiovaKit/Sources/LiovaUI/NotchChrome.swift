import Observation
import SwiftUI

/// The open notch's frame around the content: pages (tabs), the status shown beside the
/// camera, and actions like opening Settings. The app fills it once at launch.
///
/// Like `ActivityRendererRegistry`, this keeps feature views out of `LiovaUI`: a feature
/// contributes a page or a status view without the notch knowing what it is.
@MainActor
@Observable
public final class NotchChrome {
    public struct Page: Identifiable {
        public let id: String
        public let symbol: String
        public let title: String
        let content: () -> AnyView
        /// Whether the page shows right now (e.g. Calendar only once it's turned on).
        let isAvailable: () -> Bool
        /// False for pages opened from a status view (with `openNotchPage`) instead of the
        /// page bar, like the headphones page behind the headphones status.
        let showsInBar: Bool

        public init(
            id: String,
            symbol: String,
            title: String,
            showsInBar: Bool = true,
            isAvailable: @escaping () -> Bool = { true },
            content: @escaping () -> AnyView
        ) {
            self.id = id
            self.symbol = symbol
            self.title = title
            self.showsInBar = showsInBar
            self.isAvailable = isAvailable
            self.content = content
        }
    }

    /// The built-in page: live activities.
    public static let homePageID = "home"
    /// Every page in a grid, for the ones the bar has no room for.
    public static let morePageID = "more"

    @ObservationIgnored public private(set) var pages: [Page] = []
    /// Shown right of the camera when no brief event is (e.g. battery level).
    @ObservationIgnored public var trailingStatus: (() -> AnyView)?
    @ObservationIgnored public var openSettings: (() -> Void)?
    /// The page to show while files are dragged onto the notch (e.g. the Shelf).
    @ObservationIgnored public var dropPageID: String?

    /// Pages the user asked to keep in the bar, most recent first: they get its room first.
    public private(set) var keptInBar: [String]
    /// Pages the user put away in More.
    public private(set) var movedToMore: Set<String>
    @ObservationIgnored private let defaults: UserDefaults

    private enum Keys {
        static let kept = "notchBar.kept"
        static let moved = "notchBar.movedToMore"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keptInBar = defaults.stringArray(forKey: Keys.kept) ?? []
        movedToMore = Set(defaults.stringArray(forKey: Keys.moved) ?? [])
    }

    public func keepInBar(_ id: String) {
        guard id != Self.homePageID else { return }
        movedToMore.remove(id)
        keptInBar.removeAll { $0 == id }
        keptInBar.insert(id, at: 0)
        save()
    }

    public func moveToMore(_ id: String) {
        guard id != Self.homePageID else { return }
        keptInBar.removeAll { $0 == id }
        movedToMore.insert(id)
        save()
    }

    private func save() {
        defaults.set(keptInBar, forKey: Keys.kept)
        defaults.set(movedToMore.sorted(), forKey: Keys.moved)
    }

    public func addPage(_ page: Page) {
        pages.removeAll { $0.id == page.id }
        pages.append(page)
    }

    var visiblePages: [Page] {
        pages.filter { $0.isAvailable() }
    }

    var allPageIDs: [String] {
        [Self.homePageID, Self.morePageID] + visiblePages.map(\.id)
    }

    /// The pages that can have an icon in the bar, in their own order (Home is always there).
    var barPageIDs: [String] {
        visiblePages.filter(\.showsInBar).map(\.id)
    }

    /// What the bar shows when it has room for `slots` icons: Home, then the pages the user
    /// kept, then the rest in order, each in its own place. When they don't all fit, or the
    /// user moved some away, the last slot is More, which lists every page.
    func barLayout(slots: Int) -> BarLayout {
        let candidates = barPageIDs
        let kept = keptInBar.filter(candidates.contains)
        let ranked = kept + candidates.filter { !kept.contains($0) && !movedToMore.contains($0) }
        let room = max(slots, 2) - 1 // Home
        if ranked.count == candidates.count, ranked.count <= room {
            return BarLayout(ids: [Self.homePageID] + candidates, inMore: [])
        }
        let shown = Set(ranked.prefix(max(room - 1, 0))) // and More
        return BarLayout(
            ids: [Self.homePageID] + candidates.filter(shown.contains) + [Self.morePageID],
            inMore: candidates.filter { !shown.contains($0) }
        )
    }

    func page(_ id: String) -> Page? {
        pages.first { $0.id == id }
    }
}

/// The page bar's icons, and the pages waiting in More.
struct BarLayout: Equatable {
    var ids: [String]
    var inMore: [String]
}

/// Opens a page of the open notch by ID. Status views use it for pages that aren't in the
/// page bar.
public struct OpenNotchPageAction: Sendable {
    let action: @MainActor @Sendable (String) -> Void

    @MainActor public func callAsFunction(_ pageID: String) {
        action(pageID)
    }
}

public extension EnvironmentValues {
    @Entry var openNotchPage = OpenNotchPageAction { _ in }
}
