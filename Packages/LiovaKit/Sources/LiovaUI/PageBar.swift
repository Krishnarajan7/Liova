import SwiftUI

/// Page icons with a highlight that slides to the selected one.
struct PageBar: View {
    let model: NotchModel
    let chrome: NotchChrome
    let ids: [String]
    /// The pages behind More. While one is open, More shows its icon, so you can see where
    /// you are; tapping it goes back to the list.
    let inMore: [String]
    let highlight: Namespace.ID

    static let iconWidth: CGFloat = 20
    static let spacing: CGFloat = 1
    /// What the right side keeps for the status (camera and mic, battery) and the gear.
    static let statusRoom: CGFloat = 76

    /// How many icons fit in `width`.
    static func slots(in width: CGFloat) -> Int {
        guard width >= iconWidth else { return 0 }
        return Int((width + spacing) / (iconWidth + spacing))
    }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(ids, id: \.self) { id in
                let isSelected = isSelected(id)
                Button {
                    withAnimation(Motion.spring(response: 0.3, dampingFraction: 0.82)) {
                        // More, even while one of its pages is open, goes to the list.
                        model.selectedPage = id
                    }
                } label: {
                    Image(systemName: symbol(for: id))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(isSelected ? 1 : 0.45))
                        .frame(width: Self.iconWidth, height: 22)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(.white.opacity(0.15))
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(title(for: id))
                .accessibilityLabel(Text(title(for: id)))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .contextMenu {
                    if id != NotchChrome.homePageID, id != NotchChrome.morePageID {
                        Button("Move to More") {
                            withAnimation(Motion.list) { chrome.moveToMore(id) }
                        }
                    }
                }
            }
        }
    }

    private func isSelected(_ id: String) -> Bool {
        model.selectedPage == id || (id == NotchChrome.morePageID && inMore.contains(model.selectedPage))
    }

    private func symbol(for id: String) -> String {
        switch id {
        case NotchChrome.homePageID: return "house.fill"
        case NotchChrome.morePageID:
            if inMore.contains(model.selectedPage), let page = chrome.page(model.selectedPage) {
                return page.symbol
            }
            return "square.grid.2x2.fill"
        default: return chrome.page(id)?.symbol ?? "circle"
        }
    }

    private func title(for id: String) -> String {
        switch id {
        case NotchChrome.homePageID: "Home"
        case NotchChrome.morePageID: "More"
        default: chrome.page(id)?.title ?? ""
        }
    }
}

/// Every page, named, for the ones the bar has no room for. Right-click one to keep it in
/// the bar or put it away here.
struct MorePage: View {
    let model: NotchModel
    let chrome: NotchChrome

    private let columns = [GridItem(.adaptive(minimum: 66, maximum: 90), spacing: 6)]

    var body: some View {
        let ids = chrome.barPageIDs
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(ids, id: \.self) { id in
                    if let page = chrome.page(id) {
                        MoreTile(
                            page: page,
                            isKept: chrome.keptInBar.contains(id),
                            isMoved: chrome.movedToMore.contains(id)
                        ) {
                            withAnimation(Motion.spring(response: 0.3, dampingFraction: 0.82)) {
                                model.selectedPage = id
                            }
                        } keep: {
                            withAnimation(Motion.list) { chrome.keepInBar(id) }
                        } move: {
                            withAnimation(Motion.list) { chrome.moveToMore(id) }
                        }
                    }
                }
            }
            Text("Right-click a page to keep it in the bar.")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.4))
        }
    }
}

struct MoreTile: View {
    let page: NotchChrome.Page
    let isKept: Bool
    let isMoved: Bool
    let open: () -> Void
    let keep: () -> Void
    let move: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            VStack(spacing: 5) {
                Image(systemName: page.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(height: 18)
                Text(page.title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white.opacity(isHovered ? 0.95 : 0.75))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                .white.opacity(isHovered ? 0.12 : 0.06),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(Text(page.title))
        .contextMenu {
            if !isKept {
                Button("Keep in bar", action: keep)
            }
            if !isMoved {
                Button("Move to More", action: move)
            }
        }
    }
}
