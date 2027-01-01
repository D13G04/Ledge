# Ledge

A floating bar for macOS that takes the place of Apple's Dock. You build it yourself from pinned apps, the widgets you choose, and your open apps.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/hero-dark.jpg">
  <img alt="The Ledge bar at the bottom of the screen, with the weather panel open above it" src="docs/screenshots/hero-light.jpg">
</picture>

`[ pinned apps ] | [ widgets ] | [ open apps ]`

This is a personal project, developed and tested on a single Mac. The interface is available in English and French. The screenshots show sample data.

## Features

- **Apps:** pin, launch and reorder apps, and see their notification badges. Open apps that aren't pinned are grouped in a folder that expands on hover. The Trash sits at the end of the bar: click to open it, drop files to throw them away.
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

> The first public version is being prepared, so there is nothing to download yet. These steps will apply once it is out.

You need an Apple Silicon Mac running macOS 27.

1. Download the latest `.dmg` file from the [Releases page](https://github.com/D13G04/Ledge/releases/latest) and open it.
2. Drag Ledge to the Applications folder. Updates don't work if you run it from anywhere else.
3. Open Ledge. macOS blocks it the first time, because the app is not verified by Apple.
4. Go to System Settings > Privacy & Security, scroll down and click **Open Anyway**.

Apple's Dock hides when Ledge opens and comes back when you quit Ledge. To quit, right-click the bar and choose Quit Ledge.

### Updates

Ledge asks before it checks for updates once a day, and nothing is installed without your approval. You can also check by hand in Ledge's settings, under General. Every update is signed, and Ledge refuses one that has been altered. Apple's Dock may appear briefly while an update is installed.

### If the Dock doesn't come back

After a crash, open Ledge again: it offers to restore the Dock. You can also quit Ledge and run this command in Terminal. It restores the Dock settings that Ledge saved:

```bash
zsh /Applications/Ledge.app/Contents/Resources/restaurer-dock.sh
```

### Uninstalling

1. Quit Ledge, so that Apple's Dock comes back.
2. Move Ledge from the Applications folder to the Trash.
3. To delete your settings too, remove the `~/Library/Application Support/Ledge` folder. It also holds the Dock backup, so check that the Dock is back first.
4. Remove Ledge from System Settings > Privacy & Security, in each permission you gave it.

## Permissions and privacy

- macOS asks for each permission when you turn on the feature that needs it: Calendar, Reminders, and Automation (music, Trash). Ledge does not record the screen, and does not need the Accessibility permission.
- There is no telemetry. Ledge only contacts these services:

  | Service | Used for |
  |---|---|
  | Open-Meteo | Weather and air quality widgets, for the city you choose |
  | Spotify and its image servers | Cover art, when the Now Playing widget shows a Spotify track |
  | GitHub | Checking for updates and downloading them |

- Clipboard history is off by default and kept in memory only. It ignores content marked as confidential.

## Development

| Command | Purpose |
|---|---|
| `./construire.sh` | Build in Debug |
| `./construire.sh test` | Run the unit tests |
| `./essayer.sh` | Run checks in the real app without touching the Dock |
| `./mesurer.sh` | Measure idle resource usage for 45 seconds |
| `./preparer-version.sh` | Build, sign and check a version, without publishing it |

`Noyau/` holds the calculations, settings and Dock backup logic, and `Ledge/` holds the app. To add a widget, create a file in `Ledge/Widgets/` and add one line to `Catalogue.swift`. The code and its comments are in French.

## Use of AI

The code was written with Claude Code, an AI coding agent. I came up with the idea, chose the features and the design, and test the app on my own Mac.

## License

Ledge is free to use, but it is not open source. You may install and use the official app. The source code is here for reading only: you may not reuse, modify or redistribute it. See [LICENSE](LICENSE).

## Known limitations

- The glass effect, notification badges and Mission Control tracking rely on private macOS functions, which are isolated in the code. If Apple removes them, Ledge falls back to a simpler version or leaves the element out.
- The bar only appears on the main display.
