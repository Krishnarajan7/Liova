import Foundation
@testable import LiovaProviders
import Testing

struct ClaudeCodeDailyTotalsTests {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private let now = Date(timeIntervalSince1970: 1_796_126_400) // 2026-12-01 12:00 UTC

    // swiftlint:disable line_length
    // Real transcript lines are one JSON object per line, so the fixture keeps them whole.
    private let transcript = """
    {"type":"user","timestamp":"2026-11-30T23:00:00.000Z","sessionId":"old","message":{"role":"user","content":"yesterday"}}
    {"type":"user","timestamp":"2026-12-01T09:00:00.000Z","sessionId":"a","message":{"role":"user","content":"fix the build"}}
    {"type":"assistant","timestamp":"2026-12-01T09:00:05.000Z","sessionId":"a","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":20,"cache_creation_input_tokens":300,"cache_read_input_tokens":4000}}}
    {"type":"assistant","timestamp":"2026-12-01T09:00:06.000Z","sessionId":"a","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":20,"cache_creation_input_tokens":300,"cache_read_input_tokens":4000}}}
    {"type":"user","timestamp":"2026-12-01T09:00:07.000Z","sessionId":"a","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}
    {"type":"user","timestamp":"2026-12-01T09:01:00.000Z","sessionId":"a","isMeta":true,"message":{"role":"user","content":"caveat"}}
    {"type":"user","timestamp":"2026-12-01T09:02:00.000Z","sessionId":"a","message":{"role":"user","content":"<command-name>/clear</command-name>"}}
    {"type":"user","timestamp":"2026-12-01T10:00:00Z","sessionId":"b","message":{"role":"user","content":"second session"}}
    {"type":"assistant","timestamp":"2026-12-01T10:00:02Z","sessionId":"b","message":{"id":"m2","usage":{"input_tokens":1,"output_tokens":2}}}
    {"type":"summary","summary":"not counted"}
    not json at all
    """
    // swiftlint:enable line_length

    @Test func countsTodayOnlyOncePerMessage() {
        var tally = ClaudeCodeDailyTotals.Tally(startOfDay: utc.startOfDay(for: now))
        tally.add(transcript: Data(transcript.utf8))
        #expect(tally.totals == AgentDailyTotals(tokens: 4330 + 3, prompts: 2, sessions: 2))
    }

    @Test func readsTranscriptsChangedToday() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "liova-totals-\(UUID().uuidString)")
        let project = root.appending(path: "-Users-me-App")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(transcript.utf8).write(to: project.appending(path: "s.jsonl"))
        try Data(transcript.utf8).write(to: project.appending(path: "notes.txt"))

        let totals = await ClaudeCodeDailyTotals.today(root: root, now: now, calendar: utc)
        #expect(totals.prompts == 2)
        #expect(await ClaudeCodeDailyTotals
            .today(root: root.appending(path: "missing"), now: now) == AgentDailyTotals())
    }
}
