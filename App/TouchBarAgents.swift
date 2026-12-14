import AppKit
import LiovaCore
import LiovaFeatures
import LiovaPluginKit
import LiovaProviders
import LiovaUI

/// Agent Island on the Touch Bar: while an agent runs, a bar over every app with the mascot,
/// what the agent is doing, and Status / Stats pages. The close box tucks it into the Control
/// Strip; a permission request brings it back. With no agent running it all goes away.
/// What to show comes from `TouchBarAgentPolicy` and `AgentMascot`; this class only draws,
/// and only while the Mac has a Touch Bar, the setting is on and the bar is on screen.
@MainActor
final class TouchBarAgents: NSObject, NSTouchBarDelegate {
    enum Page {
        case status, stats
    }

    private enum Item {
        static let tray = NSTouchBarItem.Identifier("app.liova.agents.tray")
        static let mascot = NSTouchBarItem.Identifier("app.liova.agents.mascot")
        /// Both pages in one item, so switching between them can slide instead of jump.
        static let content = NSTouchBarItem.Identifier("app.liova.agents.content")
        static let deny = NSTouchBarItem.Identifier("app.liova.agents.deny")
        static let allow = NSTouchBarItem.Identifier("app.liova.agents.allow")
        static let pages = NSTouchBarItem.Identifier("app.liova.agents.pages")
    }

    private let feature: AgentIslandFeature
    private let settings: LiovaSettings
    private let system: any SystemTouchBarPresenting

    private var observation: ObservationLoop?
    private var refresh: Task<Void, Never>?
    private var ticker: Timer?
    private var statsTask: Task<Void, Never>?
    private var model: TouchBarAgentPolicy.Model?
    private var page = Page.status
    private var today: AgentDailyTotals?
    private var todayLoadedAt: Date?
    private var frameIndex = 0
    private var shownPose: AgentMascot.Pose?
    private var shownCharacter: AgentMascot.Character?
    private let animations = MascotAnimations()
    /// The approval the bar was last brought up for, so each request does it once.
    private var presentedApproval: UUID?
    private var isPresented = false
    private var inControlStrip = false

    // MARK: Views

    private lazy var trayButton = NSButton.touchBarPlain(target: self, action: #selector(openBar))
    private lazy var trayItem: NSCustomTouchBarItem = {
        let item = NSCustomTouchBarItem(identifier: Item.tray)
        item.view = trayButton
        return item
    }()

    private lazy var mascotButton = NSButton.touchBarPlain(target: self, action: #selector(jumpToTerminal))
    private lazy var statusLabel: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.usesSingleLineMode = true
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }()

    private lazy var allowButton = NSButton(title: "Allow", target: self, action: #selector(allow))
    private lazy var denyButton = NSButton(title: "Deny", target: self, action: #selector(deny))
    private lazy var statsView = TouchBarStatsView()
    private lazy var pagesView = TouchBarPagesView(status: statusLabel, stats: statsView)
    private lazy var pageControl: NSSegmentedControl = {
        let control = NSSegmentedControl(
            images: [
                NSImage(systemSymbolName: "face.smiling", accessibilityDescription: "Status") ?? NSImage(),
                NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "Stats") ?? NSImage(),
            ],
            trackingMode: .selectOne, target: self, action: #selector(switchPage)
        )
        control.selectedSegment = 0
        return control
    }()

    private lazy var bar: NSTouchBar = {
        let bar = NSTouchBar()
        bar.delegate = self
        return bar
    }()

    init(feature: AgentIslandFeature, settings: LiovaSettings, system: any SystemTouchBarPresenting) {
        self.feature = feature
        self.settings = settings
        self.system = system
        super.init()
    }

    /// Starts or stops with the settings. Asks the hardware only once the setting is on.
    func syncWithSettings() {
        let wanted = settings.agentIslandEnabled && settings.agentsOnTouchBar
        guard wanted, system.isAvailable else {
            stop()
            return
        }
        guard observation == nil else { return }
        Log.feature.info("Agents on the Touch Bar started")
        observation = ObservationLoop { [weak self] in
            guard let self else { return }
            _ = feature.sessions
            _ = feature.prompts
            _ = feature.usage
        } onChange: { [weak self] in
            self?.update()
        }
        update()
    }

    func stop() {
        observation = nil
        refresh?.cancel()
        refresh = nil
        statsTask?.cancel()
        statsTask = nil
        stopTicker()
        model = nil
        presentedApproval = nil
        today = nil
        hide()
    }

    // MARK: - State

    private func update() {
        let now = Date()
        let sessions = Array(feature.sessions.values)
        let next = TouchBarAgentPolicy.model(
            sessions: sessions, prompts: feature.prompts, usage: feature.usage, now: now
        )
        scheduleRefresh(at: TouchBarAgentPolicy.nextChange(sessions: sessions, now: now))
        guard next != model else { return }
        let wasWorking = model?.status.status == .working
        model = next
        guard let next else {
            presentedApproval = nil
            hide()
            return
        }
        if !inControlStrip {
            system.addToControlStrip(trayItem)
            inControlStrip = true
            present() // an agent just started: show the bar
        } else if next.status.status == .working, !wasWorking {
            // A new turn brings the bar back, even if it was tucked away or the Touch Bar was
            // asleep (a bar shown while it sleeps never appears).
            present()
        }
        if let approval = next.approval, approval.promptID != presentedApproval {
            // A request always comes to the front, on the Status page.
            presentedApproval = approval.promptID
            page = .status
            present()
        } else if next.approval == nil {
            presentedApproval = nil
        }
        draw()
    }

    private func present() {
        system.present(bar, from: trayItem)
        isPresented = true
        startTicker()
    }

    private func hide() {
        stopTicker()
        isPresented = false
        guard inControlStrip else { return }
        system.dismiss(bar)
        system.removeFromControlStrip(trayItem)
        inControlStrip = false
    }
}

// MARK: - Drawing and animation

private extension TouchBarAgents {
    /// `animated` slides between the pages, for a switch the person made.
    private func draw(animated: Bool = false) {
        guard let model else { return }
        let status = model.status
        if status.pose != shownPose || status.character != shownCharacter {
            shownPose = status.pose
            shownCharacter = status.character
            frameIndex = 0
            restartTickerIfRunning()
            // A system alert can take the Touch Bar over and drop our Control Strip item;
            // putting it back on each change of state is cheap and harmless if it's there.
            system.addToControlStrip(trayItem)
        }
        drawMascot()
        drawStatusLine()

        pageControl.selectedSegment = page == .status ? 0 : 1
        allowButton.bezelColor = .systemGreen
        denyButton.bezelColor = .systemRed

        if page == .stats {
            drawStats()
        }
        // Narrower while Deny and Allow share the bar, so they and the page buttons fit.
        pagesView.width.constant = model.approval == nil ? TouchBarPagesView.fullWidth : 260
        pagesView.show(page, animated: animated)

        var items: [NSTouchBarItem.Identifier] = [Item.mascot, Item.content]
        if model.approval != nil {
            items += [Item.deny, Item.allow]
        }
        items += [.flexibleSpace, Item.pages]
        if bar.defaultItemIdentifiers != items {
            bar.defaultItemIdentifiers = items
        }
    }

    private func drawMascot() {
        guard let status = model?.status else { return }
        let animation = animations[status.pose, status.character]
        let frame = animation.frames[frameIndex % animation.frames.count]
        let color = NSColor(AgentIslandPolicy.tint(forAgent: status.agent).color)
        let image = TouchBarMascotImage.image(frame, color: color)
        image.accessibilityDescription = "\(status.headline): \(status.detail)"
        mascotButton.image = image
        mascotButton.isEnabled = feature.canJump(toAgent: status.agent, sessionID: status.sessionID)
        // The Control Strip shows the same sprite (standing still while it wanders about on the
        // bar, where there's room), and how many other sessions run.
        let still = frame.first?.count == AgentMascot.width ? frame : AgentMascot.body(status.character)
        trayButton.image = TouchBarMascotImage.image(still, color: color, columns: AgentMascot.width)
        trayButton.title = status.otherSessions > 0 ? "+\(status.otherSessions)" : ""
        trayButton.imagePosition = status.otherSessions > 0 ? .imageLeading : .imageOnly
    }

    private func drawStatusLine() {
        guard let model else { return }
        let status = model.status
        var detail = status.detail
        if let approval = model.approval {
            detail = "\(approval.title): \(approval.summary)"
        } else if let since = status.workingSince {
            detail += " · " + TouchBarAgentPolicy.duration(Date().timeIntervalSince(since))
        }
        let text = NSMutableAttributedString(
            string: status.headline,
            attributes: [.font: NSFont.boldSystemFont(ofSize: 14), .foregroundColor: NSColor.labelColor]
        )
        text.append(NSAttributedString(
            string: "   " + detail,
            attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]
        ))
        statusLabel.attributedStringValue = text
    }

    private func drawStats() {
        guard let model else { return }
        let agent = model.status.agent
        statsView.emptyMessage = agent == "claude-code" ? "No usage yet: it shows after Claude Code's first reply"
            : "\(AgentIslandPolicy.displayName(forAgent: agent)) doesn't share its usage"
        statsView.show(TouchBarAgentPolicy.stats(
            usage: feature.usage[agent], today: agent == "claude-code" ? today : nil, now: Date()
        ))
    }

    /// Today's totals are read when the Stats page opens, at most once a minute.
    private func loadTodayIfNeeded() {
        guard model?.status.agent == "claude-code", statsTask == nil else { return }
        if let todayLoadedAt, Date().timeIntervalSince(todayLoadedAt) < 60 {
            return
        }
        statsTask = Task { [weak self] in
            let totals = await ClaudeCodeDailyTotals.today()
            guard let self, !Task.isCancelled else { return }
            today = totals
            todayLoadedAt = Date()
            statsTask = nil
            if page == .stats {
                drawStats()
            }
        }
    }

    // MARK: - Animation

    /// Steps the mascot (and the "· 2m 10s" clock) while the bar is on screen. At most four
    /// frames a second, and nothing at all once the bar is tucked away or gone.
    private func startTicker() {
        guard ticker == nil, let pose = model?.status.pose, let character = model?.status.character else { return }
        let interval = animations[pose, character].frameDuration
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval / 4
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    /// A new state has its own pace.
    private func restartTickerIfRunning() {
        guard ticker != nil else { return }
        stopTicker()
        startTicker()
    }

    private func tick() {
        guard isPresented, bar.isVisible, model != nil else {
            // Tucked into the Control Strip with the close box: rest until it comes back.
            stopTicker()
            return
        }
        frameIndex += 1
        drawMascot()
        if page == .status {
            drawStatusLine()
        } else {
            loadTodayIfNeeded()
            drawStats()
        }
    }

    /// One wakeup when "Finished" turns into "Ready" or a session goes stale.
    private func scheduleRefresh(at date: Date?) {
        refresh?.cancel()
        guard let date else {
            refresh = nil
            return
        }
        refresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(date.timeIntervalSinceNow, 0) + 0.05))
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }
}

// MARK: - NSTouchBarDelegate and actions

extension TouchBarAgents {
    func touchBar(_: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let view: NSView
        switch identifier {
        case Item.mascot: view = mascotButton
        case Item.content: view = pagesView
        case Item.deny: view = denyButton
        case Item.allow: view = allowButton
        case Item.pages: view = pageControl
        default: return nil
        }
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = view
        return item
    }

    // MARK: - Actions

    @objc private func openBar() {
        present()
        draw()
    }

    @objc private func jumpToTerminal() {
        guard let status = model?.status else { return }
        feature.jumpToTerminal(agent: status.agent, sessionID: status.sessionID)
    }

    @objc private func switchPage() {
        page = pageControl.selectedSegment == 1 ? .stats : .status
        if page == .stats {
            loadTodayIfNeeded()
        }
        draw(animated: true)
    }

    @objc private func allow() {
        answer(.allow)
    }

    @objc private func deny() {
        answer(.deny)
    }

    private func answer(_ decision: AgentDecision) {
        guard let approval = model?.approval else { return }
        feature.answer(approval.promptID, with: decision)
    }
}
