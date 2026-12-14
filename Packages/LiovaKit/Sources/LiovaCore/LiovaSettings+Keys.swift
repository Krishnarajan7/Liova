import Foundation

/// Kept apart from the settings themselves to keep that file short.
extension LiovaSettings {
    /// The UserDefaults key of each setting.
    enum Key: String {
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
        case agentsOnTouchBar
    }
}
