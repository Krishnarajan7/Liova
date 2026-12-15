import Foundation
import LiovaPluginKit

/// Maps agent sessions and permission prompts to activities. Pure, so it's unit-tested.
///
/// Priorities: a permission prompt is `.high` (it blocks the agent until you answer), a
/// working session is `.normal`, an idle session is `.low` (below music). A finished turn
/// flashes briefly at `.high`, then leaves.
public enum AgentIslandPolicy {
    /// Reserved (`system.`) so plugins can't spoof or dismiss agent prompts.
    public static let source = "system.agents"
    static let sessionPrefix = "agent.session."
    static let promptPrefix = "agent.prompt."

    /// Sessions with no event for this long are considered gone (e.g. the terminal was closed).
    public static let staleAfter: TimeInterval = 15 * 60
    /// How long "finished" stays in the notch.
    public static let finishedDuration: TimeInterval = 6

    public static func displayName(forAgent agent: String) -> String {
        switch agent {
        case "claude-code": "Claude Code"
        case "codex": "Codex"
        case "cursor": "Cursor"
        case "gemini-cli": "Gemini CLI"
        default: agent
        }
    }

    public static func tint(forAgent agent: String) -> ActivityTint {
        switch agent {
        case "claude-code": .orange
        case "codex": .gray
        case "cursor": .blue
        case "gemini-cli": .purple
        default: .accent
        }
    }

    // MARK: - Identity

    public static func sessionActivityID(agent: String, sessionID: String) -> ActivityID {
        ActivityID(sessionPrefix + sanitize("\(agent).\(sessionID)"))
    }

    public static func promptActivityID(_ promptID: UUID) -> ActivityID {
        ActivityID(promptPrefix + promptID.uuidString.lowercased())
    }

    public static func isPrompt(_ id: ActivityID) -> Bool {
        id.rawValue.hasPrefix(promptPrefix)
    }

    public static func promptID(from id: ActivityID) -> UUID? {
        guard isPrompt(id) else { return nil }
        return UUID(uuidString: String(id.rawValue.dropFirst(promptPrefix.count)))
    }

    /// Keeps activity IDs inside the allowed character set and length.
    static func sanitize(_ raw: String) -> String {
        let allowed = raw.unicodeScalars.map { scalar -> Character in
            LiovaValidation.isIdentifierCharacter(scalar) ? Character(scalar) : "-"
        }
        let maxLength = LiovaValidation.maxIDLength - max(sessionPrefix.count, promptPrefix.count)
        return String(String(allowed).prefix(maxLength))
    }

    // MARK: - Activities

    /// Where a working or waiting agent ranks when the user puts music first: just below
    /// music (`.low`), so the song stays in front and the agent is a row beneath it.
    public static let behindMusic = ActivityPriority(rawValue: ActivityPriority.low.rawValue - 10)

    /// `overMusic` false puts working and waiting sessions behind music. Finished stays
    /// urgent either way, as do permission prompts (`promptActivity`).
    public static func sessionActivity(for session: AgentSession, now: Date, overMusic: Bool = true) -> Activity? {
        let name = displayName(forAgent: session.agent)
        let title = session.project.map { "\(name) · \($0)" } ?? name
        let id = sessionActivityID(agent: session.agent, sessionID: session.sessionID)
        switch session.state {
        case .working:
            return Activity(
                id: id, source: source, priority: overMusic ? .normal : behindMusic, title: title,
                subtitle: session.detail ?? "Working…", symbol: "sparkle",
                tint: tint(forAgent: session.agent), expiresAt: now + staleAfter
            )
        case .waitingForUser:
            return Activity(
                id: id, source: source, priority: overMusic ? .low : behindMusic, title: title,
                subtitle: "Waiting for you", symbol: "ellipsis.bubble.fill",
                tint: tint(forAgent: session.agent), expiresAt: now + staleAfter
            )
        case .finished:
            return Activity(
                id: id, source: source, priority: .high, title: title,
                subtitle: "Finished", symbol: "checkmark.circle.fill",
                tint: .green, expiresAt: now + finishedDuration
            )
        }
    }

    public static func promptActivity(for prompt: AgentPermissionPrompt) -> Activity {
        let name = displayName(forAgent: prompt.agent)
        let firstLine = prompt.summary.split(separator: "\n", omittingEmptySubsequences: true).first
            .map(String.init) ?? prompt.summary
        return Activity(
            id: promptActivityID(prompt.id),
            source: source,
            priority: .high,
            title: "\(name) wants to use \(prompt.tool)",
            subtitle: String(firstLine.prefix(LiovaValidation.maxSubtitleLength)),
            symbol: "hand.raised.fill",
            tint: .orange,
            expiresAt: prompt.deadline
        )
    }
}

/// One coding-agent session, as Liova sees it.
public struct AgentSession: Identifiable, Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case working
        case waitingForUser
        case finished
    }

    public var id: String {
        "\(agent).\(sessionID)"
    }

    public var agent: String
    public var sessionID: String
    public var project: String?
    public var state: State
    public var detail: String?
    public var updatedAt: Date
    /// When the current (or last) turn started, for "Working · 2m 10s" and "Finished in 4s".
    public var turnStartedAt: Date?
    /// When the last turn finished.
    public var finishedAt: Date?
    /// Whether the tool in `detail` is still running. The notch keeps showing the last tool
    /// until the next one; the Touch Bar's mascot goes back to thinking once it's done.
    public var toolRunning = false
    /// Tools run in the current (or last) turn: a turn that ran none and was over in a
    /// moment didn't really do anything, so the Touch Bar doesn't cheer "Done!" for it.
    public var toolsThisTurn = 0
}

/// A permission request waiting for the user's answer.
public struct AgentPermissionPrompt: Identifiable, Equatable, Sendable {
    /// The same key its session is kept under.
    var sessionKey: String {
        "\(agent).\(sessionID)"
    }

    public let id: UUID
    public var agent: String
    public var sessionID: String
    public var project: String?
    public var tool: String
    public var summary: String
    public var deadline: Date
}

/// How an agent's usage reads on its card. Pure, so it's unit-tested.
public enum AgentUsagePolicy {
    /// From this share of a limit on, the number is drawn as a warning.
    public static let warningPercentage: Double = 80

    public struct Part: Equatable, Sendable {
        public let text: String
        public let isWarning: Bool
    }

    /// The parts to show, most pressing first: `5h 23% · resets 4:30 PM`, `7d 41%`,
    /// `Context 42%`, `$1.20`.
    public static func parts(
        for usage: AgentUsage, now: Date, timeZone: TimeZone = .current, locale: Locale = .current
    ) -> [Part] {
        var parts: [Part] = []
        if let window = usage.fiveHour {
            var text = "5h \(percent(window.usedPercentage))"
            if let resetsAt = window.resetsAt, resetsAt > now.timeIntervalSince1970 {
                let time = Date(timeIntervalSince1970: resetsAt).formatted(
                    Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone)
                )
                text += ", resets \(time)"
            }
            parts.append(Part(text: text, isWarning: window.usedPercentage >= warningPercentage))
        }
        if let window = usage.sevenDay {
            parts.append(Part(
                text: "7d \(percent(window.usedPercentage))",
                isWarning: window.usedPercentage >= warningPercentage
            ))
        }
        if let context = usage.contextUsedPercentage {
            parts.append(Part(text: "Context \(percent(context))", isWarning: context >= warningPercentage))
        }
        if let cost = usage.costUSD, cost >= 0.01 {
            parts.append(Part(text: String(format: "$%.2f", cost), isWarning: false))
        }
        return parts
    }

    static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }
}
