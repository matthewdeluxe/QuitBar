<p align="center">
  <img src="Resources/icon.png" width="160" alt="QuitBar icon">
</p>

<h1 align="center">QuitBar</h1>

<p align="center">
  A small, free, open-source macOS menu bar app for quitting apps one at a time, in groups, or all at once.
</p>

---

## Features

- **Quit one, some or all**: tick the apps you want gone and choose **Quit Selected**, or click **Quit All**. A regular quit lets each app ask you to save unsaved work.
- **Force Quit**: flip the **Force** switch, or hold **⌥ Option** to swap between Quit and Force Quit. Buttons turn red when force mode is on.
- **Quit Others / Hide Others**: close or hide everything except the app you're using.
- **Auto Quit**: automatically quit apps you haven't used for a set number of minutes. It never touches the frontmost app or excluded apps, and it can optionally skip apps that still have visible windows. Settings keeps a log of what it closed.
- **Background apps**: optionally list menu bar and background apps so you can shut those down too.
- **Exclusions**: lock apps (Finder by default) so Quit All, Quit Others, the shortcut and Auto Quit never close them.
- **Global shortcut**: **⌃⌥⌘Q** quits all non-excluded apps from anywhere.
- **Launch at login**, plus light and dark mode.

### Tips

| Action | How |
| --- | --- |
| Switch to an app | Double-click its row |
| Quit / Force Quit a single app | Hover the row and click ⓧ, or right-click it |
| Exclude an app | Hover the row and click the lock, or use Settings → Exclusions |
| Toggle Force Quit temporarily | Hold ⌥ Option |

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
  QuitBarApp.swift    App entry point: menu bar extra + Settings window
  AppModel.swift      Running-app tracking, quit/force/hide, Auto Quit, settings
  MenuView.swift      Menu bar popover UI
  SettingsView.swift  General / Auto Quit / Exclusions tabs
  HotKey.swift        Global ⌃⌥⌘Q shortcut (Carbon hotkey, no Accessibility permission needed)
Resources/            App icon (.icns and PNG)
scripts/              Icon generator (make-icon.swift, make-icns.sh)
build-app.sh          Builds and optionally installs QuitBar.app
```

To redesign the icon, edit `scripts/make-icon.swift` and run `./scripts/make-icns.sh`.

## How it works

QuitBar lists apps from `NSWorkspace.runningApplications`, sending a normal `terminate()` (which lets apps prompt to save) or `forceTerminate()`. For Auto Quit it records when each app was last activated and checks every 30 seconds for apps idle longer than your limit. Nothing leaves your Mac: there is no networking, analytics or telemetry.

## License

[MIT](LICENSE)
