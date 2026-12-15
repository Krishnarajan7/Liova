import Foundation

/// Liova's own little agent mascot for the Touch Bar: a round sprite with an antenna, drawn
/// as pixel art and tinted with the agent's colour. One character for every agent, acting
/// out what its agent is doing: typing at a terminal while a command runs, scribbling while
/// it edits, sweeping a magnifying glass while it reads, waving when it needs you.
///
/// Frames are plain strings (`#` body, `o` white, `+` grey, `.` clear) so they're easy to
/// review and unit-test; the app turns them into images.
public enum AgentMascot {
    public typealias Frame = [String]

    /// What the mascot acts out.
    public enum Pose: String, CaseIterable, Equatable, Sendable {
        case ready
        /// Ready for a while (`sleepsAfter`).
        case sleeping
        /// Working, no tool yet.
        case thinking
        case running
        case editing
        case reading
        case browsing
        case usingTool
        case subagent
        case needsYou
        case done
    }

    public enum Pixel: Equatable, Sendable {
        case clear
        /// The agent's colour.
        case body
        /// White: eyes, the antenna light and props.
        case light
        /// Grey: prop outlines.
        case dim
    }

    public static let width = 20
    public static let height = 11
    /// An idle agent dozes off after this long.
    public static let sleepsAfter: TimeInterval = 5 * 60

    /// The animation for a pose, and how long each frame stays.
    public struct Animation: Equatable, Sendable {
        public var frames: [Frame]
        public var frameDuration: TimeInterval
    }

    public static func pixel(_ character: Swift.Character) -> Pixel {
        switch character {
        case "#": .body
        case "o": .light
        case "+": .dim
        default: .clear
        }
    }

    /// The pose for a session's state and current tool summary (`Running npm test`).
    public static func pose(for status: TouchBarAgentPolicy.Status, detail: String?, idleFor: TimeInterval) -> Pose {
        switch status {
        case .ready: return idleFor >= sleepsAfter ? .sleeping : .ready
        case .needsYou: return .needsYou
        case .done: return .done
        case .working: break
        }
        guard let detail else { return .thinking }
        let verbs: [(String, Pose)] = [
            ("Running a subagent", .subagent), ("Running", .running),
            ("Editing", .editing), ("Deleting", .editing), ("Writing", .editing),
            ("Reading", .reading), ("Searching", .reading),
            ("Browsing", .browsing), ("Fetching", .browsing),
            ("Using", .usingTool),
        ]
        return verbs.first { detail.hasPrefix($0.0) }?.1 ?? .thinking
    }

    public static func animation(for pose: Pose, character who: Character = .sprite) -> Animation {
        switch pose {
        case .running, .editing, .reading, .browsing, .usingTool: toolAnimation(for: pose, who)
        case .ready, .sleeping, .thinking, .subagent, .needsYou, .done: moodAnimation(for: pose, who)
        }
    }

    /// Waiting, thinking, asking and celebrating.
    private static func moodAnimation(for pose: Pose, _ who: Character) -> Animation {
        switch pose {
        case .ready:
            // Off on little adventures: see AgentMascot+Idle.
            idleAnimation(who)
        case .sleeping:
            // Eyes shut, a "z" drifting up and away.
            Animation(
                frames: [(4, 13), (2, 15), (0, 17)].map { body(who, blink: true).with(zee, at: $0) },
                frameDuration: 0.8
            )
        case .thinking:
            // Thought dots, one by one.
            Animation(
                frames: ["", "o", "o.o", "o.o.o"].map { body(who, eyes: 1).with([$0], at: (5, 13)) },
                frameDuration: 0.4
            )
        case .subagent:
            Animation(
                frames: [
                    body(who, eyes: 1).with(buddy, at: (5, 13)),
                    body(who, eyes: 1).with(buddy, at: (4, 13)),
                ],
                frameDuration: 0.3
            )
        case .needsYou:
            Animation(
                frames: [
                    body(who).raisedArm(tilt: false).with(bang, at: (1, 15)),
                    body(who).raisedArm(tilt: true),
                ],
                frameDuration: 0.4
            )
        case .done:
            Animation(
                frames: [
                    body(who, blink: true).armsUp().with(["o"], at: (2, 14)).with(["o"], at: (6, 17)),
                    body(who, blink: true).armsUp().hop().with(["+o+"], at: (3, 15)).with(["o"], at: (0, 18)),
                ],
                frameDuration: 0.3
            )
        default:
            toolAnimation(for: pose, who)
        }
    }

    /// At work with a prop that says what it's doing.
    private static func toolAnimation(for pose: Pose, _ who: Character) -> Animation {
        switch pose {
        case .running:
            Animation(
                frames: [
                    body(who, eyes: 1).arm(at: 7).with(terminal(cursor: true), at: (3, 12)),
                    body(who, eyes: 1).arm(at: 8).with(terminal(cursor: false), at: (3, 12)),
                ],
                frameDuration: 0.3
            )
        case .editing:
            Animation(
                frames: [
                    body(who, eyes: 1).arm(at: 6).with(pencil, at: (1, 12)),
                    body(who, eyes: 1).arm(at: 7).with(pencil, at: (2, 12)).with(["++.++"], at: (9, 13)),
                ],
                frameDuration: 0.3
            )
        case .reading:
            Animation(
                frames: [
                    body(who, eyes: 1).arm(at: 6).with(magnifier, at: (3, 12)),
                    body(who, eyes: 1).arm(at: 6).with(magnifier, at: (2, 14)),
                ],
                frameDuration: 0.4
            )
        case .browsing:
            Animation(
                frames: [
                    body(who, eyes: 1).with(globe(turn: 0), at: (2, 13)),
                    body(who, eyes: 1).with(globe(turn: 1), at: (2, 13)),
                ],
                frameDuration: 0.35
            )
        case .usingTool:
            Animation(
                frames: [
                    body(who, eyes: 1).arm(at: 6).with(wrench, at: (2, 12)),
                    body(who, eyes: 1).arm(at: 5).with(wrench, at: (1, 12)),
                ],
                frameDuration: 0.3
            )
        default:
            moodAnimation(for: pose, who)
        }
    }

    // MARK: - The sprite

    /// The body, facing front. `eyes` looks left (-1) or right (1); `blink` closes them to a
    /// thin line.
    public static func body(_ character: Character = .sprite, eyes: Int = 0, blink: Bool = false) -> Frame {
        var frame = character.grid.map { $0 + String(repeating: ".", count: width - $0.count) }
        for column in [3 + eyes, 8 + eyes] {
            if !blink {
                frame = frame.with(["o"], at: (5, column))
            }
            frame = frame.with(["o"], at: (6, column))
        }
        return frame
    }
}

// MARK: - Props

extension AgentMascot {
    static let zee: Frame = [
        "ooo",
        ".o.",
        "ooo",
    ]

    static func terminal(cursor: Bool) -> Frame {
        [
            "++++++++",
            "+......+",
            "+.o....+",
            "+..o...+",
            cursor ? "+.o..oo+" : "+.o....+",
            "++++++++",
        ]
    }

    static let pencil: Frame = [
        "......oo",
        ".....oo.",
        "....oo..",
        "...oo...",
        "..oo....",
        ".+......",
    ]

    static let magnifier: Frame = [
        ".oooo.",
        "o....o",
        "o....o",
        ".oooo.",
        ".....o",
        "......o",
    ]

    static func globe(turn: Int) -> Frame {
        turn == 0 ? [
            "..ooo..",
            ".o.o.o.",
            "ooooooo",
            "o..o..o",
            "ooooooo",
            ".o.o.o.",
            "..ooo..",
        ] : [
            "..ooo..",
            ".oo..o.",
            "ooooooo",
            "o.o..oo",
            "ooooooo",
            ".oo..o.",
            "..ooo..",
        ]
    }

    static let wrench: Frame = [
        ".o.o..",
        ".ooo..",
        "..o...",
        "...o..",
        "....o.",
        ".....o",
    ]

    static let buddy: Frame = [
        "..####",
        ".#o##o#",
        ".######",
        "..#..#.",
    ]

    static let bang: Frame = [
        "o",
        "o",
        "o",
        ".",
        "o",
    ]
}

// MARK: - Frame editing

extension AgentMascot.Frame {
    /// Draws `overlay` with its top-left at (row, column); its `.` pixels are see-through.
    func with(_ overlay: AgentMascot.Frame, at origin: (row: Int, column: Int)) -> AgentMascot.Frame {
        var rows = map { [Character]($0) }
        for (rowOffset, line) in overlay.enumerated() {
            for (columnOffset, character) in line.enumerated() where character != "." {
                let (row, column) = (origin.row + rowOffset, origin.column + columnOffset)
                guard rows.indices.contains(row), rows[row].indices.contains(column) else { continue }
                rows[row][column] = character
            }
        }
        return rows.map { String($0) }
    }

    /// The whole sprite one pixel up, feet tucked in.
    func hop() -> AgentMascot.Frame {
        var rows = Array(dropFirst()) + [String(repeating: ".", count: first?.count ?? AgentMascot.width)]
        rows[8] = rows[8].replacingOccurrences(of: "##....##", with: "........")
        return rows
    }

    /// A short arm on the right side, at `row`, reaching for a prop.
    func arm(at row: Int) -> AgentMascot.Frame {
        with(["#"], at: (row, 11))
    }

    /// The right arm up, waving.
    func raisedArm(tilt: Bool) -> AgentMascot.Frame {
        tilt ? with(["..#", ".#.", "#.."], at: (2, 11)) : with(["#", "#", "#"], at: (2, 12)).with(["#"], at: (5, 11))
    }

    /// Both arms up, cheering.
    func armsUp() -> AgentMascot.Frame {
        with(["#", "#", "#"], at: (2, 0)).with(["#", "#", "#"], at: (2, 11))
    }
}
