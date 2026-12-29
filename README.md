# Ledge

A floating bar for macOS that takes the place of Apple's Dock. You build it yourself from pinned apps, the widgets you choose, and your open apps.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/hero-dark.jpg">
  <img alt="The Ledge bar at the bottom of the screen, with the weather panel open above it" src="docs/screenshots/hero-light.jpg">
</picture>

`[ pinned apps ] | [ widgets ] | [ open apps ]`

This is a personal project, developed and tested on a single Mac. The app's interface is in French. The screenshots show sample data.

## Features

- **Apps:** pin, launch and reorder apps, and see their notification badges. Open apps that aren't pinned are grouped in a folder that expands on hover.
- **Widgets:** 39 to choose from. Clicking one opens a detailed panel, and several widgets can share a single slot.
- **Visibility:** always visible, hidden when a window touches the bar, or always hidden until the pointer moves to the bottom of the screen.
- **Profiles:** save several bars, each with its own apps, widgets and appearance. A profile can follow a Focus mode.
- **Apple's Dock:** hidden while Ledge is running, then restored with its original settings.

### Open apps

Hovering over the folder at the end of the bar shows every open app that isn't pinned.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/open-apps-dark.jpg">
  <img alt="The open apps folder expanded above the bar" src="docs/screenshots/open-apps-light.jpg">
</picture>

### Panels

Clicking a widget opens its panel above the bar.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/panels-dark.jpg">
  <img alt="Detailed panels for the CPU, memory, now playing and to-do widgets" src="docs/screenshots/panels-light.jpg">
</picture>

### Widgets

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/widgets-dark.jpg">
  <img alt="All 39 widgets in their compact form" src="docs/screenshots/widgets-light.jpg">
</picture>


| Category | Widgets |
|---|---|
| Mac stats | CPU, CPU per core, memory, GPU, disk, network, battery, accessory batteries, thermal state, most demanding apps, uptime |
| Organization | Next event, today's agenda, reminders, to-do list, Pomodoro, countdown, weather, air quality |
| Tools | Clipboard, timer, quick notes, file shelf, now playing, screenshot, Apple Shortcuts, keep awake, favorite folders, Trash, disks to eject, color picker, favorite links, text snippets, converter |
| System | Sound, audio output, Wi-Fi, Bluetooth, clock |

## Installation

You need an Apple Silicon Mac running macOS 27, Xcode, and an "Apple Development" certificate. There are no external dependencies.

1. Create `Signature.local.xcconfig` at the root of the project with your Apple team ID. Git ignores this file.

   ```
   DEVELOPMENT_TEAM = YOUR_TEAM_ID
   ```

2. Build the app and install it in `/Applications`:

   ```bash
   ./livrer.sh
   ```

You can also open `Ledge.xcodeproj` in Xcode and press Run. The `--garder-dock` option is enabled there by default and leaves Apple's Dock in place.

### If the Dock doesn't come back

After a crash, this script restores the Dock settings that Ledge saved. It works without Ledge:

```bash
./restaurer-dock.sh
```

## Permissions and privacy

- macOS asks for each permission when you turn on the feature that needs it: Accessibility (windows), Calendar, Reminders, and Automation (music, Trash). Ledge does not record the screen.
- There is no telemetry. Only these widgets use the internet: weather and air quality (Open-Meteo), and Spotify cover art (`open.spotify.com`).
- Clipboard history is off by default and kept in memory only. It ignores content marked as confidential.

## Development

| Command | Purpose |
|---|---|
| `./construire.sh` | Build in Debug |
| `./construire.sh test` | Run the unit tests |
| `./essayer.sh` | Run checks in the real app without touching the Dock |
| `./mesurer.sh` | Measure idle resource usage for 45 seconds |

`Noyau/` holds the calculations, settings and Dock backup logic, and `Ledge/` holds the app. To add a widget, create a file in `Ledge/Widgets/` and add one line to `Catalogue.swift`. The code and its comments are in French.

## Known limitations

- The glass effect, notification badges and Mission Control tracking rely on private macOS functions, which are isolated in the code. If Apple removes them, Ledge falls back to a simpler version or leaves the element out.
- The bar only appears on the main display.
