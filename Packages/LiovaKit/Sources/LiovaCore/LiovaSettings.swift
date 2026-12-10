import Foundation
import Observation

/// User preferences, persisted in `UserDefaults`.
///
/// Each property is observed individually, so a view that reads `hoverDelay`
/// does not re-render when `hapticsEnabled` changes.
@MainActor
@Observable
public final class LiovaSettings {
    public var openOnHover: Bool {
        didSet { store(openOnHover, .openOnHover) }
    }

    /// Seconds the pointer must rest on the notch before it opens.
    public var hoverDelay: Double {
        didSet {
            let clamped = Self.clampHoverDelay(hoverDelay)
            if clamped != hoverDelay {
                hoverDelay = clamped
            }
            store(hoverDelay, .hoverDelay)
        }
    }

    public var displayPlacement: DisplayPlacement {
        didSet { store(displayPlacement.rawValue, .displayPlacement) }
    }

    public var hapticsEnabled: Bool {
        didSet { store(hapticsEnabled, .hapticsEnabled) }
    }

    public var showVirtualNotchWhenIdle: Bool {
        didSet { store(showVirtualNotchWhenIdle, .showVirtualNotchWhenIdle) }
    }

    public var batteryActivitiesEnabled: Bool {
        didSet { store(batteryActivitiesEnabled, .batteryActivitiesEnabled) }
    }

    /// Replace the system volume and brightness overlays with notch HUDs.
    /// Off by default: it needs the Accessibility permission.
    public var hudReplacementEnabled: Bool {
        didSet { store(hudReplacementEnabled, .hudReplacementEnabled) }
    }

    /// Show active downloads (browsers, Telegram, …) in the notch.
    public var downloadsEnabled: Bool {
        didSet { store(downloadsEnabled, .downloadsEnabled) }
    }

    /// Also watch Telegram for macOS' downloads. Off by default: reading the folder names in
    /// another app's container makes macOS ask for permission.
    public var telegramDownloadsEnabled: Bool {
        didSet { store(telegramDownloadsEnabled, .telegramDownloadsEnabled) }
    }

    /// When the music bars in the closed notch move while something plays. Moving bars keep
    /// the window server compositing every frame; they run at 20 fps on battery.
    public var musicBars: MusicBarsMode {
        didSet { store(musicBars.rawValue, .musicBars) }
    }

    /// Black like the camera housing, or Liquid Glass once open.
    public var notchStyle: NotchStyle {
        didSet { store(notchStyle.rawValue, .notchStyle) }
    }

    /// Where volume and brightness changes appear.
    public var hudStyle: HUDStyle {
        didSet { store(hudStyle.rawValue, .hudStyle) }
    }

    /// Keep the notch out of the way over full-screen apps until hovered.
    public var hideInFullScreen: Bool {
        didSet { store(hideInFullScreen, .hideInFullScreen) }
    }

    /// Flash the notch when any app turns on the camera or microphone.
    public var captureIndicatorEnabled: Bool {
        didSet { store(captureIndicatorEnabled, .captureIndicatorEnabled) }
    }

    /// While a call app uses the microphone: mute and hang up from the notch.
    public var callControlsEnabled: Bool {
        didSet { store(callControlsEnabled, .callControlsEnabled) }
    }

    /// Global keyboard shortcuts for the notch.
    public var hotkeysEnabled: Bool {
        didSet { store(hotkeysEnabled, .hotkeysEnabled) }
    }

    /// Shortcuts the user changed; the rest use `HotkeyAction.defaultShortcut`.
    public var customShortcuts: [String: Shortcut] {
        didSet {
            if let data = try? JSONEncoder().encode(customShortcuts) {
                store(data, .customShortcuts)
            }
        }
    }

    /// While OBS or macOS records the screen: the time, Pause and Stop in the notch.
    public var recordingControlsEnabled: Bool {
        didSet { store(recordingControlsEnabled, .recordingControlsEnabled) }
    }

    /// A short moment in the notch when the Mac is unlocked.
    public var unlockAnimationEnabled: Bool {
        didSet { store(unlockAnimationEnabled, .unlockAnimationEnabled) }
    }

    /// Keep what you copy, to copy it again from the notch.
    public var clipboardHistoryEnabled: Bool {
        didSet { store(clipboardHistoryEnabled, .clipboardHistoryEnabled) }
    }

    /// A color picker in the open notch, with the colors picked lately.
    public var colorPickerEnabled: Bool {
        didSet { store(colorPickerEnabled, .colorPickerEnabled) }
    }

    /// How a picked color is copied.
    public var colorFormat: ColorFormat {
        didSet { store(colorFormat.rawValue, .colorFormat) }
    }

    /// A page in the open notch to choose where sound goes and which microphone is used.
    public var soundPageEnabled: Bool {
        didSet { store(soundPageEnabled, .soundPageEnabled) }
    }

    /// Cities whose time shows on the Timers page, as time zone identifiers
    /// ("Asia/Tokyo"). Empty hides the world clock.
    public var worldClockCities: [String] {
        didSet { store(worldClockCities, .worldClockCities) }
    }

    public static let defaultWorldClockCities = ["America/New_York", "Europe/London", "Asia/Tokyo"]

    /// Say so in the notch when one app is heating up the Mac or filling its memory.
    public var resourceAlertsEnabled: Bool {
        didSet { store(resourceAlertsEnabled, .resourceAlertsEnabled) }
    }

    /// Show the next calendar event. Off by default: it needs calendar access.
    public var calendarEnabled: Bool {
        didSet { store(calendarEnabled, .calendarEnabled) }
    }

    /// Set after the first-launch welcome has been shown.
    public var hasSeenWelcome: Bool {
        didSet { store(hasSeenWelcome, .hasSeenWelcome) }
    }

    /// Show what's playing (music, podcasts, video) in the notch.
    public var nowPlayingEnabled: Bool {
        didSet { store(nowPlayingEnabled, .nowPlayingEnabled) }
    }

    /// Show synced lyrics for what's playing. Off by default: it looks the song up on lrclib.net.
    public var lyricsEnabled: Bool {
        didSet { store(lyricsEnabled, .lyricsEnabled) }
    }

    /// With lyrics on, the line being sung also shows under the closed notch.
    public var lyricsInClosedNotch: Bool {
        didSet { store(lyricsInClosedNotch, .lyricsInClosedNotch) }
    }

    /// Weather in the open notch. Off by default: it asks Open-Meteo about a location.
    public var weatherEnabled: Bool {
        didSet { store(weatherEnabled, .weatherEnabled) }
    }

    /// The city to show weather for, or nil for the Mac's approximate location.
    public var weatherPlace: WeatherPlace? {
        didSet {
            storeOptional(weatherPlace.flatMap { try? JSONEncoder().encode($0) }, .weatherPlace)
        }
    }

    public var temperatureUnit: TemperatureUnit {
        didSet { store(temperatureUnit.rawValue, .temperatureUnit) }
    }

    /// A short heads-up in the notch when rain is about to start.
    public var rainAlertsEnabled: Bool {
        didSet { store(rainAlertsEnabled, .rainAlertsEnabled) }
    }

    /// Show AirPods and other Bluetooth headphones when they connect, with their battery.
    public var headphonesEnabled: Bool {
        didSet { store(headphonesEnabled, .headphonesEnabled) }
    }

    /// Show coding agents (Claude Code and others) in the notch.
    public var agentIslandEnabled: Bool {
        didSet { store(agentIslandEnabled, .agentIslandEnabled) }
    }

    /// Open the notch by itself when an agent asks for permission.
    public var agentOpensNotchForApprovals: Bool {
        didSet { store(agentOpensNotchForApprovals, .agentOpensNotchForApprovals) }
    }

    /// While an agent works and music plays, show the agent (true) or the music (false).
    /// Permission prompts and "Finished" show either way.
    public var agentsOverMusic: Bool {
        didSet { store(agentsOverMusic, .agentsOverMusic) }
    }

    /// Look for a new version once a day (one request to GitHub's public API).
    public var automaticUpdateChecks: Bool {
        didSet { store(automaticUpdateChecks, .automaticUpdateChecks) }
    }

    /// Offer pre-release (beta) versions too.
    public var betaUpdates: Bool {
        didSet { store(betaUpdates, .betaUpdates) }
    }

    /// A version the user chose to skip; it isn't announced again.
    public var skippedUpdateVersion: String? {
        didSet { storeOptional(skippedUpdateVersion, .skippedUpdateVersion) }
    }

    /// When Liova last looked for a new version.
    public var lastUpdateCheck: Date? {
        didSet { storeOptional(lastUpdateCheck, .lastUpdateCheck) }
    }

    public var lowBatteryThreshold: Int {
        didSet {
            let clamped = min(max(lowBatteryThreshold, 5), 50)
            if clamped != lowBatteryThreshold {
                lowBatteryThreshold = clamped
            }
            store(lowBatteryThreshold, .lowBatteryThreshold)
        }
    }

    public static let hoverDelayRange: ClosedRange<Double> = 0 ... 1

    /// Goes up each time a preference changes. Observe this to react to any of them, so a
    /// new setting can't be left out of a hand-kept list. Liova's own bookkeeping (the
    /// welcome was seen, when updates were last checked) doesn't count.
    public private(set) var revision = 0

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        openOnHover = defaults.object(forKey: Key.openOnHover.rawValue) as? Bool ?? true
        hoverDelay = Self.clampHoverDelay(defaults.object(forKey: Key.hoverDelay.rawValue) as? Double ?? 0.12)
        displayPlacement = defaults.string(forKey: Key.displayPlacement.rawValue)
            .flatMap(DisplayPlacement.init(rawValue:)) ?? .allDisplays
        hapticsEnabled = defaults.object(forKey: Key.hapticsEnabled.rawValue) as? Bool ?? true
        showVirtualNotchWhenIdle = defaults.object(forKey: Key.showVirtualNotchWhenIdle.rawValue) as? Bool ?? true
        batteryActivitiesEnabled = defaults.object(forKey: Key.batteryActivitiesEnabled.rawValue) as? Bool ?? true
        hudReplacementEnabled = defaults.object(forKey: Key.hudReplacementEnabled.rawValue) as? Bool ?? false
        downloadsEnabled = defaults.object(forKey: Key.downloadsEnabled.rawValue) as? Bool ?? true
        telegramDownloadsEnabled = defaults.object(forKey: Key.telegramDownloadsEnabled.rawValue) as? Bool ?? false
        musicBars = Self.loadMusicBars(defaults)
        hideInFullScreen = defaults.object(forKey: Key.hideInFullScreen.rawValue) as? Bool ?? true
        captureIndicatorEnabled = defaults.object(forKey: Key.captureIndicatorEnabled.rawValue) as? Bool ?? true
        calendarEnabled = defaults.object(forKey: Key.calendarEnabled.rawValue) as? Bool ?? false
        resourceAlertsEnabled = defaults.object(forKey: Key.resourceAlertsEnabled.rawValue) as? Bool ?? true
        callControlsEnabled = defaults.object(forKey: Key.callControlsEnabled.rawValue) as? Bool ?? true
        clipboardHistoryEnabled = defaults.object(forKey: Key.clipboardHistoryEnabled.rawValue) as? Bool ?? true
        soundPageEnabled = defaults.object(forKey: Key.soundPageEnabled.rawValue) as? Bool ?? true
        colorPickerEnabled = defaults.object(forKey: Key.colorPickerEnabled.rawValue) as? Bool ?? true
        colorFormat = defaults.string(forKey: Key.colorFormat.rawValue).flatMap(ColorFormat.init(rawValue:)) ?? .hex
        worldClockCities = defaults.stringArray(forKey: Key.worldClockCities.rawValue)
            ?? Self.defaultWorldClockCities
        hotkeysEnabled = defaults.object(forKey: Key.hotkeysEnabled.rawValue) as? Bool ?? true
        customShortcuts = defaults.data(forKey: Key.customShortcuts.rawValue)
            .flatMap { try? JSONDecoder().decode([String: Shortcut].self, from: $0) } ?? [:]
        recordingControlsEnabled = defaults.object(forKey: Key.recordingControlsEnabled.rawValue) as? Bool ?? true
        unlockAnimationEnabled = defaults.object(forKey: Key.unlockAnimationEnabled.rawValue) as? Bool ?? true
        hasSeenWelcome = defaults.object(forKey: Key.hasSeenWelcome.rawValue) as? Bool ?? false
        hudStyle = defaults.string(forKey: Key.hudStyle.rawValue).flatMap(HUDStyle.init(rawValue:)) ?? .sideBar
        notchStyle = defaults.string(forKey: Key.notchStyle.rawValue).flatMap(NotchStyle.init(rawValue:)) ?? .black
        nowPlayingEnabled = defaults.object(forKey: Key.nowPlayingEnabled.rawValue) as? Bool ?? true
        agentIslandEnabled = defaults.object(forKey: Key.agentIslandEnabled.rawValue) as? Bool ?? true
        headphonesEnabled = defaults.object(forKey: Key.headphonesEnabled.rawValue) as? Bool ?? true
        lyricsEnabled = defaults.object(forKey: Key.lyricsEnabled.rawValue) as? Bool ?? false
        lyricsInClosedNotch = defaults.object(forKey: Key.lyricsInClosedNotch.rawValue) as? Bool ?? true
        weatherEnabled = defaults.object(forKey: Key.weatherEnabled.rawValue) as? Bool ?? false
        weatherPlace = defaults.data(forKey: Key.weatherPlace.rawValue)
            .flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) }
        temperatureUnit = defaults.string(forKey: Key.temperatureUnit.rawValue)
            .flatMap(TemperatureUnit.init(rawValue:)) ?? .automatic
        rainAlertsEnabled = defaults.object(forKey: Key.rainAlertsEnabled.rawValue) as? Bool ?? true
        agentOpensNotchForApprovals = defaults.object(forKey: Key.agentOpensNotchForApprovals.rawValue) as? Bool
            ?? true
        agentsOverMusic = defaults.object(forKey: Key.agentsOverMusic.rawValue) as? Bool ?? true
        lowBatteryThreshold = min(max(defaults.object(forKey: Key.lowBatteryThreshold.rawValue) as? Int ?? 20, 5), 50)
        automaticUpdateChecks = defaults.object(forKey: Key.automaticUpdateChecks.rawValue) as? Bool ?? true
        betaUpdates = defaults.object(forKey: Key.betaUpdates.rawValue) as? Bool ?? false
        skippedUpdateVersion = defaults.string(forKey: Key.skippedUpdateVersion.rawValue)
        lastUpdateCheck = defaults.object(forKey: Key.lastUpdateCheck.rawValue) as? Date
    }

    private enum Key: String {
        case automaticUpdateChecks
        case betaUpdates
        case skippedUpdateVersion
        case lastUpdateCheck
        case openOnHover
        case hoverDelay
        case displayPlacement
        case hapticsEnabled
        case showVirtualNotchWhenIdle
        case batteryActivitiesEnabled
        case lowBatteryThreshold
        case hudReplacementEnabled
        case nowPlayingEnabled
        case hudStyle
        case notchStyle
        case hasSeenWelcome
        case calendarEnabled
        case captureIndicatorEnabled
        case resourceAlertsEnabled
        case callControlsEnabled
        case clipboardHistoryEnabled
        case soundPageEnabled
        case colorPickerEnabled
        case colorFormat
        case worldClockCities
        case hotkeysEnabled
        case customShortcuts
        case recordingControlsEnabled
        case unlockAnimationEnabled
        case hideInFullScreen
        case musicBars
        /// Before `musicBars`: a plain on/off switch.
        case animatedMusicBars
        case downloadsEnabled
        case telegramDownloadsEnabled
        case agentIslandEnabled
        case headphonesEnabled
        case lyricsEnabled
        case lyricsInClosedNotch
        case weatherEnabled
        case weatherPlace
        case temperatureUnit
        case rainAlertsEnabled
        case agentOpensNotchForApprovals
        case agentsOverMusic
    }
}

/// Saving, kept apart from the list of settings above.
extension LiovaSettings {
    /// Written by Liova itself, not chosen by the user: no feature needs to recheck for these.
    private static let bookkeeping: Set<Key> = [.hasSeenWelcome, .lastUpdateCheck, .skippedUpdateVersion]

    private func store(_ value: some Any, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
        noteChange(key)
    }

    private func storeOptional(_ value: (some Any)?, _ key: Key) {
        if let value {
            defaults.set(value, forKey: key.rawValue)
        } else {
            defaults.removeObject(forKey: key.rawValue)
        }
        noteChange(key)
    }

    private func noteChange(_ key: Key) {
        if !Self.bookkeeping.contains(key) {
            revision += 1
        }
    }
}

private extension LiovaSettings {
    static func loadMusicBars(_ defaults: UserDefaults) -> MusicBarsMode {
        if let mode = defaults.string(forKey: Key.musicBars.rawValue).flatMap(MusicBarsMode.init(rawValue:)) {
            return mode
        }
        // The old switch was only stored once someone flipped it, so either value was a choice.
        if let animated = defaults.object(forKey: Key.animatedMusicBars.rawValue) as? Bool {
            return animated ? .always : .off
        }
        // Resting bars on battery read as broken, and 20 fps there costs about 1.8%
        // WindowServer CPU (docs/PERFORMANCE.md). When plugged in and Off stay a choice.
        return .always
    }

    static func clampHoverDelay(_ value: Double) -> Double {
        value.isFinite ? min(max(value, hoverDelayRange.lowerBound), hoverDelayRange.upperBound) : 0.12
    }
}
