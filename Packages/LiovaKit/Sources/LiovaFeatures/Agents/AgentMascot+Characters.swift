import Foundation

/// One character per agent, so you can tell at a glance who's on the Touch Bar. All share
/// the same eyes (rows 5 and 6, columns 3 and 8) and feet (row 9), so every pose and idle
/// scene works for each of them; only the silhouette and the agent's colour differ.
/// Original designs, none of them an agent's logo.
public extension AgentMascot {
    enum Character: String, CaseIterable, Equatable, Sendable {
        /// Round, one antenna. Claude Code, and any agent without its own.
        case sprite
        /// Boxy robot with bolts on its sides. Codex.
        case boxbot
        /// Round, two antennas. Gemini CLI.
        case twin
        /// Pointed ears and whiskers. Cursor.
        case cat

        public static func forAgent(_ agent: String) -> Character {
            switch agent {
            case "codex": .boxbot
            case "gemini-cli": .twin
            case "cursor": .cat
            default: .sprite
            }
        }

        /// 12 columns by 11 rows; `body` adds the eyes and pads it to the pose width.
        var grid: Frame {
            switch self {
            case .sprite: [
                    "............",
                    ".....o......",
                    ".....#......",
                    "..########..",
                    ".##########.",
                    ".##########.",
                    ".##########.",
                    ".##########.",
                    "..########..",
                    "..##....##..",
                    "............",
                ]
            case .boxbot: [
                    "............",
                    "....oooo....",
                    ".##########.",
                    ".##########.",
                    "o##########o",
                    ".##########.",
                    ".##########.",
                    ".##++++++##.",
                    ".##########.",
                    "..##....##..",
                    "............",
                ]
            case .twin: [
                    "..o......o..",
                    "...#....#...",
                    "....####....",
                    "..########..",
                    ".##########.",
                    ".##########.",
                    ".##########.",
                    ".##########.",
                    "..########..",
                    "..##....##..",
                    "............",
                ]
            case .cat: [
                    "............",
                    ".#........#.",
                    ".##......##.",
                    ".###....###.",
                    ".##########.",
                    ".##########.",
                    "o##########o",
                    ".##########.",
                    "..########..",
                    "..##....##..",
                    "............",
                ]
            }
        }
    }
}
