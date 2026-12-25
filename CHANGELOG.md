# Changelog

All notable changes to Liova are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and Liova uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Every pull request adds a line under **[Unreleased]** (CI checks this; maintainers can apply the
`skip changelog` label to changes users won't notice, like CI or refactors). When a version is
released, its section becomes the GitHub release notes.

## [Unreleased]

## [1.9.0] - 2026-12-25

### Added

- **Agent Island on the Touch Bar.** On MacBook Pros with a Touch Bar, your coding agent now
  shows there too, over every app: a little mascot that acts out what the agent is doing
  (typing at a terminal, editing, searching, browsing), how long it has been working, and
  Allow / Deny when it asks for permission. A second page shows Claude Code's 5-hour, weekly
  and context usage and today's tokens, prompts and sessions. Each agent has its own
  character, and while an agent waits for you, its mascot wanders about. Turn it on in
  Settings → Agents (the setting only appears on Macs with a Touch Bar).

### Fixed

- **The download works on Intel Macs.** Releases were built for Apple Silicon only, so on an
  Intel Mac the app wouldn't open ("incorrect executable format"). Releases are now universal,
  and the release build refuses to make a DMG that isn't.
- **Black and white covers get a grey music wave.** The wave in the closed notch turned pink
  when the album art had no colour of its own; now it's a light grey that matches the cover.

## [1.8.2] - 2026-12-13

### Added

- **More, for pages the bar has no room for.** The open notch's page bar now works out how
  many icons fit beside the camera on your Mac, and the rest wait behind ⊞ More, which lists
  every page by name. Nothing is ever pushed under the camera or past the status. Right-click
  a page to keep it in the bar or move it to More.

### Fixed

- **An update Liova can't install by itself no longer ends in an error.** When your copy is
  signed differently from the release (a copy you built yourself, say), Liova now opens the
  checked installer for you to drag into Applications, as it already did for unsigned copies.

## [1.8.1] - 2026-12-13

### Fixed

- **An alert about an app you've quit goes away straight away.** Before, it could stay for up
  to a minute. While an alert is showing, Liova now checks every few seconds and removes it
  once the app calms down.
- **Quit on a Simulator alert also shuts down the simulated devices.** Quitting the Simulator
  app leaves its devices running, and they're most of the heat.
- **The memory alert is easier to trust.** Memory has to stay short for two minutes before
  the notch says anything, and the alert goes once memory eases. The System page also switches
  to listing apps by memory, so the app the alert names is at the top.

## [1.8.0] - 2026-12-10

### Added

- **Color picker.** Pick any color on screen from the new Colors page in the open notch, or
  from anywhere with ⌃⌥C. It's copied straight away as HEX, RGB, HSL or SwiftUI code (your
  choice), the notch shows the color and its code for a moment, and your last 16 colors wait
  on the page to copy again. It uses macOS's own magnifier, so Liova never sees your screen
  and needs no permission. Turn it off in Settings → Activities.

## [1.7.1] - 2026-12-07

### Fixed

- **The notch no longer vanishes while VLC is open.** VLC keeps an empty, screen-sized window
  behind your other windows, and "Hide in full screen" took it for a movie. A full-screen
  window now only hides the notch when it is actually in front. The check also runs again
  when the Mac wakes from sleep.

## [1.7.0] - 2026-11-30

### Added

- **Liquid Glass on macOS 26.** The volume and brightness side bars, the Shelf's drop zones
  and the graphs on the System page are now the system's glass. macOS 14 and 15 look as
  before, and the closed notch stays black.

### Changed

- **Reduce Motion is respected everywhere.** With Reduce Motion on (System Settings →
  Accessibility → Display) the notch opens and closes with a short ease instead of a spring,
  and nothing bounces, slides in or changes size: icons, cards and list items only fade.

### Fixed

- **Repeat works with Spotify.** The repeat button in the notch turns Spotify's repeat on and
  off.

## [1.6.0] - 2026-11-19

### Added

- **Claude Code's usage limits in the notch.** Claude Code's card can show how much of your
  5-hour and 7-day limits is used and when they reset, how full the context window is, and
  the session's cost; a number near its limit turns orange. Turn it on in Settings → Agents.
  A status line you already have in Claude Code keeps working as before.
- **World clock.** The Timers page shows the time in up to four cities: whether it's day or
  night there, whether it's already tomorrow, and how many hours from you. Choose the cities
  in Settings → Activities; remove them all to hide it.

### Changed

- **Clearer glass.** On macOS 26 the Glass notch is now the system's clear glass with nothing
  painted over it, like Control Center: the desktop shows through and the edge catches the
  light, instead of a dark, smoky panel.

### Fixed

- The notch opens and closes more smoothly. In Glass it grows and shrinks as glass, without
  a black shape running ahead of it or trailing behind; the controls arrive once the notch
  has opened; and the icons beside the camera return only when it has closed.
- A dropped frame just after the notch closed.
- Text beside the camera no longer runs off the edge of the closed notch: a call or recording
  past an hour, or a heavy app's "10.0 GB", shrinks to fit.
- Telegram downloads show the right numbers: a progress bar, the real size and the time left,
  and a "Downloaded" flash when they finish. Before, a video could show its full size from
  the first second, and a finished download stayed in the notch for a minute.
- When a check for updates fails, Settings says why (offline, GitHub limiting your network's
  requests, or something blocking it), not just that it couldn't reach GitHub.

## [1.5.0] - 2026-11-15

### Added

- **Go to your agent's terminal.** With several coding agents running, a session's card in
  the open notch now has a **Go to it** button, and **Answer in Terminal** takes you there
  too. In Terminal and iTerm it selects the exact tab (macOS asks once); in VS Code, Cursor,
  Ghostty and others it brings up the project's window, or the app.
- **Sound page.** Choose where your Mac's sound goes and which microphone it uses, from the
  open notch: speakers, AirPods, a display, a USB headset. The one in use is marked; click
  another to switch. Turn it off in Settings → Activities.
- **Problem reports you can attach.** If Liova crashes or freezes, Settings → About says how
  many reports are on your Mac and shows them in Finder, ready to attach to an issue. They
  stay on your Mac: Liova still sends nothing anywhere.

### Changed

- **A new volume and brightness bar.** The bar at the edge of the screen is now one smaller
  pill that fills with the level, in the colours of an old hi-fi meter: green, then amber,
  then red as the volume goes up (warm amber to daylight for brightness). The symbol inside
  turns dark as the fill reaches it, the case shows on dark and bright windows alike, and
  pressing a key at either end gives a small bounce.
- **Edge light**, a third style for volume and brightness: a line of light that runs up the
  edge of the screen in the same colours, with the level beside its bright end. Choose it in
  Settings → HUDs → Style.
- **Better with VoiceOver.** The closed notch says what's live and can be opened without a
  pointer. Page icons, the Settings gear, the player's buttons, timers, clipboard and Shelf
  files are named, the song position is a slider that steps ten seconds, and activity cards
  are read as one sentence.

### Fixed

- If the Now Playing helper kept failing, music stayed out of the notch until Liova was
  relaunched. Liova now tries again every ten minutes and recovers by itself.
- A volume bar, alert or paused song could stay in the notch after its time was up, when
  your Mac's clock had just been adjusted. It now leaves on time.

## [1.4.0] - 2026-11-14

### Added

- **Calls in the notch.** While you're on a call (WhatsApp, Zoom, FaceTime, Teams, Slack,
  Discord, Google Meet in your browser and more), the notch shows the app and how long the
  call has run, with **Mute** and **Hang Up** right there. Mute works in every app and is
  undone when the call ends. Hang Up presses the app's own button, so it needs Accessibility
  access. Turn it off in Settings → General.
- The heat alert finds what's warming your Mac when no single app is to blame: several apps
  adding up ("Your Mac is working hard", each one with its share and a Quit button), and
  macOS's own background work, like Photos analyzing your library or Spotlight indexing.
- The iOS Simulator counts as one app, with its devices and their apps, instead of five small
  processes.
- The heat alert speaks up sooner on a fanless Mac: apps adding up to one core are enough, an
  app hovering around the line keeps counting through small dips, and a Mac that's only warm
  (not yet hot) is listened to.
- Plugged in, a busy app is "warming your Mac"; on battery, it's "draining battery".

## [1.3.0] - 2026-11-13

### Added

- **Keyboard shortcuts** that work in every app: ⌃⌥N opens or closes the notch, ⌃⌥V opens
  Clipboard history. Change them, or turn them off, in Settings → General. If another app
  already uses one, Settings says so.
- Settings can be minimized (the yellow button, or ⌘M).

### Fixed

- Dropping a file on the open notch shows two large targets, Keep on Shelf and AirDrop, that
  fill the notch instead of leaving empty space.
- The status icons beside the camera no longer slide under it or past the edge when many are
  on: the camera and microphone become small dots first, then less important icons step aside.
- The open notch keeps its width when many pages are on.

## [1.2.0] - 2026-11-11

### Added

- **Clipboard history**: a Clipboard page in the notch keeps the last 30 things you copy (text,
  links, images and files). Click one to copy it again, drag it into any app, pin what you
  reuse. Kept in memory only, except what you pin; passwords and anything copied in a password
  manager are never kept. Turn it off in Settings → Activities.
- The Calendar page marks holidays and festivals from holiday calendars, and birthdays, so they
  don't read like your own plans, and says which day it shows.

### Fixed

- Page icons no longer sit under the camera when many pages are on: the extra ones move to
  the right of it.
- Long Settings tabs scroll instead of growing past the bottom of the screen.

## [1.1.0] - 2026-11-10

### Added

- **Glass notch**: choose Black or Glass in Settings → Notch. Glass shows the desktop through
  the open notch (Liquid Glass on macOS 26); closed, it stays black to match the camera.
- **What's using your Mac**: the System page lists the apps using the most CPU or memory, says
  when one is heating up the Mac or filling memory, and quits it (Force Quit if it hangs on).
- **Heavy-app alert**: when one app keeps the processor busy for minutes, or fills memory while
  it's running short, the closed notch shows its icon and the open notch offers to quit it.
  On by default; turn it off in Settings.
- The rain heads-up now shows rain (or snow) falling from the cloud.

### Changed

- Downloads and other activities fade and morph into place when they start, finish or take
  over from music, instead of snapping.

## [1.0.0] - 2026-11-06

The first public release.

### Added

- **The notch.** Matches the camera housing on notched MacBooks and draws a virtual notch on
  other Macs and external displays, one per display. Hover to open it, click through to the menu
  bar underneath, and it hides over full-screen apps until you hover it.
- **Now Playing** from any app that reports to macOS: artwork, play/pause, skip and a draggable
  scrubber, with a rippling line in the album art's colour in the closed notch. Repeat (off,
  all, one) for players that report it, on or off for Spotify (it asks once to control
  Spotify), and a two-finger swipe on the player for the next or
  previous song.
- **Synced lyrics** (opt-in) from lrclib.net, with the line being sung under the closed notch.
  When a song has none, Liova says why: instrumental, not timed, not found, offline, or not a
  song at all.
- **Volume and brightness HUDs** (opt-in): slim bars at the screen edges or in the notch.
- **Agent Island**: Claude Code and Codex status with approve/deny from the notch; Gemini CLI and
  Cursor status. Set up with one click in Settings or `liova agents install`. Choose whether a
  working agent or your music shows first.
- **Switch what's in front**: click anything listed under the open notch's main card to bring it
  forward; urgent things like an agent asking for permission still come first.
- **AirPods and headphones**: battery for each bud and the case, low-battery warning, noise
  control switching; Bluetooth, USB-C EarPods, USB headsets and the headphone jack.
- **Charging moment**, battery status and an unplug animation.
- **Downloads** from browsers and Telegram with size, speed and time left.
- **File Shelf** with drag in, drag out and AirDrop.
- **Timers**, **calendar "Next Up"** with a Join button, and a **camera and microphone alert**.
- **Weather** (opt-in) with a rain heads-up in the closed notch.
- **System page**: live CPU, memory (used of installed) and GPU, each with a minute of history,
  coloured calm, busy or maxed.
- **Plugin API**: the `liova` CLI, a local socket and `liova://` links.
- **Built-in updates**: checked daily, installed in place only when the download's checksum and
  signature match Liova's release certificate. Beta updates are opt-in.
- One universal app for Apple Silicon and Intel Macs, macOS 14 or later.
