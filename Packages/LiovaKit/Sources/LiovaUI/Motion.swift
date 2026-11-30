import AppKit
import SwiftUI

/// The single source of truth for Liova's motion.
///
/// Every animation in the app uses one of these. Open and close are critically
/// damped (`dampingFraction: 1`), so the notch never overshoots. Hover is a
/// gentle, nearly damped spring: a calm acknowledgement, not a wobble.
///
/// Content follows the shape, never leads it: it leaves fast, before the shape
/// moves, and arrives only once the shape is close to its final size. That way
/// nothing is ever drawn outside the notch mid-animation.
///
/// With **Reduce Motion** on (System Settings → Accessibility → Display) nothing springs,
/// bounces or scales: every spring here becomes a short ease of the same length or less,
/// and things that grew or shrank into place only fade. The setting is read each time an
/// animation is asked for, so a change applies from the next movement.
public enum Motion {
    /// Whether the person asked macOS to reduce motion.
    public static var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// What stands in for every spring under Reduce Motion: brief, and it never overshoots.
    public static let reduced = Animation.easeInOut(duration: 0.2)

    /// A spring, or the short ease that replaces it under Reduce Motion. Use this instead of
    /// `Animation.spring` for any one-off spring outside this file.
    public static func spring(response: Double, dampingFraction: Double) -> Animation {
        spring(response: response, dampingFraction: dampingFraction, reduceMotion: reducesMotion)
    }

    static func spring(response: Double, dampingFraction: Double, reduceMotion: Bool) -> Animation {
        reduceMotion ? reduced : .spring(response: response, dampingFraction: dampingFraction)
    }

    /// A scale for `scaleEffect` or a `.scale` transition: `value` normally, and 1 (no
    /// change of size) under Reduce Motion, leaving only the fade that goes with it.
    public static func scale(_ value: CGFloat) -> CGFloat {
        scale(value, reduceMotion: reducesMotion)
    }

    static func scale(_ value: CGFloat, reduceMotion: Bool) -> CGFloat {
        reduceMotion ? 1 : value
    }

    public static var open: Animation {
        spring(response: 0.36, dampingFraction: 1.0)
    }

    /// Slightly quicker than open and just shy of critical damping: it settles cleanly without
    /// the slow tail a fully damped spring has at the end of a close.
    public static var close: Animation {
        spring(response: 0.36, dampingFraction: 0.92)
    }

    public static var hover: Animation {
        spring(response: 0.3, dampingFraction: 0.86)
    }

    /// The open notch growing or shrinking to fit new content (a page switch, lyrics
    /// appearing): settled, like open, so the edge never bounces past the content.
    public static var resize: Animation {
        spring(response: 0.38, dampingFraction: 1.0)
    }

    /// One activity handing the notch to another while it stays the same size: a quick
    /// cross-fade, no bounce.
    public static let swap = Animation.smooth(duration: 0.3)

    /// Items joining or leaving a list (timers, shelf files): lively but settled.
    public static var list: Animation {
        spring(response: 0.38, dampingFraction: 0.8)
    }

    /// How list items arrive and leave: they grow in from slightly small and fade, and
    /// shrink away when removed, so the rest of the list slides to make room. Under Reduce
    /// Motion they only fade.
    @MainActor public static var listItem: AnyTransition {
        .asymmetric(
            insertion: .scale(scale: scale(0.6)).combined(with: .opacity),
            removal: .scale(scale: scale(0.6)).combined(with: .opacity)
        )
    }

    /// Content leaving: quick, so it's gone before the shape changes much.
    public static let contentOut = Animation.easeOut(duration: 0.1)
    /// Expanded content arriving, once the opening shape has mostly grown: it starts with the
    /// shape about four fifths open and is fully there only as the shape comes to rest, so
    /// the controls never stand finished on a background that is still growing.
    public static var expandedContentIn: Animation {
        reducesMotion ? .easeOut(duration: 0.15).delay(0.12) : .easeOut(duration: 0.22).delay(0.18)
    }

    /// Compact content (the icons beside the camera) arriving only once a closing shape is
    /// about 95% of the way home, so they appear in a notch that has come to rest.
    public static var compactContentIn: Animation {
        reducesMotion ? .easeOut(duration: 0.15).delay(0.15) : .easeOut(duration: 0.18).delay(0.28)
    }

    /// The glass notch's black cover (the size of the closed notch, see `NotchSurface`)
    /// fading away once the glass has grown out from under it.
    public static let surfaceOpen = Animation.easeOut(duration: 0.25)
    /// And coming back while the glass shrinks toward it, so it's black when they meet.
    public static let surfaceClose = Animation.easeIn(duration: 0.18).delay(0.1)

    /// Runs `body` with animations disabled.
    ///
    /// Use for streaming values (scrubbers, volume, progress) so each update
    /// lands immediately instead of starting a new spring.
    @MainActor
    public static func withoutAnimation(_ body: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, body)
    }
}
