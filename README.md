<p align="center">
  <img src="Resources/icon.png" width="160" alt="QuitBar icon">
</p>

<h1 align="center">QuitBar</h1>

<p align="center">
  A small, free, open-source macOS menu bar app for quitting apps one at a time, in groups, or all at once.
</p>

---

## Features

- **Quit one, some or all**: click apps to select them (⌘-click to add, ⇧-click for a range), then press the main button or Return. With nothing selected, the button becomes **Quit All**. A normal quit lets each app ask you to save unsaved work.
- **Force Quit**: flip the **Force** switch, or hold **⌥ Option** to swap between Quit and Force Quit. A red banner makes it obvious when force mode is on.
- **Stuck apps**: if an app hasn't quit after 5 seconds (for example, it's waiting on a "Save changes?" dialog), its row shows **Not responding** with a Force Quit button.
- **Quit Others / Hide Others** in the **⋯** menu: close or hide everything except the app you're using.
- **Organized list**: the app you're using is pinned at the top, excluded apps sit dimmed at the bottom, and background apps get their own collapsible section.
- **Auto Quit**: automatically quit apps you haven't used for a set number of minutes. It never touches the app you're using or excluded apps, and it can skip apps that still have visible windows. Idle times appear in the list while it's on.
- **Exclusions**: lock apps (Finder by default) so Quit All, Quit Others, the shortcut and Auto Quit never close them.
- **Global shortcut**: **⌃⌥⌘Q** opens the QuitBar menu (or, if you prefer, quits all apps immediately).
- Optional app count next to the menu bar icon, launch at login, light and dark mode.

### Keyboard

| Key | Action |
| --- | --- |
| Type anything | Filter the list (the first match is selected, so `saf` then Return quits Safari) |
| ↑ ↓ | Move the selection (hold ⇧ to extend it) |
| Space | Add or remove the highlighted app from the selection |
| ⌘A | Select all |
| Return | Quit the selection, or Quit All when nothing is selected |
| ⌥ Return | Same, but Force Quit |
| Esc | Cancel / clear the filter / clear the selection / close |
| ⌘, | Settings |

Right-click a row to switch to that app, quit or force quit it, or exclude it.

## Requirements

- macOS 14 Sonoma or later
- Xcode or the Xcode Command Line Tools (to build)

## Build and install

```sh
git clone https://github.com/matthewdeluxe/QuitBar.git
cd QuitBar
./build-app.sh --install
```

`./build-app.sh` on its own builds `build/QuitBar.app` without installing. `--install` also copies it to `/Applications` and launches it.

The app is ad-hoc signed, which is fine for running on the Mac that built it. To run a copy built elsewhere, right-click it and choose **Open** the first time, or sign it with your own Developer ID.

## Project layout

```
Sources/QuitBar/
  main.swift          App entry point
  AppDelegate.swift   Menu bar item, popover, keyboard handling, Settings window
  AppModel.swift      Running-app tracking, selection, quit/force/hide, Auto Quit, settings
  MenuView.swift      Popover UI (list, sections, rows, actions)
  SettingsView.swift  General / Auto Quit / Exclusions / About panes
  HotKey.swift        Global ⌃⌥⌘Q shortcut (Carbon hotkey, no Accessibility permission needed)
  Snapshot.swift      Renders the UI to PNGs for checking layout (see below)
Resources/            App icon (.icns and PNG)
scripts/              Icon generator (make-icon.swift, make-icns.sh)
build-app.sh          Builds and optionally installs QuitBar.app
```

To redesign the icon, edit `scripts/make-icon.swift` and run `./scripts/make-icns.sh`.

To check the layout without clicking through the menu, render it to PNGs (light and dark, normal and Force mode, plus Settings):

```sh
QUITBAR_SNAPSHOT=/tmp/quitbar-snap build/QuitBar.app/Contents/MacOS/QuitBar
```

## How it works

QuitBar lists apps from `NSWorkspace.runningApplications`, sending a normal `terminate()` (which lets apps prompt to save) or `forceTerminate()`. For Auto Quit it records when each app was last activated and checks every 30 seconds for apps idle longer than your limit. Nothing leaves your Mac: there is no networking, analytics or telemetry.

## License

[MIT](LICENSE)
