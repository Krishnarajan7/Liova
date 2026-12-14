import Foundation

/// Today's totals across an agent's sessions: `11.6M tokens · 4 prompts · 2 sessions`.
public struct AgentDailyTotals: Equatable, Sendable {
    public var tokens: Int
    public var prompts: Int
    public var sessions: Int

    public init(tokens: Int = 0, prompts: Int = 0, sessions: Int = 0) {
        self.tokens = tokens
        self.prompts = prompts
        self.sessions = sessions
    }
}

/// Adds up today's tokens, prompts and sessions from Claude Code's transcripts
/// (`~/.claude/projects/*/*.jsonl`).
///
/// **Numbers only.** Each line is decoded into a type that has no field for text: the
/// message's token counts, its ID, the session ID, the time, and whether a user line is a
/// typed prompt (its content is a string) or a tool result (a list). Prompt text, replies,
/// tool input and output are never decoded into anything kept, logged or sent.
///
/// Runs only when asked (the Touch Bar's Stats page opening), off the main actor, and reads
/// only files changed today.
public enum ClaudeCodeDailyTotals {
    public static var defaultRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/projects", directoryHint: .isDirectory)
    }

    /// Transcripts bigger than this are skipped rather than read into memory.
    public static let maxFileSize = 256 * 1024 * 1024

    public static func today(
        root: URL = defaultRoot,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async -> AgentDailyTotals {
        await Task.detached(priority: .utility) {
            compute(root: root, now: now, calendar: calendar)
        }.value
    }

    static func compute(root: URL, now: Date, calendar: Calendar) -> AgentDailyTotals {
        let startOfDay = calendar.startOfDay(for: now)
        var tally = Tally(startOfDay: startOfDay)
        for file in transcripts(in: root, changedSince: startOfDay) {
            guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { continue }
            tally.add(transcript: data)
        }
        return tally.totals
    }

    private static func transcripts(in root: URL, changedSince date: Date) -> [URL] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let projects = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        ) else { return [] }
        return projects.flatMap { project in
            let files = (try? FileManager.default.contentsOfDirectory(
                at: project, includingPropertiesForKeys: keys, options: .skipsHiddenFiles
            )) ?? []
            return files.filter { file in
                guard file.pathExtension == "jsonl",
                      let values = try? file.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true,
                      (values.fileSize ?? 0) <= maxFileSize,
                      let modified = values.contentModificationDate
                else { return false }
                return modified >= date
            }
        }
    }

    /// Accumulates totals line by line. Internal so tests can feed it fixtures.
    struct Tally {
        let startOfDay: Date
        private var tokens = 0
        private var prompts = 0
        private var sessions: Set<String> = []
        /// Claude Code writes one line per content block, all with the same message ID and
        /// usage; count each message once.
        private var countedMessages: Set<String> = []

        init(startOfDay: Date) {
            self.startOfDay = startOfDay
        }

        var totals: AgentDailyTotals {
            AgentDailyTotals(tokens: tokens, prompts: prompts, sessions: sessions.count)
        }

        mutating func add(transcript data: Data) {
            let decoder = JSONDecoder()
            for line in data.split(separator: UInt8(ascii: "\n")) where Self.mightCount(line) {
                guard let entry = try? decoder.decode(Entry.self, from: line),
                      let date = entry.date, date >= startOfDay
                else { continue }
                add(entry)
            }
        }

        private mutating func add(_ entry: Entry) {
            switch entry.type {
            case "assistant":
                guard let usage = entry.message?.usage else { return }
                if let id = entry.message?.id {
                    guard countedMessages.insert(id).inserted else { return }
                }
                tokens += usage.total
                entry.sessionId.map { _ = sessions.insert($0) }
            case "user":
                guard entry.message?.content == .typed, entry.isMeta != true, entry.isSidechain != true else { return }
                prompts += 1
                entry.sessionId.map { _ = sessions.insert($0) }
            default:
                break
            }
        }

        /// Skips lines that can't count (summaries, snapshots...) before decoding them.
        private static func mightCount(_ line: Data.SubSequence) -> Bool {
            line.count > 2 && (line.firstRange(of: assistant) != nil || line.firstRange(of: user) != nil)
        }

        private static let assistant = Data(#""type":"assistant""#.utf8)
        private static let user = Data(#""type":"user""#.utf8)
    }

    /// One transcript line, with no room for text.
    private struct Entry: Decodable {
        var type: String?
        var timestamp: String?
        var sessionId: String?
        var isMeta: Bool?
        var isSidechain: Bool?
        var message: Message?

        var date: Date? {
            timestamp.flatMap { Self.parse($0) }
        }

        private static func parse(_ text: String) -> Date? {
            (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
                ?? (try? Date.ISO8601FormatStyle().parse(text))
        }
    }

    private struct Message: Decodable {
        var id: String?
        var usage: TranscriptUsage?
        var content: ContentKind?
    }

    /// Whether a user line is something the person typed or a tool's result. The text
    /// itself is checked only for the markers Claude Code puts on its own lines (slash
    /// command echoes, local command output) and dropped right away.
    private enum ContentKind: Decodable, Equatable {
        case typed
        case other

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                self = text.hasPrefix("<") ? .other : .typed
            } else {
                self = .other
            }
        }
    }
}

/// A message's token counts in a transcript line.
private struct TranscriptUsage: Decodable {
    var input: Int?
    var output: Int?
    var cacheCreation: Int?
    var cacheRead: Int?

    enum CodingKeys: String, CodingKey {
        case input = "input_tokens"
        case output = "output_tokens"
        case cacheCreation = "cache_creation_input_tokens"
        case cacheRead = "cache_read_input_tokens"
    }

    var total: Int {
        [input, output, cacheCreation, cacheRead].compactMap(\.self).reduce(0, +)
    }
}
