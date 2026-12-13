import AppKit
import Darwin
import Foundation
import LiovaCore
import LiovaPluginKit
import LiovaProviders
import Observation

/// Notices what's heating up the Mac or filling its memory, says which, and offers to quit
/// it from the notch: one heavy app, macOS's own background work (Photos analyzing the
/// library), or several apps that add up with no single one to blame.
///
/// Reads every app's usage once a minute (about a millisecond of work), so it costs nothing
/// noticeable, and only speaks up about steady load: a spike while an app launches or
/// exports is normal, three minutes of most of a core is not.
@MainActor
@Observable
public final class ResourceAlertFeature {
    public private(set) var alert: ResourceAlert?
    public private(set) var quitState = QuitState.running
    /// Called with each new alert (not its updates), so the System page can list the app it
    /// names: a memory alert about Chrome is no use beside a list sorted by CPU without it.
    @ObservationIgnored public var onNewAlert: ((ResourceAlert) -> Void)?

    @ObservationIgnored private let engine: ActivityEngine
    @ObservationIgnored private let settings: LiovaSettings
    @ObservationIgnored private let reader: AppUsageReader
    @ObservationIgnored private let quitter: AppQuitter
    @ObservationIgnored private let isRunning: @MainActor (AppUsage) -> Bool
    @ObservationIgnored private let isHot: @Sendable () -> Bool
    @ObservationIgnored private let onBattery: @Sendable () -> Bool
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let totalMemory: UInt64
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var quitCheck: Task<Void, Never>?
    @ObservationIgnored private var streaks: [String: Int] = [:]
    @ObservationIgnored private var tightMinutes = 0
    /// While an alert is up, a closer look every few seconds, so it goes soon after the
    /// app does instead of up to a minute later.
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var quitObserver: NSObjectProtocol?
    @ObservationIgnored private var lastAlerted: [String: Date] = [:]
    /// Apps the user said to leave alone, until Liova restarts.
    @ObservationIgnored private var ignored: Set<String> = []

    public init(
        engine: ActivityEngine,
        settings: LiovaSettings,
        reader: AppUsageReader = AppUsageReader(),
        quitter: AppQuitter = .system,
        isRunning: @escaping @MainActor (AppUsage) -> Bool = ResourceAlertFeature.anyProcessRunning,
        // A fanless Mac reports "fair" as soon as it's warm to the touch.
        isHot: @escaping @Sendable () -> Bool = { ProcessInfo.processInfo.thermalState != .nominal },
        onBattery: @escaping @Sendable () -> Bool = PowerSnapshot.isOnBattery,
        now: @escaping @Sendable () -> Date = Date.init,
        totalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) {
        self.totalMemory = totalMemory
        self.engine = engine
        self.settings = settings
        self.reader = reader
        self.quitter = quitter
        self.isRunning = isRunning
        self.isHot = isHot
        self.onBattery = onBattery
        self.now = now
    }

    public func syncWithSettings() {
        guard settings.resourceAlertsEnabled else {
            stop()
            return
        }
        guard task == nil else { return }
        quitObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let path = app?.bundleURL?.standardizedFileURL.path
            MainActor.assumeIsolated { self?.appQuit(bundlePath: path) }
        }
        let reader = reader
        let onBattery = onBattery
        task = Task { [weak self] in
            await Task.detached(priority: .utility) { _ = reader.sample() }.value
            while !Task.isCancelled {
                try? await Task.sleep(for: ResourceAlertPolicy.interval, tolerance: .seconds(10))
                guard !Task.isCancelled else { return }
                let (apps, memory, battery) = await Task.detached(priority: .utility) {
                    (reader.sample(), SystemMetricsReader.memoryUsage(), onBattery())
                }.value
                guard let self else { return }
                receive(apps, memoryUsed: memory, hot: isHot(), onBattery: battery)
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        if let quitObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(quitObserver)
        }
        quitObserver = nil
        streaks = [:]
        tightMinutes = 0
        endAlert()
    }

    // MARK: - Actions

    public func quit() {
        guard let app = alert?.app, app.canQuit else { return }
        quitter.quit(app)
        quitState = .quitting
        quitCheck?.cancel()
        quitCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(AppQuitter.patience))
            guard !Task.isCancelled, let self, alert?.app.id == app.id else { return }
            if isRunning(app) {
                quitState = .notResponding
            } else {
                endAlert()
            }
        }
    }

    /// Quits one of the apps adding up to a `.together` alert. The next reading shows
    /// whether that was enough.
    public func quit(_ app: AppUsage) {
        guard app.canQuit else { return }
        quitter.quit(app)
    }

    public func forceQuit() {
        guard let app = alert?.app, app.canQuit else { return }
        quitter.forceQuit(app)
        endAlert()
    }

    /// Leave this app (or, for `.together`, the Mac as a whole) alone until Liova restarts.
    public func ignore() {
        guard let alert else { return }
        ignored.insert(alert.key)
        endAlert()
    }

    // MARK: - Readings

    func receive(_ apps: [AppUsage], memoryUsed: Double, hot: Bool, onBattery: Bool = true) {
        streaks = ResourceAlertPolicy.streaks(streaks, apps: apps, hot: hot)
        tightMinutes = memoryUsed >= ResourceAlertPolicy.memoryPressure ? tightMinutes + 1 : 0
        let conditions = ResourceAlertPolicy.Conditions(
            hot: hot, memoryUsed: memoryUsed, totalMemory: totalMemory, onBattery: onBattery,
            tightMinutes: tightMinutes
        )

        if let current = alert {
            // Waiting on a quit: the check after `patience` decides.
            guard quitState == .running else { return }
            if let still = ResourceAlertPolicy.stillHolds(
                current,
                apps: apps,
                streaks: streaks,
                conditions: conditions
            ) {
                show(still)
            } else {
                // Calmed down or quit.
                endAlert()
            }
            return
        }

        let date = now()
        let next = ResourceAlertPolicy.alert(apps: apps, streaks: streaks, conditions: conditions) { id in
            ignored.contains(id)
                || lastAlerted[id].map { date.timeIntervalSince($0) < ResourceAlertPolicy.cooldown } ?? false
        }
        guard let next else { return }
        lastAlerted[next.key] = date
        show(next)
        onNewAlert?(next)
    }

    /// The user quit an app: if it's the one the alert names, the alert goes now, and its
    /// streak starts over, so what's left of it (a closing window) isn't blamed.
    func appQuit(bundlePath: String?) {
        guard let bundlePath, let current = alert, current.key != ResourceAlertPolicy.everything,
              let alerted = current.app.bundlePath,
              URL(fileURLWithPath: alerted).standardizedFileURL.path == bundlePath
        else { return }
        streaks[current.key] = nil
        endAlert()
    }

    /// A reading between the minutely ones, while an alert is up. It only ends an alert,
    /// never starts or extends one: streaks still count whole minutes.
    func check(_ apps: [AppUsage], memoryUsed: Double, hot: Bool) {
        guard let current = alert, quitState == .running else { return }
        if ResourceAlertPolicy.hasCalmed(current, apps: apps, memoryUsed: memoryUsed, hot: hot) {
            streaks[current.key] = nil
            endAlert()
        }
    }

    private func show(_ new: ResourceAlert) {
        alert = new
        try? engine.start(ResourceAlertPolicy.activity(for: new))
        // Only beside the live readings (`task`), never for readings handed in by tests.
        guard watch == nil, task != nil else { return }
        let isHot = isHot
        watch = Task { [weak self] in
            // Its own reader: the minutely one measures CPU between its own readings.
            let reader = AppUsageReader()
            _ = await Task.detached(priority: .utility) { reader.sample() }.value
            while !Task.isCancelled {
                try? await Task.sleep(for: ResourceAlertPolicy.watchInterval, tolerance: .seconds(1))
                guard !Task.isCancelled else { return }
                let (apps, memory) = await Task.detached(priority: .utility) {
                    (reader.sample(), SystemMetricsReader.memoryUsage())
                }.value
                guard !Task.isCancelled, let self else { return }
                check(apps, memoryUsed: memory, hot: isHot())
            }
        }
    }

    private func endAlert() {
        watch?.cancel()
        watch = nil
        quitCheck?.cancel()
        quitCheck = nil
        alert = nil
        quitState = .running
        engine.end(ResourceAlertPolicy.alertID)
    }

    public static func anyProcessRunning(_ app: AppUsage) -> Bool {
        app.pids.contains { kill($0, 0) == 0 }
    }
}
