# Testing Mouse Configurator

## Build

```bash
xcodegen generate
xcodebuild -project MouseConfigurator.xcodeproj -scheme MouseConfigurator -configuration Debug \
  -derivedDataPath build/DerivedData -clonedSourcePackagesDirPath build/SourcePackages build
```

Everything the build writes stays in `build/` inside the project. Set `DEVELOPER_DIR` to use another Xcode.
Signing is set in `Config/Signing.xcconfig`: without a `Config/Signing.local.xcconfig` the app is ad-hoc signed, and
Input Monitoring must be granted again after every build.

`Tools/release.sh` builds the download for a GitHub release: signed with Developer ID, notarized and stapled
(`build/dist/Mouse-Configurator-<version>.zip`). It needs the team's Apple Developer account signed in to Xcode.

## Unit tests (MouseKit)

```bash
swift test
```

These cover the firmware image and sensor block encoders (`Tests/MouseKitTests`). They never touch the mouse.

## UI screenshots (off-screen harness)

```bash
Tools/screenshots.sh              # system language, light
Tools/screenshots.sh de --dark    # any localization, optional dark mode
```

The script starts the built app with `--screenshot-dir <dir>` (plus `--dark` and `-AppleLanguages`). Each scenario
in `ScreenshotHarness.scenarios` (`App/ScreenshotHarness.swift`) becomes `<dir>/<name>.png` at 2x, and the app quits.
Add a scenario there when you change a screen or state that has none.

How it stays invisible:

- The app runs with the `.prohibited` activation policy: no Dock icon, no focus change, no menu bar.
- Each scenario renders into a `HarnessWindow`. Every way of ordering that window in is a no-op, so it never reaches
  the window server's screen list. Don't order a harness window in. AppKit moves titled windows onto a visible screen
  when they are ordered in, whatever their frame says, so an off-screen origin alone isn't enough.
- The pixels come from `cacheDisplay` on the window's frame view, so the titlebar and toolbar are included.
- The model uses a mock connection: the real mouse is never opened, and nothing is written to the user's saved
  configuration (the harness uses its own store in the temp folder).

`Tools/screenshots.sh` also runs `Tools/window-watch.swift` (compiled once into `build/tools/`). It polls the window
list every 50 ms while the harness runs and exits with 1 if any window of the app was on screen. A non-zero exit means
the harness is broken: fix it before using it again.

### Known capture gaps

Parts that macOS 27 draws with glass compositing in the window server don't show up in `cacheDisplay` (or in a
layer-tree render):

- the label of the selected segment in the toolbar's tab picker (it shows as an empty pill)
- the accent tint of the prominent "Apply to Mouse" button (it shows gray)

Check those two in the running app instead.

## Device checks (`mousectl`)

`swift run mousectl <command>` talks to the real mouse through the same MouseKit code as the app:

| Command | What it does |
| --- | --- |
| `info` | Firmware, memory layout, both stored headers, and LED brightness (read-only) |
| `state` | What the app sees: `MouseService.readState()` and the sync state of the default configuration (read-only) |
| `image` / `sensor` | Builds and prints the button image or sensor block; with `--write` it also writes it and reads the header back |
| `image --discover --write` | Discovery image: every key slot except slot 0 types its own letter, to map physical buttons to slots |
| `monitor <seconds>` | Prints raw input reports from all interfaces (keyboard usages decoded) |
| `clear-image` / `clear-sensor` | Erases the stored image or sensor block (factory behavior) |

Writing changes the mouse's flash. Only run the `--write` and `clear-*` commands on purpose. Never add the firmware
commands (0x01, 0x21, boot mode) to the tool: Bloody7 uses them for firmware updates, and a mistake there can brick the
mouse.
