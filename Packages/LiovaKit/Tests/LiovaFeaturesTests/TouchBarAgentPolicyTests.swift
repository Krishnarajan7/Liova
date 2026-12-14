import Foundation
@testable import LiovaFeatures
import LiovaPluginKit
import LiovaProviders
import Testing

private let now = Date(timeIntervalSince1970: 1_794_724_200)

private func session(
    _ id: String = "s1",
    agent: String = "claude-code",
    project: String? = "Liova",
    state: AgentSession.State = .working,
    detail: String? = nil,
    age: TimeInterval = 0
) -> AgentSession {
    AgentSession(
        agent: agent, sessionID: id, project: project, state: state, detail: detail,
        updatedAt: now - age, toolRunning: detail != nil
    )
}

private func prompt(
    _ id: String = "s1",
    agent: String = "claude-code",
    tool: String = "Bash"
) -> AgentPermissionPrompt {
    AgentPermissionPrompt(
        id: UUID(), agent: agent, sessionID: id, project: "Liova", tool: tool,
        summary: "rm -rf node_modules\nnpm install", deadline: now + 300
    )
}

private func model(
    _ sessions: [AgentSession],
    prompts: [AgentPermissionPrompt] = [],
    usage: [String: AgentUsage] = [:],
    at date: Date = now
) -> TouchBarAgentPolicy.Model? {
    TouchBarAgentPolicy.model(sessions: sessions, prompts: prompts, usage: usage, now: date)
}

struct TouchBarAgentPolicyTests {
    @Test func nothingShowsWithoutAgents() {
        #expect(model([]) == nil)
    }

    @Test func staleSessionsLeaveTheTouchBar() {
        #expect(model([session(age: AgentIslandPolicy.staleAfter + 1)]) == nil)
    }

    @Test func workingShowsTheCurrentTool() throws {
        let status = try #require(model([session(detail: "Running `npm test`")])).status
        #expect(status.status == .working)
        #expect(status.title == "Claude Code · Liova")
        #expect(status.detail == "Running npm test")
        #expect(status.tint == .orange)
        #expect(status.otherSessions == 0)
    }

    @Test func doneTurnsReadyAfterAMoment() throws {
        var finished = session(state: .finished)
        finished.turnStartedAt = now - 20
        finished.finishedAt = now
        finished.toolsThisTurn = 2
        #expect(try #require(model([finished])).status.status == .done)
        let later = now + AgentIslandPolicy.finishedDuration
        #expect(try #require(model([finished], at: later)).status.status == .ready)
        #expect(TouchBarAgentPolicy.nextChange(sessions: [finished], now: now) == later)
    }

    @Test func noDoneForATurnThatDidNothing() throws {
        // Answered in a moment, no tools: straight back to Ready, no cheering.
        var quick = session(state: .finished)
        quick.turnStartedAt = now - 2
        quick.finishedAt = now
        #expect(try #require(model([quick])).status.status == .ready)
        // A turn Liova only saw the end of doesn't count either.
        var unseen = session(state: .finished)
        unseen.finishedAt = now
        #expect(try #require(model([unseen])).status.status == .ready)
        // A long think without tools did do something.
        var long = session(state: .finished)
        long.turnStartedAt = now - 30
        long.finishedAt = now
        #expect(try #require(model([long])).status.status == .done)
    }

    @Test func eachAgentHasItsOwnCharacter() throws {
        #expect(try #require(model([session(agent: "codex")])).status.character == .boxbot)
        #expect(try #require(model([session(agent: "gemini-cli")])).status.character == .twin)
        #expect(try #require(model([session(agent: "cursor")])).status.character == .cat)
        #expect(try #require(model([session()])).status.character == .sprite)
        #expect(AgentMascot.Character.forAgent("something-new") == .sprite)
    }

    @Test func waitingForTheNextPromptIsReady() throws {
        let status = try #require(model([session(state: .waitingForUser)])).status
        #expect(status.status == .ready)
        #expect(status.detail == "Waiting for your prompt")
    }

    @Test func aPromptComesFirstWithAllowAndDeny() throws {
        let waiting = prompt("s2", agent: "codex", tool: "shell")
        let result = try #require(model(
            [session("s1", detail: "Editing App.swift"), session("s2", agent: "codex", state: .waitingForUser)],
            prompts: [waiting]
        ))
        #expect(result.status.status == .needsYou)
        #expect(result.status.agent == "codex")
        #expect(result.status.otherSessions == 1)
        let approval = try #require(result.approval)
        #expect(approval.promptID == waiting.id)
        #expect(approval.title == "Codex wants to use shell")
        // Only the first line of what it wants to do.
        #expect(approval.summary == "rm -rf node_modules")
    }

    @Test func picksWorkingOverIdleAndTheNewestAmongEquals() throws {
        let result = try #require(model([
            session("idle", state: .waitingForUser),
            session("old", detail: "Searching", age: 60),
            session("new", detail: "Running swift test", age: 5),
        ]))
        #expect(result.status.sessionID == "new")
        #expect(result.status.otherSessions == 2)
    }

    @Test func usageIsTheShownAgentsOnly() throws {
        let usage = AgentUsage(fiveHour: .init(usedPercentage: 85), contextUsedPercentage: 12)
        let claude = try #require(model([session()], usage: ["claude-code": usage]))
        #expect(claude.usage.map(\.text) == ["5h 85%", "Context 12%"])
        #expect(claude.usage.map(\.isWarning) == [true, false])
        let codex = try #require(model([session(agent: "codex")], usage: ["claude-code": usage]))
        #expect(codex.usage.isEmpty)
    }

    @Test func longTextIsCutToFit() throws {
        let long = String(repeating: "x", count: 100)
        let status = try #require(model([session(project: long, detail: long)])).status
        #expect(status.title.count == TouchBarAgentPolicy.maxTitleLength)
        #expect(status.title.hasSuffix("…"))
        #expect(status.detail.count == TouchBarAgentPolicy.maxDetailLength)
    }

    @Test func nextChangeIsWhenASessionGoesStale() {
        let working = session(age: 60)
        #expect(TouchBarAgentPolicy.nextChange(sessions: [working], now: now)
            == now - 60 + AgentIslandPolicy.staleAfter)
        #expect(TouchBarAgentPolicy.nextChange(sessions: [], now: now) == nil)
    }
}

struct TouchBarAgentStatsTests {
    @Test func headlinesAndElapsedTime() throws {
        var working = session(detail: "Running npm test")
        working.turnStartedAt = now - 813
        let status = try #require(model([working])).status
        #expect(status.headline == "Working")
        #expect(status.workingSince == now - 813)
        #expect(TouchBarAgentPolicy.duration(813) == "13m 33s")
        #expect(TouchBarAgentPolicy.duration(4) == "4s")
        #expect(TouchBarAgentPolicy.duration(3900) == "1h 05m")

        var finished = session(state: .finished)
        finished.turnStartedAt = now - 10
        finished.finishedAt = now - 6
        finished.toolsThisTurn = 1
        let done = try #require(model([finished])).status
        #expect(done.headline == "Done!")
        #expect(done.detail == "Finished in 4s")
        #expect(done.workingSince == nil)
    }

    @Test func statsPageMetersAndCounters() {
        let usage = AgentUsage(
            fiveHour: .init(usedPercentage: 3, resetsAt: now.timeIntervalSince1970 + 9360),
            sevenDay: .init(usedPercentage: 85, resetsAt: now.timeIntervalSince1970 + 3 * 86400 + 15 * 3600 + 60),
            contextUsedPercentage: 65
        )
        let stats = TouchBarAgentPolicy.stats(
            usage: usage, today: AgentDailyTotals(tokens: 11_600_000, prompts: 4, sessions: 2), now: now
        )
        #expect(stats.meters.map(\.label) == ["5H", "WEEK", "CTX"])
        #expect(stats.meters.map(\.resetsIn) == ["2h36m", "3d15h", nil])
        #expect(stats.meters.map(\.value) == ["3%", "85%", "65%"])
        #expect(stats.meters.map(\.level) == [.normal, .critical, .warning])
        #expect(stats.counters.map(\.value) == ["11.6M", "4", "2"])
        #expect(TouchBarAgentPolicy.stats(usage: nil, today: nil, now: now).isEmpty)
    }
}

struct AgentMascotTests {
    @Test(arguments: AgentMascot.Pose.allCases, AgentMascot.Character.allCases)
    func everyFrameIsTheSameSize(pose: AgentMascot.Pose, character: AgentMascot.Character) {
        let animation = AgentMascot.animation(for: pose, character: character)
        #expect(animation.frames.count >= 2)
        #expect(animation.frameDuration >= 0.25) // never faster than 4 frames a second
        for frame in animation.frames {
            #expect(frame.count == AgentMascot.height)
            #expect(frame.allSatisfy { $0.count == animation.frames[0][0].count })
        }
        // Frames differ, or it wouldn't be an animation.
        #expect(Set(animation.frames.map { $0.joined() }).count > 1)
    }

    @Test func actsOutTheCurrentTool() {
        func pose(_ detail: String?) -> AgentMascot.Pose {
            AgentMascot.pose(for: .working, detail: detail, idleFor: 0)
        }
        #expect(pose(nil) == .thinking)
        #expect(pose("Running npm test") == .running)
        #expect(pose("Running a subagent") == .subagent)
        #expect(pose("Editing App.swift") == .editing)
        #expect(pose("Deleting a file") == .editing)
        #expect(pose("Searching") == .reading)
        #expect(pose("Reading files") == .reading)
        #expect(pose("Fetching from the web") == .browsing)
        #expect(pose("Using github") == .usingTool)
        #expect(pose("Something new") == .thinking)
    }

    @Test func goesBackToThinkingWhenTheToolFinishes() throws {
        var finished = session(detail: "Running a subagent")
        finished.toolRunning = false
        let status = try #require(model([finished])).status
        #expect(status.pose == .thinking)
        #expect(status.detail == "Thinking")
    }

    @Test func dozesOffWhenIdleForAWhile() {
        #expect(AgentMascot.pose(for: .ready, detail: nil, idleFor: 60) == .ready)
        #expect(AgentMascot.pose(for: .ready, detail: nil, idleFor: AgentMascot.sleepsAfter) == .sleeping)
        #expect(AgentMascot.pose(for: .needsYou, detail: "Running x", idleFor: 0) == .needsYou)
        #expect(AgentMascot.pose(for: .done, detail: nil, idleFor: 0) == .done)
    }

    @Test func idleScenesStayOnStage() {
        let idle = AgentMascot.animation(for: .ready)
        #expect(idle.frames.allSatisfy { $0.allSatisfy { $0.count == AgentMascot.stageWidth } })
        // A good while of different things before it loops.
        #expect(Double(idle.frames.count) * idle.frameDuration > 30)
        // The sprite really moves: its antenna light isn't always in the same column.
        let antenna = Set(idle.frames.compactMap { frame in
            frame.firstIndex { $0.contains("o") }.flatMap { frame[$0].firstIndex(of: "o") }
        })
        #expect(antenna.count > 10)
    }

    @Test func theButterflyGetsCaughtAndLetGo() throws {
        let scene = AgentMascot.butterfly()
        func lit(_ frame: AgentMascot.Frame, _ row: Int, _ column: Int) -> Bool {
            Array(frame[row])[column] == "o"
        }
        // Flies in from the right edge...
        #expect(lit(scene[0], 1, 37))
        // ...is caught: just the beaming mascot, mid-jump, nothing else on stage...
        let caught = AgentMascot.stage(AgentMascot.sprite(blink: true), at: 9, lifted: true)
        let catchIndex = try #require(scene.firstIndex(of: caught))
        // ...and let go again, flying off to the right.
        #expect(scene[(catchIndex + 1)...].contains { lit($0, 2, 22) || lit($0, 1, 25) })
    }

    @Test(arguments: AgentMascot.Character.allCases)
    func everyCharacterHasEyesAndFeet(character: AgentMascot.Character) {
        let body = AgentMascot.body(character)
        #expect(body.count == AgentMascot.height)
        #expect(Array(body[5])[3] == "o" && Array(body[5])[8] == "o")
        // Same feet for all, so walking and hopping work for every character.
        #expect(body[9].hasPrefix("..##....##.."))
        // And each looks different.
        let others = AgentMascot.Character.allCases.filter { $0 != character }
        #expect(others.allSatisfy { AgentMascot.body($0) != body })
    }

    @Test func blinkLeavesAThinLineAndTheAntennaLit() {
        let shut = AgentMascot.body(blink: true)
        #expect(!shut[5].contains("o"))
        #expect(shut[6].contains("o"))
        #expect(shut[1].contains("o"))
    }

    @Test func sleepingWakesUpWithTheNextChange() {
        var idle = session(state: .waitingForUser, age: 60)
        idle.turnStartedAt = nil
        #expect(TouchBarAgentPolicy.nextChange(sessions: [idle], now: now) == now - 60 + AgentMascot.sleepsAfter)
        let model = TouchBarAgentPolicy.model(
            sessions: [session(state: .waitingForUser, age: AgentMascot.sleepsAfter)], prompts: [], usage: [:], now: now
        )
        #expect(model?.status.pose == .sleeping)
    }
}
