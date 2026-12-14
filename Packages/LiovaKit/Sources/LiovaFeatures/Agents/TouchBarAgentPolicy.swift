import Foundation
import LiovaPluginKit
import LiovaProviders

/// What Agent Island shows on the Touch Bar. Pure, so it's unit-tested; the AppKit side only
/// draws the model it gets.
///
/// The Touch Bar reads the same state as the notch (`AgentIslandFeature`'s sessions, prompts
/// and usage): no second set of hooks. With no live session and no prompt the model is
/// `.hidden`, and the Touch Bar is left exactly as macOS has it.
public enum TouchBarAgentPolicy {
    /// What the agent is doing, from the person's side.
    public enum Status: Equatable, Sendable {
        /// Waiting for the next prompt.
        case ready
        case working
        /// A permission request is waiting for an answer.
        case needsYou
        /// Just finished a turn; reads as `.ready` after `AgentIslandPolicy.finishedDuration`.
        case done
    }

    /// The Control Strip item and the start of the expanded bar.
    public struct StatusItem: Equatable, Sendable {
        public var status: Status
        public var agent: String
        public var sessionID: String
        /// `Claude Code · Liova`
        public var title: String
        /// The state in a word, bold on the bar: `Ready`, `Working`, `Needs you`, `Done!`
        public var headline: String
        /// `Running npm test`, `Waiting for your prompt`, `Finished in 4s`...
        public var detail: String
        /// While working: when the turn started, so the bar can count up (`· 2m 10s`).
        public var workingSince: Date?
        public var symbol: String
        public var tint: ActivityTint
        /// What the mascot acts out, and who it is.
        public var pose: AgentMascot.Pose
        public var character: AgentMascot.Character
        /// Other live sessions besides this one, shown as `+2`.
        public var otherSessions: Int
    }

    /// Allow and Deny for the oldest waiting permission request.
    public struct Approval: Equatable, Sendable {
        public var promptID: UUID
        public var agent: String
        public var sessionID: String
        /// `Claude Code wants to use Bash`
        public var title: String
        /// The first line of what it wants to do: `rm -rf node_modules`
        public var summary: String
    }

    public struct Model: Equatable, Sendable {
        public var status: StatusItem
        public var approval: Approval?
        /// The shown agent's usage, most pressing first. Empty when it reports none.
        public var usage: [AgentUsagePolicy.Part]

        public init(status: StatusItem, approval: Approval? = nil, usage: [AgentUsagePolicy.Part] = []) {
            self.status = status
            self.approval = approval
            self.usage = usage
        }
    }

    /// The Touch Bar has room for a short line; longer text is cut with an ellipsis.
    public static let maxTitleLength = 32
    public static let maxDetailLength = 40

    /// The model for this moment, or nil when nothing should be on the Touch Bar.
    ///
    /// Picks one session to show: the one with the oldest waiting prompt, else the most
    /// recent working one, else one that just finished, else the most recent idle one.
    /// Sessions with no event for `AgentIslandPolicy.staleAfter` are left out, as in the notch.
    public static func model(
        sessions: [AgentSession],
        prompts: [AgentPermissionPrompt],
        usage: [String: AgentUsage],
        now: Date,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> Model? {
        let live = sessions.filter { now.timeIntervalSince($0.updatedAt) < AgentIslandPolicy.staleAfter }
        let liveKeys = Set(live.map(\.id))
        let promptKeys = Set(prompts.map(\.sessionKey))
        let otherCount = { (key: String) in liveKeys.union(promptKeys).subtracting([key]).count }

        var status: StatusItem
        var approval: Approval?
        if let prompt = prompts.first {
            let session = live.first { $0.id == prompt.sessionKey }
            status = item(
                .needsYou, agent: prompt.agent, sessionID: prompt.sessionID,
                project: prompt.project ?? session?.project, detail: "Asking for permission"
            )
            status.otherSessions = otherCount(prompt.sessionKey)
            approval = Approval(
                promptID: prompt.id, agent: prompt.agent, sessionID: prompt.sessionID,
                title: cut(
                    "\(AgentIslandPolicy.displayName(forAgent: prompt.agent)) wants to use \(prompt.tool)",
                    to: maxTitleLength
                ),
                summary: cut(plain(firstLine(of: prompt.summary)), to: maxDetailLength)
            )
        } else if let session = pick(from: live, now: now) {
            let current = displayedStatus(of: session, now: now)
            let detail = switch current {
            case .working: session.toolRunning ? session.detail.map(plain) ?? "Thinking" : "Thinking"
            case .done: finishedText(session)
            case .ready, .needsYou: "Waiting for your prompt"
            }
            status = item(
                current, agent: session.agent, sessionID: session.sessionID,
                project: session.project, detail: detail
            )
            status.otherSessions = otherCount(session.id)
            if current == .working {
                status.workingSince = session.turnStartedAt
            }
            status.pose = AgentMascot.pose(
                for: current, detail: session.toolRunning ? session.detail.map(plain) : nil,
                idleFor: now.timeIntervalSince(session.updatedAt)
            )
        } else {
            return nil
        }
        let parts = usage[status.agent].map {
            AgentUsagePolicy.parts(for: $0, now: now, timeZone: timeZone, locale: locale)
        } ?? []
        return Model(status: status, approval: approval, usage: parts)
    }

    /// When the model changes with no new event (a "done" turning into "ready", a session
    /// going stale), so the Touch Bar can be refreshed once then instead of on a timer.
    public static func nextChange(sessions: [AgentSession], now: Date) -> Date? {
        sessions.compactMap { session -> Date? in
            let stale = session.updatedAt + AgentIslandPolicy.staleAfter
            guard stale > now else { return nil }
            if session.state == .finished {
                let ready = session.updatedAt + AgentIslandPolicy.finishedDuration
                if ready > now {
                    return ready
                }
            }
            // An idle agent's mascot dozes off.
            if session.state != .working {
                let asleep = session.updatedAt + AgentMascot.sleepsAfter
                if asleep > now {
                    return asleep
                }
            }
            return stale
        }.min()
    }

    // MARK: - Internals

    static func displayedStatus(of session: AgentSession, now: Date) -> Status {
        switch session.state {
        case .working: .working
        case .waitingForUser: .ready
        case .finished:
            now.timeIntervalSince(session.updatedAt) < AgentIslandPolicy.finishedDuration && didWork(session)
                ? .done : .ready
        }
    }

    private static func pick(from sessions: [AgentSession], now: Date) -> AgentSession? {
        let rank: (Status) -> Int = { status in
            switch status {
            case .needsYou: 0
            case .working: 1
            case .done: 2
            case .ready: 3
            }
        }
        // Most urgent first; among equals the most recent, then a stable order by key.
        return sessions.min { lhs, rhs in
            let left = rank(displayedStatus(of: lhs, now: now))
            let right = rank(displayedStatus(of: rhs, now: now))
            if left != right {
                return left < right
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id < rhs.id
        }
    }

    private static func item(
        _ status: Status, agent: String, sessionID: String, project: String?, detail: String
    ) -> StatusItem {
        let name = AgentIslandPolicy.displayName(forAgent: agent)
        let headline = switch status {
        case .ready: "Ready"
        case .working: "Working"
        case .needsYou: "Needs you"
        case .done: "Done!"
        }
        let (symbol, tint): (String, ActivityTint) = switch status {
        case .working: ("sparkle", AgentIslandPolicy.tint(forAgent: agent))
        case .needsYou: ("hand.raised.fill", .orange)
        case .done: ("checkmark.circle.fill", .green)
        case .ready: ("ellipsis.bubble.fill", .gray)
        }
        return StatusItem(
            status: status, agent: agent, sessionID: sessionID,
            title: cut(project.map { "\(name) · \($0)" } ?? name, to: maxTitleLength),
            headline: headline, detail: cut(detail, to: maxDetailLength), workingSince: nil,
            symbol: symbol, tint: tint, pose: AgentMascot.pose(for: status, detail: nil, idleFor: 0),
            character: .forAgent(agent), otherSessions: 0
        )
    }

    /// The notch draws `code` in tool summaries; the Touch Bar shows plain text.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "`", with: "")
    }

    /// A turn that ran a tool or took a while. Anything else (a quick answer, or a turn
    /// Liova only saw the end of) goes straight back to "Ready" instead of "Done!".
    static let workingTurn: TimeInterval = 10

    static func didWork(_ session: AgentSession) -> Bool {
        guard let start = session.turnStartedAt, let end = session.finishedAt else { return false }
        return session.toolsThisTurn > 0 || end.timeIntervalSince(start) >= workingTurn
    }

    static func finishedText(_ session: AgentSession) -> String {
        guard let start = session.turnStartedAt, let end = session.finishedAt, end >= start else {
            return "Finished"
        }
        return "Finished in \(duration(end.timeIntervalSince(start)))"
    }

    /// `4s`, `2m 10s`, `1h 05m`: short enough for the Touch Bar.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let (hours, minutes, secs) = (total / 3600, total / 60 % 60, total % 60)
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        return minutes > 0 ? "\(minutes)m \(secs)s" : "\(secs)s"
    }

    private static func firstLine(of text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? text
    }

    static func cut(_ text: String, to length: Int) -> String {
        text.count <= length ? text : String(text.prefix(length - 1)) + "…"
    }
}

// MARK: - Stats page

public extension TouchBarAgentPolicy {
    /// A labelled bar: `5 HOURS ↻2h36m ▮▮▯▯ 23%`.
    /// How full a meter is: green, yellow, red.
    enum MeterLevel: Equatable, Sendable {
        case normal, warning, critical
    }

    struct Meter: Equatable, Sendable {
        public var label: String
        /// When the limit starts over, relative: `2h36m`. Nil when unknown or for context.
        public var resetsIn: String?
        /// 0 to 1, for the bar.
        public var fraction: Double
        public var value: String
        public var level: MeterLevel
    }

    /// A plain number: `TOKENS TODAY 11.6M`.
    struct Counter: Equatable, Sendable {
        public var label: String
        public var value: String
    }

    struct Stats: Equatable, Sendable {
        public var meters: [Meter]
        public var counters: [Counter]

        public var isEmpty: Bool {
            meters.isEmpty && counters.isEmpty
        }
    }

    /// A bar turns yellow from this share, red from the next.
    static let warningFraction = 0.6
    static let criticalFraction = AgentUsagePolicy.warningPercentage / 100

    /// The Stats page from the agent's usage and today's totals across its sessions.
    static func stats(usage: AgentUsage?, today: AgentDailyTotals?, now: Date) -> Stats {
        var meters: [Meter] = []
        if let window = usage?.fiveHour {
            meters.append(meter("5H", window: window, now: now))
        }
        if let window = usage?.sevenDay {
            meters.append(meter("WEEK", window: window, now: now))
        }
        if let context = usage?.contextUsedPercentage {
            meters.append(meter("CTX", percentage: context, resetsIn: nil))
        }
        var counters: [Counter] = []
        if let today, today.sessions > 0 {
            counters.append(Counter(label: "TOKENS", value: compact(today.tokens)))
            counters.append(Counter(label: "PROMPTS", value: "\(today.prompts)"))
            counters.append(Counter(label: "SESSIONS", value: "\(today.sessions)"))
        }
        return Stats(meters: meters, counters: counters)
    }

    private static func meter(_ label: String, window: AgentUsage.Window, now: Date) -> Meter {
        let resetsIn = window.resetsAt.flatMap { resetsAt -> String? in
            let left = resetsAt - now.timeIntervalSince1970
            return left > 0 ? countdown(left) : nil
        }
        return meter(label, percentage: window.usedPercentage, resetsIn: resetsIn)
    }

    private static func meter(_ label: String, percentage: Double, resetsIn: String?) -> Meter {
        let fraction = min(max(percentage / 100, 0), 1)
        let level: MeterLevel = fraction >= criticalFraction ? .critical
            : fraction >= warningFraction ? .warning : .normal
        return Meter(
            label: label, resetsIn: resetsIn, fraction: fraction,
            value: AgentUsagePolicy.percent(percentage), level: level
        )
    }

    /// `2h36m`, `3d15h`, `12m`.
    static func countdown(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let (days, hours, mins) = (minutes / 1440, minutes / 60 % 24, minutes % 60)
        if days > 0 {
            return "\(days)d\(hours)h"
        }
        return hours > 0 ? "\(hours)h\(mins)m" : "\(max(mins, 1))m"
    }

    /// `950`, `12.4k`, `11.6M`.
    static func compact(_ value: Int) -> String {
        switch value {
        case ..<1000: "\(value)"
        case ..<1_000_000: String(format: "%.1fk", Double(value) / 1000)
        default: String(format: "%.1fM", Double(value) / 1_000_000)
        }
    }
}
