import AppKit
import LiovaFeatures
import QuartzCore

/// Turns mascot frames into crisp images: two points per pixel, no smoothing.
@MainActor
enum TouchBarMascotImage {
    /// Points per mascot pixel. 11 pixels × 2 = 22 pt, inside the Touch Bar's 30 pt.
    static let scale: CGFloat = 2

    private static var cache: [String: NSImage] = [:]

    /// `columns` is the canvas: the full stage on the bar, the sprite alone in the Control Strip.
    static func image(_ frame: AgentMascot.Frame, color: NSColor, columns: Int = AgentMascot.stageWidth) -> NSImage {
        let key = frame.joined(separator: "/") + "|\(columns)|" + color.description
        if let cached = cache[key] {
            return cached
        }
        // Always the full stage, the sprite at its left, so the text beside it never moves.
        let size = NSSize(
            width: CGFloat(columns) * scale,
            height: CGFloat(AgentMascot.height) * scale
        )
        let image = NSImage(size: size, flipped: true) { _ in
            NSGraphicsContext.current?.imageInterpolation = .none
            for (row, line) in frame.enumerated() {
                for (column, character) in line.enumerated() {
                    switch AgentMascot.pixel(character) {
                    case .clear: continue
                    case .body: color.setFill()
                    case .light: NSColor.white.setFill()
                    case .dim: NSColor.white.withAlphaComponent(0.45).setFill()
                    }
                    NSRect(x: CGFloat(column) * scale, y: CGFloat(row) * scale, width: scale, height: scale).fill()
                }
            }
            return true
        }
        if cache.count > 400 {
            cache.removeAll()
        }
        cache[key] = image
        return image
    }
}

/// The Stats page: `5 HOURS ↻2h36m` over a bar and `3%`, then plain counters.
final class TouchBarStatsView: NSStackView {
    /// Leaves room for the mascot, the page buttons and the collapsed Control Strip.
    static let maxWidth: CGFloat = 360

    convenience init() {
        self.init(frame: .zero)
        orientation = .horizontal
        spacing = 10
        alignment = .centerY
        setHuggingPriority(.required, for: .horizontal)
    }

    private var shown: TouchBarAgentPolicy.Stats?
    /// What an empty page says: "No usage yet", or that the agent doesn't share it.
    var emptyMessage = "No usage yet"

    /// Rebuilds only when a number changed, so the page stays still between updates.
    func show(_ stats: TouchBarAgentPolicy.Stats) {
        guard stats != shown else { return }
        shown = stats
        arrangedSubviews.forEach { $0.removeFromSuperview() }
        if stats.isEmpty {
            addArrangedSubview(Self.caption(emptyMessage, size: 12))
            return
        }
        let meters = stats.meters.map { meter in
            let title = meter.resetsIn.map { "\(meter.label) ↻\($0)" } ?? meter.label
            let row = NSStackView(views: [MeterBar(meter: meter), Self.value(meter.value)])
            row.spacing = 4
            return Self.column(title, row)
        }
        let counters = stats.counters.map { Self.column($0.label, Self.value($0.value)) }
        // Whatever fits, in order: the meters, then the counters. Nothing is ever cut in half.
        var used: CGFloat = 0
        for column in meters + counters {
            let needed = column.fittingSize.width + (arrangedSubviews.isEmpty ? 0 : spacing)
            guard used + needed <= Self.maxWidth else { break }
            used += needed
            addArrangedSubview(column)
        }
    }

    private static func column(_ title: String, _ content: NSView) -> NSView {
        let stack = NSStackView(views: [caption(title, size: 9), content])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 1
        stack.layoutSubtreeIfNeeded()
        return stack
    }

    private static func caption(_ text: String, size: CGFloat) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: .medium)
        label.textColor = .secondaryLabelColor
        return label
    }

    private static func value(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        return label
    }
}

/// A thin bar that turns yellow, then red, as a limit fills up.
private final class MeterBar: NSView {
    private let meter: TouchBarAgentPolicy.Meter

    init(meter: TouchBarAgentPolicy.Meter) {
        self.meter = meter
        super.init(frame: NSRect(x: 0, y: 0, width: 32, height: 6))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 32).isActive = true
        heightAnchor.constraint(equalToConstant: 6).isActive = true
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func draw(_: NSRect) {
        NSColor.white.withAlphaComponent(0.2).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 2, yRadius: 2).fill()
        let color: NSColor = switch meter.level {
        case .normal: .systemGreen
        case .warning: .systemYellow
        case .critical: .systemRed
        }
        color.setFill()
        let filled = NSRect(x: 0, y: 0, width: max(bounds.width * meter.fraction, 2), height: bounds.height)
        NSBezierPath(roundedRect: filled, xRadius: 2, yRadius: 2).fill()
    }
}

extension NSButton {
    /// A borderless button that shows just its image: the mascot.
    static func touchBarPlain(target: AnyObject, action: Selector) -> NSButton {
        let button = NSButton(title: "", target: target, action: action)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        return button
    }
}

/// Each pose's animation per character, built once: the idle scenes alone are a couple of
/// hundred frames.
@MainActor
final class MascotAnimations {
    private var built: [String: AgentMascot.Animation] = [:]

    subscript(pose: AgentMascot.Pose, character: AgentMascot.Character) -> AgentMascot.Animation {
        let key = pose.rawValue + "." + character.rawValue
        if let animation = built[key] {
            return animation
        }
        let animation = AgentMascot.animation(for: pose, character: character)
        built[key] = animation
        return animation
    }
}

/// Holds the Status and Stats pages in one place and slides between them: Stats comes in
/// from the right, Status from the left. With Reduce Motion on, they crossfade instead.
final class TouchBarPagesView: NSView {
    /// Room for either page beside the mascot, the page buttons and the collapsed Control Strip.
    static let fullWidth: CGFloat = 360
    static let switchDuration: CFTimeInterval = 0.25

    private(set) lazy var width = widthAnchor.constraint(equalToConstant: Self.fullWidth)
    private let status: NSView
    private let stats: NSView
    private var showing = TouchBarAgents.Page.status

    init(status: NSView, stats: NSView) {
        self.status = status
        self.stats = stats
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
        for page in [status, stats] {
            page.translatesAutoresizingMaskIntoConstraints = false
            addSubview(page)
            NSLayoutConstraint.activate([
                page.leadingAnchor.constraint(equalTo: leadingAnchor),
                page.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
                page.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }
        NSLayoutConstraint.activate([width, heightAnchor.constraint(equalToConstant: 30)])
        stats.isHidden = true
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    func show(_ page: TouchBarAgents.Page, animated: Bool) {
        guard page != showing else { return }
        showing = page
        if animated, let layer {
            let transition = CATransition()
            transition.duration = Self.switchDuration
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                transition.type = .fade
            } else {
                transition.type = .push
                transition.subtype = page == .stats ? .fromRight : .fromLeft
            }
            layer.add(transition, forKey: "page")
        }
        status.isHidden = page != .status
        stats.isHidden = page != .stats
    }
}
