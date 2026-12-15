import Foundation

/// What the mascot gets up to while its agent waits for a prompt: it looks around, goes for
/// a walk, chases a butterfly, runs, hops and naps, on a wider stage than the working poses.
///
/// The scenes play in a fixed order and loop, so the animation is the same every time and
/// can be tested. After `sleepsAfter` the agent counts as asleep and this stops.
extension AgentMascot {
    /// The idle stage, twice as wide as the working poses.
    public static let stageWidth = 40
    /// Idle scenes move at four frames a second.
    static let idleFrameDuration: TimeInterval = 0.25

    /// Every scene, one after another.
    static func idleAnimation(_ who: Character = .sprite) -> Animation {
        Animation(
            frames: lookAround(who) + walk(who) + lookAround(who) + butterfly(who) + run(who) + lookAround(who) +
                jumps(who) + nap(who),
            frameDuration: idleFrameDuration
        )
    }

    // MARK: - Scenes

    static func lookAround(_ who: Character = .sprite, at x: Int = 2) -> [Frame] {
        [0, 0, 0, -1, -1, 0, 1, 1, 0, 0].map { stage(sprite(who, eyes: $0), at: x) }
            + [stage(sprite(who, blink: true), at: x), stage(sprite(who), at: x)]
    }

    /// A stroll to the right and back.
    static func walk(_ who: Character = .sprite) -> [Frame] {
        let out = (2 ... 26).map { x in stage(sprite(who, eyes: 1, step: x.isMultiple(of: 2)), at: x) }
        let back = (2 ... 26).reversed().map { x in stage(sprite(who, eyes: -1, step: x.isMultiple(of: 2)), at: x) }
        return out + [stage(sprite(who, eyes: 1), at: 26), stage(sprite(who, blink: true), at: 26)] + back
    }

    /// A dash to the right, kicking up dust, then a stroll back.
    static func run(_ who: Character = .sprite) -> [Frame] {
        let dash = stride(from: 2, through: 26, by: 2).map { x in
            stage(sprite(who, eyes: 1, step: (x / 2).isMultiple(of: 2)), at: x).with(["+.+"], at: (9, max(x - 4, 0)))
        }
        let back = stride(from: 26, through: 2, by: -1).map { x in
            stage(sprite(who, eyes: -1, step: x.isMultiple(of: 2)), at: x)
        }
        return dash + [stage(sprite(who, eyes: 1), at: 26), stage(sprite(who, blink: true), at: 26)] + back
    }

    /// A butterfly flutters in; the mascot watches it, walks over, jumps, catches it, and
    /// lets it go again.
    static func butterfly(_ who: Character = .sprite) -> [Frame] {
        // In from the right, bobbing, until it hovers just ahead of the mascot.
        let path: [(row: Int, column: Int)] = [
            (1, 37), (2, 35), (1, 33), (0, 31), (1, 29), (2, 27), (1, 25), (0, 23), (1, 21), (2, 20),
        ]
        var frames = path.enumerated().map { index, spot in
            stage(sprite(who, eyes: 1), at: 2).with(wings(open: index.isMultiple(of: 2)), at: spot)
        }
        // Walks over while it hovers.
        for (index, x) in (3 ... 8).enumerated() {
            let spot = (row: index.isMultiple(of: 2) ? 1 : 2, column: 20)
            frames.append(stage(sprite(who, eyes: 1, step: x.isMultiple(of: 2)), at: x).with(
                wings(open: index.isMultiple(of: 2)),
                at: spot
            ))
        }
        // Jumps and catches it: the butterfly's gone, the mascot beams.
        frames.append(stage(sprite(who, eyes: 1), at: 9, lifted: true).with(wings(open: true), at: (0, 20)))
        frames += Array(repeating: stage(sprite(who, blink: true), at: 9, lifted: true), count: 2)
        frames += Array(repeating: stage(sprite(who, blink: true), at: 9), count: 4)
        // Lets it go: off it flies, up and away to the right.
        let away: [(row: Int, column: Int)] = [(2, 22), (1, 25), (0, 28), (1, 31), (0, 34), (-1, 37)]
        frames += away.enumerated().map { index, spot in
            stage(sprite(who, eyes: 1), at: 9).with(wings(open: index.isMultiple(of: 2)), at: spot)
        }
        // And strolls home.
        frames += (2 ... 9).reversed().map { x in stage(sprite(who, eyes: -1, step: x.isMultiple(of: 2)), at: x) }
        return frames
    }

    /// Two happy hops.
    static func jumps(_ who: Character = .sprite, at x: Int = 2) -> [Frame] {
        let hop = [
            stage(sprite(who), at: x),
            stage(sprite(who), at: x, lifted: true),
            stage(sprite(who, blink: true), at: x, lifted: true),
        ]
        return hop + hop + [stage(sprite(who), at: x)]
    }

    /// A short snooze: eyes shut, a "z" floating up, then a blink awake.
    static func nap(_ who: Character = .sprite, at x: Int = 2) -> [Frame] {
        let spots: [(row: Int, column: Int)] = [(5, 13), (4, 14), (3, 15), (2, 16), (1, 17), (0, 18)]
        let snooze = (spots + spots).map { stage(sprite(who, blink: true), at: x).with(zee, at: $0) }
        return snooze + [stage(sprite(who, blink: true), at: x), stage(sprite(who), at: x)]
    }

    // MARK: - Pieces

    /// The 12-column sprite on its own. `step` brings the feet together mid-stride.
    static func sprite(_ who: Character = .sprite, eyes: Int = 0, blink: Bool = false, step: Bool = false) -> Frame {
        var rows = body(who, eyes: eyes, blink: blink).map { String($0.prefix(12)) }
        if step {
            rows[9] = "...##..##..."
        }
        return rows
    }

    /// The sprite on an empty stage, `x` columns in; `lifted` puts it one row up, mid-jump.
    static func stage(_ sprite: Frame, at x: Int, lifted: Bool = false) -> Frame {
        let empty = Array(repeating: String(repeating: ".", count: stageWidth), count: height)
        return empty.with(sprite, at: (lifted ? -1 : 0, x))
    }

    static func wings(open: Bool) -> Frame {
        open ? ["o.o", ".o."] : [".o.", ".o."]
    }
}
